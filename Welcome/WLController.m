/* Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
   SPDX-License-Identifier: BSD-2-Clause */

#import "WLController.h"
#import "WLViews.h"
#import "DTZones.h"
#import "NBAuthorization.h"
#import "NBAuthorizationPanel.h"
#import "NBSettingsHelper.h"

#include <sys/param.h>
#include <sys/mount.h>
#include <sys/socket.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <string.h>

static NSString *const WLDomain = @"org.nextbsd.Welcome";
static NSString *const WLDoneKey = @"WelcomeDone";
static NSString *const WLWindowServerDomain = @"org.nextbsd.WindowServer";
static NSString *const WLMacKeysOption = @"altwin:swap_alt_win";
static NSString *const WLWsctl = @"/usr/libexec/WindowServer/wsctl";
static NSString *const WLWlan = @"/usr/sbin/wlan";

/* The window: 640 x 448 inside its 22-point title bar, the step list
   176 wide down the left, 24-point margins, buttons 20 high and at
   least 100 wide, 20 from the bottom (AppearanceMetrics.h). */
#define WLWidth 640.0
#define WLHeight 448.0
#define WLRail 176.0
#define WLMargin 24.0
#define WLPageWidth (WLWidth - WLRail - 1)
#define WLButtonsTop (WLHeight - 20 - 20)
#define WLGap 12.0		/* METRICS_SPACE_12: side by side */
#define WLRowGap 16.0		/* METRICS_SPACE_16: controls stacked */
#define WLSwitchHeight 18.0	/* METRICS_RADIO_BUTTON_SIZE */
#define WLSmallSize 11.0	/* small print */

/* ---- small helpers ---- */

static NSString *
WLRun (NSString *tool, NSArray *args)
{
  NSTask *task = AUTORELEASE ([[NSTask alloc] init]);
  NSPipe *pipe = [NSPipe pipe];
  NSData *data;

  if (![[NSFileManager defaultManager] isExecutableFileAtPath:tool])
    return @"";
  [task setLaunchPath:tool];
  [task setArguments:args];
  [task setStandardOutput:pipe];
  [task setStandardError:[NSFileHandle fileHandleWithNullDevice]];
  NS_DURING
    [task launch];
  NS_HANDLER
    return @"";
  NS_ENDHANDLER
  data = [[pipe fileHandleForReading] readDataToEndOfFile];
  [task waitUntilExit];
  return AUTORELEASE ([[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
}

/* Live media: the root is the ISO's unionfs (as nextbsd-fetch decides). */
static BOOL
WLIsLiveMedia (void)
{
  struct statfs fs;
  return statfs ("/", &fs) == 0 && strcmp (fs.f_fstypename, "unionfs") == 0;
}

/* A cable with an IPv4 address: any interface that's up, running and
   addressed, other than loopback and wireless. */
static BOOL
WLWiredHasAddress (void)
{
  struct ifaddrs *list, *a;
  BOOL found = NO;

  if (getifaddrs (&list) != 0)
    return NO;
  for (a = list; a != NULL && !found; a = a->ifa_next)
    if (a->ifa_addr != NULL && a->ifa_addr->sa_family == AF_INET
        && (a->ifa_flags & IFF_UP) && (a->ifa_flags & IFF_RUNNING)
        && !(a->ifa_flags & IFF_LOOPBACK)
        && strncmp (a->ifa_name, "wlan", 4) != 0)
      found = YES;
  freeifaddrs (list);
  return found;
}

static NSTextField *
WLLabel (NSRect frame, NSString *text, CGFloat size, BOOL bold, BOOL dim)
{
  NSTextField *label = AUTORELEASE ([[NSTextField alloc] initWithFrame:frame]);

  [label setStringValue:text];
  [label setEditable:NO];
  [label setSelectable:NO];
  [label setBezeled:NO];
  [label setBordered:NO];
  [label setDrawsBackground:NO];
  [label setFont:bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size]];
  [label setTextColor:dim ? [NSColor disabledControlTextColor] : [NSColor controlTextColor]];
  [[label cell] setWraps:YES];
  return label;
}

/* ---- the window: the keys a menu would have carried ---- */

@interface WLWindow : NSWindow
@end

@implementation WLWindow

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
  NSString *key = [event charactersIgnoringModifiers];
  SEL action = NULL;

  if (([event modifierFlags] & NSCommandKeyMask) == 0 || [key length] != 1)
    return [super performKeyEquivalent:event];
  switch ([key characterAtIndex:0])
    {
    case 'q': [[self delegate] performSelector:@selector (quitWelcome:) withObject:self]; return YES;
    case '[': [[self delegate] performSelector:@selector (goBack:) withObject:self]; return YES;
    case 'x': action = @selector (cut:); break;
    case 'c': action = @selector (copy:); break;
    case 'v': action = @selector (paste:); break;
    case 'a': action = @selector (selectAll:); break;
    case 'z': action = @selector (undo:); break;
    }
  if (action != NULL && [NSApp sendAction:action to:nil from:self])
    return YES;
  return [super performKeyEquivalent:event];
}

@end

/* ---- the controller ---- */

@interface WLController (Pages)
- (void)show;
- (NSString *)titleOfPage:(NSString *)name;
- (void)buildWelcome;
- (void)buildDesktop;
- (void)buildLanguage;
- (void)buildTimeZone;
- (void)buildNetwork;
- (void)buildFind;
- (void)buildInstall;
- (BOOL)leavePage:(NSString *)name;
@end

@implementation WLController

- (void)dealloc
{
  [netTimer invalidate];
  RELEASE (window);
  RELEASE (pages);
  RELEASE (cards);
  RELEASE (looks);
  RELEASE (zones);
  RELEASE (shownZones);
  RELEASE (zoneName);
  RELEASE (networks);
  RELEASE (wlanInterface);
  DEALLOC;
}

/* Which pages, from where it runs and what is already set up. */
- (NSArray *)choosePages
{
  NSMutableArray *list = [NSMutableArray array];
  NSString *status = WLRun (WLWlan, [NSArray arrayWithObject:@"status"]);
  BOOL wirelessUp = [status rangeOfString:@"connected"].location != NSNotFound
                    && [status rangeOfString:@"disconnected"].location == NSNotFound;
  BOOL networkUp = WLWiredHasAddress () || wirelessUp;

  if (reopened)
    return [NSArray arrayWithObjects:@"desktop", @"find", nil];
  /* For looking at every page (a test, or a screenshot for the help):
     defaults write org.nextbsd.Welcome WLShowAllPages YES */
  if ([[NSUserDefaults standardUserDefaults] boolForKey:@"WLShowAllPages"])
    return live ? [NSArray arrayWithObjects:@"welcome", @"desktop", @"network", @"install", nil]
                : [NSArray arrayWithObjects:@"welcome", @"desktop", @"language", @"timezone",
                                            @"network", @"find", nil];
  [list addObject:@"welcome"];
  [list addObject:@"desktop"];
  if (!live)
    {
      [list addObject:@"language"];
      if ([DTCurrentZoneName () length] == 0)
        [list addObject:@"timezone"];
    }
  if (!networkUp)
    [list addObject:@"network"];
  [list addObject:live ? @"install" : @"find"];
  return list;
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSDictionary *global = [defaults persistentDomainForName:NSGlobalDomain];
  NSString *windowStyle = [global objectForKey:@"NBWindowStyle"];
  NSView *content;
  WLHelpButton *help;

  live = WLIsLiveMedia ();
  reopened = [defaults boolForKey:@"WLReopened"];
  /* Once per account on an installed system, unless opened on purpose. */
  if (!live && !reopened
      && [[[defaults persistentDomainForName:WLDomain] objectForKey:WLDoneKey] boolValue])
    {
      [NSApp terminate:self];
      return;
    }
  style = [windowStyle isEqual:@"mac"] ? 1 : [windowStyle isEqual:@"tiling"] ? 2 : 0;
  light = [[global objectForKey:@"NBAppearance"] isEqual:@"light"];
  macKeys = [[[defaults persistentDomainForName:WLWindowServerDomain]
               objectForKey:@"KeyboardOptions"] rangeOfString:WLMacKeysOption].location
            != NSNotFound;
  pages = RETAIN ([self choosePages]);

  window = [[WLWindow alloc] initWithContentRect:NSMakeRect (0, 0, WLWidth, WLHeight)
                                       styleMask:NSTitledWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];
  [window setTitle:@"Welcome to NextBSD"];
  [window setDelegate:(id)self];
  [window setReleasedWhenClosed:NO];
  content = AUTORELEASE ([[WLFlippedView alloc]
                           initWithFrame:NSMakeRect (0, 0, WLWidth, WLHeight)]);
  [window setContentView:content];

  rail = AUTORELEASE ([[WLStepRail alloc] initWithFrame:NSMakeRect (0, 0, WLRail, WLHeight)]);
  [content addSubview:rail];
  page = [[WLFlippedView alloc] initWithFrame:NSMakeRect (WLRail + 1, 0, WLPageWidth,
                                                         WLButtonsTop - 8)];
  [content addSubview:AUTORELEASE (page)];

  help = AUTORELEASE ([[WLHelpButton alloc]
                        initWithFrame:NSMakeRect (WLRail + 1 + WLMargin, WLButtonsTop, 20, 20)]);
  [help setTarget:self];
  [help setAction:@selector (openHelp:)];
  [content addSubview:help];

  skip = AUTORELEASE ([[NSButton alloc]
                        initWithFrame:NSMakeRect (WLRail + 1 + WLMargin + 28, WLButtonsTop, 120, 20)]);
  [skip setBordered:NO];
  [skip setAlignment:NSLeftTextAlignment];
  [skip setTarget:self];
  [skip setAction:@selector (skipToEnd:)];
  [content addSubview:skip];

  back = AUTORELEASE ([[NSButton alloc]
                        initWithFrame:NSMakeRect (WLWidth - WLMargin - 212, WLButtonsTop, 100, 20)]);
  [back setTitle:@"Back"];
  [back setTarget:self];
  [back setAction:@selector (goBack:)];
  [content addSubview:back];

  next = AUTORELEASE ([[NSButton alloc]
                        initWithFrame:NSMakeRect (WLWidth - WLMargin - 100, WLButtonsTop, 100, 20)]);
  [next setTarget:self];
  [next setAction:@selector (goNext:)];
  [next setKeyEquivalent:@"\r"];
  [content addSubview:next];

  step = 0;
  [self show];
  [window center];
  [window makeKeyAndOrderFront:self];
  [NSApp activateIgnoringOtherApps:YES];
}

- (BOOL)windowShouldClose:(id)sender
{
  return NO;
}

/* Done for good on an installed system; then quit. */
- (void)finish
{
  if (!live && !reopened)
    {
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      NSMutableDictionary *mine = [NSMutableDictionary dictionaryWithDictionary:
                                     [defaults persistentDomainForName:WLDomain]];
      [mine setObject:[NSNumber numberWithBool:YES] forKey:WLDoneKey];
      [defaults setPersistentDomain:mine forName:WLDomain];
      [defaults synchronize];
    }
  [NSApp terminate:self];
}

- (void)quitWelcome:(id)sender
{
  [self finish];
}

- (void)openHelp:(id)sender
{
  [[NSWorkspace sharedWorkspace] launchApplication:@"Help"];
}

- (void)skipToEnd:(id)sender
{
  NSString *name = [pages objectAtIndex:step];

  if ([name isEqual:@"install"])
    {
      [self finish];		/* Keep Trying */
      return;
    }
  /* What was answered with Continue stays; this page's is left. */
  step = [pages count] - 1;
  [self show];
}

- (void)goBack:(id)sender
{
  if (step == 0)
    return;
  step--;
  [self show];
}

- (void)goNext:(id)sender
{
  NSString *name = [pages objectAtIndex:step];

  if ([name isEqual:@"install"])
    {
      [[NSWorkspace sharedWorkspace] launchApplication:@"Installer"];
      [self finish];
      return;
    }
  if (![self leavePage:name])
    return;
  if (step + 1 >= [pages count])
    {
      [self finish];
      return;
    }
  step++;
  [self show];
}

@end

@implementation WLController (Pages)

- (NSString *)titleOfPage:(NSString *)name
{
  NSDictionary *titles = [NSDictionary dictionaryWithObjectsAndKeys:
      @"Welcome", @"welcome", @"Your desktop", @"desktop", @"Language", @"language",
      @"Time zone", @"timezone", @"Network", @"network",
      @"Where things are", @"find", @"Install", @"install", nil];
  return [titles objectForKey:name];
}

- (void)show
{
  NSString *name = [pages objectAtIndex:step];
  NSMutableArray *titles = [NSMutableArray array];
  NSEnumerator *e = [pages objectEnumerator];
  NSString *p;
  BOOL last = step + 1 == [pages count];

  while ((p = [e nextObject]) != nil)
    [titles addObject:[self titleOfPage:p]];
  [rail setTitles:titles current:step];
  [netTimer invalidate];
  netTimer = nil;
  [AUTORELEASE ([[page subviews] copy]) makeObjectsPerformSelector:@selector (removeFromSuperview)];
  netTable = nil;
  zoneTable = nil;

  if ([name isEqual:@"welcome"])
    [self buildWelcome];
  else if ([name isEqual:@"desktop"])
    [self buildDesktop];
  else if ([name isEqual:@"language"])
    [self buildLanguage];
  else if ([name isEqual:@"timezone"])
    [self buildTimeZone];
  else if ([name isEqual:@"network"])
    [self buildNetwork];
  else if ([name isEqual:@"install"])
    [self buildInstall];
  else
    [self buildFind];

  [back setEnabled:step > 0];
  [next setTitle:[name isEqual:@"install"] ? @"Install…" : last ? @"Done" : @"Continue"];
  if (reopened || (last && ![name isEqual:@"install"]))
    [skip setHidden:YES];
  else
    {
      [skip setHidden:NO];
      [skip setTitle:[name isEqual:@"install"] ? @"Keep Trying" : @"Skip to the End"];
    }
  [page setNeedsDisplay:YES];
}

- (void)heading:(NSString *)text sub:(NSString *)sub
{
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 15, WLPageWidth - 2 * WLMargin, 20),
                            text, 15, YES, NO)];
  if (sub != nil)
    [page addSubview:WLLabel (NSMakeRect (WLMargin, 40, WLPageWidth - 2 * WLMargin, 34),
                              sub, 13, NO, YES)];
}

- (void)note:(NSString *)text at:(CGFloat)y height:(CGFloat)h
{
  NSBox *box = AUTORELEASE ([[NSBox alloc]
                              initWithFrame:NSMakeRect (WLMargin, y, WLPageWidth - 2 * WLMargin, h)]);
  [box setTitlePosition:NSNoTitle];
  [box setBorderType:NSLineBorder];
  [box setContentViewMargins:NSMakeSize (8, 6)];
  [[box contentView] addSubview:WLLabel (NSMakeRect (0, 0, WLPageWidth - 2 * WLMargin - 20, h - 14),
                                         text, WLSmallSize, NO, YES)];
  [page addSubview:box];
}

/* -- Welcome -- */

- (void)buildWelcome
{
  NSImageView *cube = AUTORELEASE ([[NSImageView alloc]
                                     initWithFrame:NSMakeRect (WLMargin, 20, 64, 64)]);

  [cube setImage:[NSImage imageNamed:@"Welcome.png"]];
  [cube setImageScaling:NSImageScaleProportionallyUpOrDown];
  [page addSubview:cube];
  [page addSubview:WLLabel (NSMakeRect (WLMargin + 80, 30, 300, 20),
                            @"Welcome to NextBSD", 15, YES, NO)];
  [page addSubview:WLLabel (NSMakeRect (WLMargin + 80, 52, 320, 20),
                            live ? @"You are trying NextBSD from live media."
                                 : @"A few questions, then the desktop is yours.",
                            13, NO, YES)];
  [self note:(live
              ? @"Running from live media. Nothing is written to disk: look around as "
                @"long as you like, and install when you are ready."
              : @"Everything asked here can be changed later. The desktop style is in "
                @"Workspace → Preferences → Desktop; the rest is in the settings apps, "
                @"under Preferences in the Dock.")
          at:104 height:62];
}

/* -- Your desktop -- */

- (void)applyDesktop
{
  /* Workspace's own presets, as its Desktop tab applies them. */
  [[NSDistributedNotificationCenter defaultCenter]
      postNotificationName:@"org.nextbsd.Workspace.ApplyDesktopStyle"
                    object:nil
                  userInfo:[NSDictionary dictionaryWithObjectsAndKeys:
                              style == 1 ? @"mac" : style == 2 ? @"windows" : @"next", @"style",
                              light ? @"light" : @"dark", @"appearance", nil]
        deliverImmediately:YES];
}

- (void)chooseStyle:(id)sender
{
  NSEnumerator *e = [cards objectEnumerator];
  WLStyleCard *card;

  style = [sender preset];
  while ((card = [e nextObject]) != nil)
    [card setChosen:[card preset] == style];
  [self applyDesktop];
}

- (void)chooseLook:(id)sender
{
  NSEnumerator *e = [looks objectEnumerator];
  WLLookButton *look;

  light = [sender isLight];
  while ((look = [e nextObject]) != nil)
    [look setChosen:[look isLight] == light];
  [self applyDesktop];
}

/* KeyboardOptions with Command and Option swapped on a PC keyboard, or
   not: WindowServer's setting, saved as Keyboard saves it. */
- (void)toggleMacKeys:(id)sender
{
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *ws = [NSMutableDictionary dictionaryWithDictionary:
                               [defaults persistentDomainForName:WLWindowServerDomain]];
  NSString *now = [ws objectForKey:@"KeyboardOptions"];
  NSMutableArray *options = [NSMutableArray array];
  NSEnumerator *e = [[now length] ? [now componentsSeparatedByString:@","] : [NSArray array]
                       objectEnumerator];
  NSString *o;

  macKeys = [sender state] == NSOnState;
  while ((o = [e nextObject]) != nil)
    if ([o length] && ![o isEqual:WLMacKeysOption])
      [options addObject:o];
  if (macKeys)
    [options addObject:WLMacKeysOption];
  now = [options componentsJoinedByString:@","];
  WLRun (WLWsctl, [NSArray arrayWithObjects:@"settings", @"set", @"KeyboardOptions", now, nil]);
  [ws setObject:now forKey:@"KeyboardOptions"];
  [defaults setPersistentDomain:ws forName:WLWindowServerDomain];
  [defaults synchronize];
}

- (void)buildDesktop
{
  NSArray *names = [NSArray arrayWithObjects:@"NeXT", @"Mac", @"Windows", nil];
  NSArray *details = [NSArray arrayWithObjects:
      @"Dock at the right, menus that float, miniaturize and close.",
      @"Dock at the bottom, one menu bar at the top, close at the left.",
      @"A taskbar with a Start menu, menus in each window, close at the right.", nil];
  CGFloat w = floor ((WLPageWidth - 2 * WLMargin - 2 * WLGap) / 3);
  NSUInteger i;
  NSButton *box;

  [self heading:@"Which desktop are you used to?"
            sub:@"NextBSD puts its Dock, menus and window buttons where you expect them."];
  ASSIGN (cards, [NSMutableArray array]);
  for (i = 0; i < 3; i++)
    {
      WLStyleCard *card = AUTORELEASE ([[WLStyleCard alloc]
          initWithFrame:NSMakeRect (WLMargin + i * (w + WLGap), 80, w, 178)
                 preset:i title:[names objectAtIndex:i] detail:[details objectAtIndex:i]]);
      [card setTarget:self];
      [card setAction:@selector (chooseStyle:)];
      [card setChosen:(NSInteger)i == style];
      [cards addObject:card];
      [page addSubview:card];
    }
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 275, 84, 18), @"Appearance:", 13, NO, YES)];
  ASSIGN (looks, [NSMutableArray array]);
  for (i = 0; i < 2; i++)
    {
      WLLookButton *look = AUTORELEASE ([[WLLookButton alloc]
          initWithFrame:NSMakeRect (WLMargin + 92 + i * 84, 272, 80, 24) light:i == 1]);
      [look setTarget:self];
      [look setAction:@selector (chooseLook:)];
      [look setChosen:(i == 1) == light];
      [looks addObject:look];
      [page addSubview:look];
    }
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 309, 84, 18), @"Keyboard:", 13, NO, YES)];
  box = AUTORELEASE ([[NSButton alloc] initWithFrame:NSMakeRect (WLMargin + 92, 308, 320,
                                                                WLSwitchHeight)]);
  [box setButtonType:NSSwitchButton];
  [box setTitle:@"Make a PC keyboard act like a Mac keyboard"];
  [box setState:macKeys ? NSOnState : NSOffState];
  [box setTarget:self];
  [box setAction:@selector (toggleMacKeys:)];
  [page addSubview:box];
  [page addSubview:WLLabel (NSMakeRect (WLMargin + 92, 331, WLPageWidth - 2 * WLMargin - 92, 32),
                            @"On: Command is the key next to the space bar (Alt), as on a Mac. "
                            @"Off: Command is the Windows key.", 11, NO, YES)];
}

/* -- Language -- */

- (void)buildLanguage
{
  NSArray *langs = [NSArray arrayWithObjects:@"English", @"Deutsch", @"Français",
      @"Español", @"Italiano", @"Português", @"Nederlands", @"Svenska", @"日本語", nil];
  NSArray *layouts = [NSArray arrayWithObjects:@"English (US)", @"English (UK)",
      @"German", @"French", @"Spanish", @"Italian", @"Portuguese", @"Dutch", @"Swedish",
      @"Japanese", nil];
  NSString *layout = [WLRun (WLWsctl, [NSArray arrayWithObjects:@"settings", @"get",
                                         @"KeyboardLayout", nil])
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSArray *codes = [NSArray arrayWithObjects:@"us", @"gb", @"de", @"fr", @"es", @"it",
      @"pt", @"nl", @"se", @"jp", nil];
  NSUInteger i;

  [self heading:@"Language and keyboard"
            sub:@"The keyboard below is the one in use now."];
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 83, 84, 18), @"Language:", 13, NO, YES)];
  languagePopUp = AUTORELEASE ([[NSPopUpButton alloc]
                                 initWithFrame:NSMakeRect (WLMargin + 92, 80, 220, 22) pullsDown:NO]);
  [languagePopUp addItemsWithTitles:langs];
  [page addSubview:languagePopUp];
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 80 + 22 + WLRowGap + 3, 84, 18),
                            @"Keyboard:", 13, NO, YES)];
  layoutPopUp = AUTORELEASE ([[NSPopUpButton alloc]
                               initWithFrame:NSMakeRect (WLMargin + 92, 80 + 22 + WLRowGap,
                                                         220, 22) pullsDown:NO]);
  [layoutPopUp addItemsWithTitles:layouts];
  for (i = 0; i < [codes count]; i++)
    {
      [[layoutPopUp itemAtIndex:i] setRepresentedObject:[codes objectAtIndex:i]];
      if ([layout hasPrefix:[codes objectAtIndex:i]])
        [layoutPopUp selectItemAtIndex:i];
    }
  [page addSubview:layoutPopUp];
  [self note:@"A new language is used from the next login. More layouts, and a second "
             @"one to switch to, are in Keyboard."
          at:160 height:48];
}

/* -- Time zone: a search over the system's city list -- */

- (void)filterZones:(id)sender
{
  NSString *text = [[zoneSearch stringValue] lowercaseString];
  NSArray *words = [text componentsSeparatedByString:@" "];
  NSMutableArray *found = [NSMutableArray array];
  NSEnumerator *e = [zones objectEnumerator];
  DTZone *z;

  while ((z = [e nextObject]) != nil)
    if ([text length] == 0 || [z matches:words])
      [found addObject:z];
  ASSIGN (shownZones, found);
  [zoneTable reloadData];
}

- (NSInteger)numberOfRowsInTableView:(NSTableView *)table
{
  return table == zoneTable ? (NSInteger)[shownZones count] : (NSInteger)[networks count];
}

- (id)tableView:(NSTableView *)table objectValueForTableColumn:(NSTableColumn *)column
            row:(NSInteger)row
{
  if (table == zoneTable)
    {
      DTZone *z = [shownZones objectAtIndex:row];
      if ([[column identifier] isEqual:@"time"])
        {
          NSCalendarDate *now = [NSCalendarDate calendarDate];
          [now setTimeZone:[NSTimeZone timeZoneWithName:[z name]]];
          return [now descriptionWithCalendarFormat:@"%H:%M"];
        }
      return [[column identifier] isEqual:@"city"] ? [z city] : [z country];
    }
  {
    NSDictionary *n = [networks objectAtIndex:row];
    return [[column identifier] isEqual:@"name"] ? [n objectForKey:@"ssid"]
                                                 : [n objectForKey:@"security"];
  }
}

- (void)tableViewSelectionDidChange:(NSNotification *)note
{
  if ([note object] == zoneTable)
    {
      NSInteger row = [zoneTable selectedRow];
      if (row >= 0)
        {
          DTZone *z = [shownZones objectAtIndex:row];
          ASSIGN (zoneName, [z name]);
          [zoneChosen setStringValue:[NSString stringWithFormat:@"Chosen: %@ (%@)",
                                        [z city], [z name]]];
        }
      return;
    }
  {
    NSInteger row = [netTable selectedRow];
    BOOL secured = row >= 0 && ![[[networks objectAtIndex:row] objectForKey:@"security"]
                                  isEqual:@"open"];
    [passphrase setEnabled:secured];
    [next setTitle:row >= 0 ? @"Join" : @"Continue"];
  }
}

- (NSTableView *)tableIn:(NSRect)frame columns:(NSArray *)ids widths:(NSArray *)widths
{
  NSScrollView *scroll = AUTORELEASE ([[NSScrollView alloc] initWithFrame:frame]);
  NSTableView *table = AUTORELEASE ([[NSTableView alloc]
                                      initWithFrame:NSMakeRect (0, 0, NSWidth (frame), NSHeight (frame))]);
  NSUInteger i;

  for (i = 0; i < [ids count]; i++)
    {
      NSTableColumn *c = AUTORELEASE ([[NSTableColumn alloc] initWithIdentifier:[ids objectAtIndex:i]]);
      [c setWidth:[[widths objectAtIndex:i] floatValue]];
      [c setEditable:NO];
      [table addTableColumn:c];
    }
  [table setHeaderView:nil];
  [table setDataSource:(id)self];
  [table setDelegate:(id)self];
  [scroll setDocumentView:table];
  [scroll setHasVerticalScroller:YES];
  [scroll setBorderType:NSBezelBorder];
  [page addSubview:scroll];
  return table;
}

- (void)buildTimeZone
{
  CGFloat w = WLPageWidth - 2 * WLMargin;

  [self heading:@"Time zone"
            sub:@"The clock is set from the network. Search for your city, or the nearest large one."];
  if (zones == nil)
    zones = RETAIN (DTZonesLoad ());
  zoneSearch = AUTORELEASE ([[NSSearchField alloc] initWithFrame:NSMakeRect (WLMargin, 78, w, 22)]);
  [zoneSearch setTarget:self];
  [zoneSearch setAction:@selector (filterZones:)];
  [[zoneSearch cell] setPlaceholderString:@"Search cities and countries"];
  [page addSubview:zoneSearch];
  zoneTable = [self tableIn:NSMakeRect (WLMargin, 108, w, 196)
                    columns:[NSArray arrayWithObjects:@"city", @"country", @"time", nil]
                     widths:[NSArray arrayWithObjects:[NSNumber numberWithFloat:170],
                                       [NSNumber numberWithFloat:150],
                                       [NSNumber numberWithFloat:60], nil]];
  zoneChosen = WLLabel (NSMakeRect (WLMargin, 312, w, 18),
                        zoneName ? [NSString stringWithFormat:@"Chosen: %@", zoneName]
                                 : @"Not set. Pick a city, or search for one.",
                        WLSmallSize, NO, YES);
  [page addSubview:zoneChosen];
  [self filterZones:nil];
  [window makeFirstResponder:zoneSearch];
}

- (BOOL)applyTimeZone
{
  NBAuthorization *auth;
  int status;

  if (zoneName == nil)
    return YES;
  auth = [NBAuthorization authorizationWithRight:@"org.nextbsd.settings.datetime"];
  if (![NBAuthorizationPanel obtainAuthorization:auth reason:@"set the time zone"
                                       forWindow:window])
    return NO;
  status = [NBSettingsHelper setTimeZone:zoneName authorization:auth];
  if (status != NBAuthorizationOK)
    {
      NSRunAlertPanel (@"Time zone", @"%@", @"OK", nil, nil,
                       [NBAuthorization messageForStatus:status]);
      return NO;
    }
  return YES;
}

/* -- Network -- */

- (void)scanNetworks
{
  NSArray *lines = [WLRun (WLWlan, [NSArray arrayWithObject:@"scan"])
                     componentsSeparatedByString:@"\n"];
  NSMutableArray *found = [NSMutableArray array];
  NSMutableSet *seen = [NSMutableSet set];
  NSUInteger i;

  /* SSID  BSSID  SIGNAL  CH  SECURITY, the SSID first and padded. */
  for (i = 1; i < [lines count]; i++)
    {
      NSString *line = [lines objectAtIndex:i];
      NSRange mac;
      NSString *ssid, *security;

      if ([line length] < 40)
        continue;
      mac = [line rangeOfString:@":" options:0];
      if (mac.location == NSNotFound || mac.location < 3)
        continue;
      ssid = [[line substringToIndex:mac.location - 2]
               stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
      security = [[[line componentsSeparatedByString:@" "] lastObject] uppercaseString];
      if ([ssid length] == 0 || [seen containsObject:ssid])
        continue;
      [seen addObject:ssid];
      [found addObject:[NSDictionary dictionaryWithObjectsAndKeys:ssid, @"ssid",
                          [security isEqual:@"NONE"] || [security length] == 0 ? @"open"
                                                                              : @"secured",
                          @"security", nil]];
    }
  ASSIGN (networks, found);
  [netTable reloadData];
}

- (void)watchNetwork:(NSTimer *)timer
{
  NSString *status = WLRun (WLWlan, [NSArray arrayWithObject:@"status"]);

  /* A cable plugged in, or the join finished: on to the next page. */
  if (WLWiredHasAddress ()
      || ([status rangeOfString:@"state:     connected"].location != NSNotFound))
    {
      [netTimer invalidate];
      netTimer = nil;
      step++;
      if (step >= [pages count])
        [self finish];
      else
        [self show];
    }
}

- (void)buildNetwork
{
  NSString *radios = WLRun (WLWlan, [NSArray arrayWithObject:@"list"]);
  CGFloat w = WLPageWidth - 2 * WLMargin;
  BOOL radio = [[radios stringByTrimmingCharactersInSet:
                  [NSCharacterSet whitespaceAndNewlineCharacterSet]] length] > 0;

  netTimer = [NSTimer scheduledTimerWithTimeInterval:2 target:self
                                            selector:@selector (watchNetwork:)
                                            userInfo:nil repeats:YES];
  if (!radio)
    {
      [self heading:@"No network yet" sub:@"No cable is plugged in and there is no wireless card."];
      [self note:@"Nothing to set up now. Plug in a cable at any time and NextBSD connects by "
                 @"itself. Until then the clock is not set from the network and Software "
                 @"cannot fetch apps."
              at:84 height:64];
      return;
    }
  [self heading:@"Connect to a network"
            sub:@"Choose a wireless network, or plug in a cable and this page moves on by itself."];
  netTable = [self tableIn:NSMakeRect (WLMargin, 80, w, 140)
                   columns:[NSArray arrayWithObjects:@"name", @"security", nil]
                    widths:[NSArray arrayWithObjects:[NSNumber numberWithFloat:300],
                                      [NSNumber numberWithFloat:80], nil]];
  [page addSubview:WLLabel (NSMakeRect (WLMargin, 233, 84, 18), @"Passphrase:", 13, NO, YES)];
  passphrase = AUTORELEASE ([[NSSecureTextField alloc]
                              initWithFrame:NSMakeRect (WLMargin + 92, 230, w - 92, 22)]);
  [passphrase setEnabled:NO];
  [page addSubview:passphrase];
  netStatus = WLLabel (NSMakeRect (WLMargin, 262, w, 34), @"", WLSmallSize, NO, YES);
  [page addSubview:netStatus];
  [self scanNetworks];
}

- (BOOL)joinNetwork
{
  NSInteger row = [netTable selectedRow];
  NSDictionary *n;
  NSMutableArray *args;

  if (netTable == nil || row < 0)
    return YES;		/* nothing chosen: go on */
  n = [networks objectAtIndex:row];
  args = [NSMutableArray arrayWithObjects:@"connect", [n objectForKey:@"ssid"], nil];
  if ([[n objectForKey:@"security"] isEqual:@"secured"])
    {
      if ([[passphrase stringValue] length] == 0)
        {
          [netStatus setStringValue:@"Type the network's passphrase, then Join."];
          return NO;
        }
      /* Always with the passphrase: wlan saves a network joined without
         one as open. */
      [args addObject:[passphrase stringValue]];
    }
  WLRun (WLWlan, args);
  [netStatus setStringValue:[NSString stringWithFormat:@"Joining %@… This page moves on "
                               @"once it is connected; a wrong passphrase is reported here.",
                               [n objectForKey:@"ssid"]]];
  return NO;			/* the timer moves on */
}

/* -- Where things are / Install -- */

- (void)row:(NSImage *)image title:(NSString *)title text:(NSString *)text y:(CGFloat)y
{
  NSImageView *iv = AUTORELEASE ([[NSImageView alloc] initWithFrame:NSMakeRect (WLMargin, y, 32, 32)]);
  [iv setImage:image];
  [iv setImageScaling:NSImageScaleProportionallyUpOrDown];
  [page addSubview:iv];
  [page addSubview:WLLabel (NSMakeRect (WLMargin + 44, y, 320, 18), title, 13, YES, NO)];
  [page addSubview:WLLabel (NSMakeRect (WLMargin + 44, y + 17, 360, 18), text, WLSmallSize, NO, YES)];
}

- (void)buildFind
{
  [self heading:@"Where things are" sub:nil];
  [self row:[NSImage imageNamed:@"Preferences.png"] title:@"Preferences"
       text:@"The settings apps, from the Dock." y:50];
  [self row:[[NSWorkspace sharedWorkspace] iconForFile:@"/System/Applications/Software.app"]
      title:@"Software" text:@"Find and install apps." y:96];
  [self row:[NSImage imageNamed:@"Welcome.png"] title:@"NextBSD Help"
       text:@"In every app's Help menu. Welcome is there too." y:142];
}

- (void)buildInstall
{
  [self heading:@"Install NextBSD on this computer"
            sub:@"Keep trying it from the media, or put it on a disk."];
  [self note:@"The installer asks its own questions, so they are not asked here."
          at:84 height:44];
}

/* Leaving a page applies what it asked; NO keeps the page open. */
- (BOOL)leavePage:(NSString *)name
{
  if ([name isEqual:@"language"])
    {
      NSArray *codes = [NSArray arrayWithObjects:@"English", @"German", @"French",
          @"Spanish", @"Italian", @"Portuguese", @"Dutch", @"Swedish", @"Japanese", nil];
      NSInteger i = [languagePopUp indexOfSelectedItem];
      NSString *layout = [[layoutPopUp selectedItem] representedObject];
      NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
      NSMutableDictionary *global = [NSMutableDictionary dictionaryWithDictionary:
                                       [defaults persistentDomainForName:NSGlobalDomain]];

      if (i > 0 && i < (NSInteger)[codes count])
        {
          [global setObject:[NSArray arrayWithObject:[codes objectAtIndex:i]]
                     forKey:@"NSLanguages"];
          [defaults setPersistentDomain:global forName:NSGlobalDomain];
        }
      if (layout != nil)
        {
          NSMutableDictionary *ws = [NSMutableDictionary dictionaryWithDictionary:
                                       [defaults persistentDomainForName:WLWindowServerDomain]];
          WLRun (WLWsctl, [NSArray arrayWithObjects:@"settings", @"set",
                             @"KeyboardLayout", layout, @"KeyboardVariant", @"", nil]);
          [ws setObject:layout forKey:@"KeyboardLayout"];
          [defaults setPersistentDomain:ws forName:WLWindowServerDomain];
        }
      [defaults synchronize];
    }
  else if ([name isEqual:@"timezone"])
    return [self applyTimeZone];
  else if ([name isEqual:@"network"])
    return [self joinNetwork];
  return YES;
}

@end
