/*
 * Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "MSController.h"
#import <GNUstepBase/GNUstep.h>

#include <errno.h>
#include <math.h>
#include <string.h>

/* Layout, in points: AppearanceMetrics.h (nextbsd/nextbsd#871). */
#define MSMargin 24.0		/* METRICS_CONTENT_SIDE_MARGIN */
#define MSTopMargin 15.0	/* METRICS_CONTENT_TOP_MARGIN */
#define MSBottomMargin 20.0	/* METRICS_CONTENT_BOTTOM_MARGIN */
#define MSWindowWidth 560.0
#define MSIconSize 48.0
#define MSButtonWidth 100.0	/* METRICS_BUTTON_MIN_WIDTH */
#define MSButtonHeight 20.0	/* METRICS_BUTTON_HEIGHT */
#define MSButtonGap 12.0	/* METRICS_BUTTON_HORIZ_INTERSPACE */
#define MSRowGap 16.0		/* METRICS_SPACE_16: controls stacked */
#define MSGroupGap 20.0		/* METRICS_SPACE_20: two groups */
#define MSBoxInset 16.0		/* METRICS_SPACE_16: a box's edge and content */
#define MSSwitchHeight 18.0	/* METRICS_RADIO_BUTTON_SIZE */
#define MSRadioLine 20.0	/* METRICS_RADIO_BUTTON_LINE_SPACING */
#define MSLabelWidth 150.0	/* "Double-click speed:" and the like */
#define MSSliderWidth 260.0
#define MSIndent 20.0		/* a caption or option under a switch */

/* Double-click speed, WindowServer's DoubleClickTime in ms; its
   default is 500. */
#define MSDoubleClickSlowest 1000
#define MSDoubleClickFastest 200
#define MSDoubleClickDefault 500

/* Scroll speed: the slider runs over log2 of ScrollSpeed. */
#define MSScrollSlowest (-2.0)	/* 0.25 */
#define MSScrollFastest 2.0	/* 4 */

/* The WindowServer keys Mouse changes; PointerSpeed is read for the
   tracking speed while MouseSpeed is empty. */
static NSArray *
MSKeys (void)
{
  return [NSArray arrayWithObjects:@"MouseSpeed", @"MouseAccelProfile",
                  @"LeftHanded", @"NaturalScrolling", @"ScrollSpeed",
                  @"DoubleClickTime", nil];
}

static NSDictionary *
MSTypes (void)
{
  NSNumber *b = [NSNumber numberWithInt:MSSettingBoolean];
  NSNumber *r = [NSNumber numberWithInt:MSSettingReal];
  NSNumber *s = [NSNumber numberWithInt:MSSettingString];
  NSNumber *i = [NSNumber numberWithInt:MSSettingInteger];

  return [NSDictionary dictionaryWithObjectsAndKeys:
                         r, @"MouseSpeed", r, @"PointerSpeed",
                         s, @"MouseAccelProfile", b, @"LeftHanded",
                         b, @"NaturalScrolling", r, @"ScrollSpeed",
                         i, @"DoubleClickTime", nil];
}

/* The milliseconds in effect: WindowServer's DoubleClickTime. */
static int
MSDoubleClickTime (MSSettings *settings)
{
  NSString *value = [settings valueForKey:@"DoubleClickTime"];
  int ms = value != nil ? [value intValue] : 0;

  if (ms < MSDoubleClickFastest || ms > MSDoubleClickSlowest)
    ms = MSDoubleClickDefault;
  return ms;
}

/* A view laid out from the top down. */
@interface MSFlippedView : NSView
@end

@implementation MSFlippedView
- (BOOL)isFlipped
{
  return YES;
}
@end

static NSTextField *
MSLabel (NSRect frame, NSString *text, NSFont *font)
{
  NSTextField *label = AUTORELEASE ([[NSTextField alloc] initWithFrame:frame]);
  [label setStringValue:(text != nil ? text : @"")];
  [label setEditable:NO];
  [label setSelectable:NO];
  [label setBordered:NO];
  [label setBezeled:NO];
  [label setDrawsBackground:NO];
  if (font != nil)
    [label setFont:font];
  return label;
}

/* A label right-aligned in the label column, for a control beside it. */
static NSTextField *
MSRowLabel (CGFloat y, NSString *text)
{
  NSTextField *label = MSLabel (NSMakeRect (0, y + 1, MSLabelWidth, 20), text,
                                nil);
  [label setAlignment:NSRightTextAlignment];
  return label;
}

static NSFont *
MSSmallFont (void)
{
  return [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
}

/* A small wrapped note; returns its height. */
static CGFloat
MSAddNote (NSView *view, CGFloat x, CGFloat y, CGFloat width, NSString *text,
           CGFloat height)
{
  NSTextField *note = MSLabel (NSMakeRect (x, y, width, height), text,
                               MSSmallFont ());
  [[note cell] setWraps:YES];
  [view addSubview:note];
  return height;
}

/* A NeXT-style group: a titled box around inner, at the given width. */
static NSBox *
MSGroup (NSString *title, NSView *inner, CGFloat width)
{
  NSBox *box = AUTORELEASE ([[NSBox alloc]
                              initWithFrame:NSMakeRect (0, 0, width, 100)]);

  [box setTitle:title];
  [box setTitlePosition:NSAtTop];
  [box setBorderType:NSGrooveBorder];
  [box setContentViewMargins:NSMakeSize (MSBoxInset, MSBoxInset)];
  [box setContentView:inner];
  [box sizeToFit];
  return box;
}

/* The inside width of a group as wide as the window's content. */
static CGFloat
MSGroupInnerWidth (void)
{
  NSBox *box = AUTORELEASE ([[NSBox alloc]
                              initWithFrame:NSMakeRect (0, 0, 400, 100)]);
  [box setTitle:@"X"];
  [box setTitlePosition:NSAtTop];
  [box setBorderType:NSGrooveBorder];
  [box setContentViewMargins:NSMakeSize (MSBoxInset, MSBoxInset)];
  return MSWindowWidth - 2 * MSMargin
    - (400 - NSWidth ([[box contentView] frame]));
}

static NSButton *
MSSwitch (NSRect frame, NSString *title, BOOL on, id target, SEL action)
{
  NSButton *button = AUTORELEASE ([[NSButton alloc] initWithFrame:frame]);

  [button setButtonType:NSSwitchButton];
  [button setTitle:title];
  [button setState:on ? NSOnState : NSOffState];
  [button setTarget:target];
  [button setAction:action];
  return button;
}

/* A slider in the control column with its two end labels under it;
   returns the height used. */
static CGFloat
MSAddSlider (NSView *view, CGFloat y, NSString *title, double min, double max,
             double value, NSString *low, NSString *high, id target,
             SEL action)
{
  CGFloat x = MSLabelWidth + 8;
  NSSlider *slider = AUTORELEASE ([[NSSlider alloc]
                                    initWithFrame:NSMakeRect (x, y + 1,
                                                              MSSliderWidth,
                                                              20)]);
  NSTextField *right;

  [view addSubview:MSRowLabel (y, title)];
  [slider setMinValue:min];
  [slider setMaxValue:max];
  [slider setDoubleValue:MIN (MAX (value, min), max)];
  [slider setContinuous:NO];
  [slider setTarget:target];
  [slider setAction:action];
  [view addSubview:slider];
  [view addSubview:MSLabel (NSMakeRect (x, y + 24, 100, 16), low,
                            MSSmallFont ())];
  right = MSLabel (NSMakeRect (x + MSSliderWidth - 100, y + 24, 100, 16), high,
                   MSSmallFont ());
  [right setAlignment:NSRightTextAlignment];
  [view addSubview:right];
  return 40;
}

@interface MSController (Private)
- (void)buildMenu;
- (void)reload;
- (void)rebuildContent;
- (NSArray *)mice;
- (NSView *)headerSection:(CGFloat)width;
- (NSView *)mouseSection:(CGFloat)width;
- (NSView *)scrollSection:(CGFloat)width;
- (NSView *)buttonRow:(CGFloat)width;
- (BOOL)report:(int)error what:(NSString *)what;
- (void)setTrackingSpeed:(id)sender;
- (void)toggleAcceleration:(id)sender;
- (void)choosePrimaryButton:(id)sender;
- (void)setDoubleClickSpeed:(id)sender;
- (void)toggleNaturalScrolling:(id)sender;
- (void)setScrollSpeed:(id)sender;
- (void)useDefaults:(id)sender;
- (void)revert:(id)sender;
@end

@implementation MSController

- (void)dealloc
{
  [settings invalidate];
  RELEASE (settings);
  RELEASE (window);
  RELEASE (openedWith);
  RELEASE (shownState);
  [super dealloc];
}

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
  NSImage *icon = [NSImage imageNamed:@"Mouse.png"];
  if (icon != nil)
    [NSApp setApplicationIconImage:icon];
  [self buildMenu];
  window = [[NSWindow alloc]
      initWithContentRect:NSMakeRect (200, 200, MSWindowWidth, 300)
                styleMask:NSTitledWindowMask | NSClosableWindowMask
                          | NSMiniaturizableWindowMask
                  backing:NSBackingStoreBuffered
                    defer:NO];
  [window setTitle:NSLocalizedString(@"Mouse", nil)];
  [window setReleasedWhenClosed:NO];
  [window setFrameAutosaveName:@"Mouse"];

  settings = [[MSSettings alloc] initWithTypes:MSTypes () delegate:self];
  [self reload];
  [window makeKeyAndOrderFront:self];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app
{
  return YES;
}

- (void)applicationWillTerminate:(NSNotification *)note
{
  [settings invalidate];
}

- (void)settingsDidChange:(MSSettings *)s
{
  [self reload];
}

@end

@implementation MSController (Private)

- (void)buildMenu
{
  NSMenu *menu = AUTORELEASE ([[NSMenu alloc] initWithTitle:NSLocalizedString(@"Mouse", nil)]);
  NSMenu *windows = AUTORELEASE ([[NSMenu alloc] initWithTitle:NSLocalizedString(@"Window", nil)]);
  id<NSMenuItem> item;

  [menu addItemWithTitle:NSLocalizedString(@"About Mouse", nil)
                  action:@selector (orderFrontStandardAboutPanel:)
           keyEquivalent:@""];
  item = [menu addItemWithTitle:NSLocalizedString(@"Window", nil) action:NULL keyEquivalent:@""];
  [windows addItemWithTitle:NSLocalizedString(@"Minimize", nil)
                     action:@selector (performMiniaturize:)
              keyEquivalent:@"m"];
  [windows addItemWithTitle:NSLocalizedString(@"Close", nil)
                     action:@selector (performClose:)
              keyEquivalent:@"w"];
  [menu setSubmenu:windows forItem:item];
  [NSApp setWindowsMenu:windows];
  [menu addItemWithTitle:NSLocalizedString(@"Hide", nil) action:@selector (hide:) keyEquivalent:@"h"];
  [menu addItemWithTitle:NSLocalizedString(@"Quit", nil) action:@selector (terminate:) keyEquivalent:@"q"];
  [NSApp setMainMenu:menu];
}

/* Rebuild the window if anything shown changed. */
- (void)reload
{
  NSString *state;

  /* Revert goes back to the values from the first time they could be
     read. */
  if (openedWith == nil && [settings canChangeSettings]
      && [[settings values] count] > 0)
    ASSIGN (openedWith, [settings snapshotOfKeys:MSKeys ()]);

  state = [NSString stringWithFormat:@"%d %d\n%@\n%@",
                    (int) [settings isConnected],
                    (int) [settings canChangeSettings],
                    [self mice], [settings values]];
  if ([state isEqual:shownState])
    return;
  ASSIGN (shownState, state);
  [self rebuildContent];
}

/*
 * The mice WindowServer has: pointers that aren't touchpads, leaving
 * out two that aren't a mouse someone holds: FreeBSD's "System mouse"
 * (sysmouse, every moused mouse together, each also listed on its
 * own) and the mouse half of a touchpad ("VEN_04F3:00 04F3:31D1
 * Mouse" beside "... TouchPad"), which reports its buttons.
 */
- (NSArray *)mice
{
  NSMutableArray *names = [NSMutableArray array];
  NSMutableSet *touchpads = [NSMutableSet set];
  NSArray *devices = [settings devices];
  NSEnumerator *e;
  NSDictionary *device;

  e = [devices objectEnumerator];
  while ((device = [e nextObject]) != nil)
    if ([[device objectForKey:@"flags"] unsignedIntValue] & MSInputTouchpad)
      {
        NSString *name = [device objectForKey:@"name"];
        NSRange r = [name rangeOfString:@" " options:NSBackwardsSearch];
        if (r.location != NSNotFound)
          [touchpads addObject:[name substringToIndex:r.location]];
      }

  e = [devices objectEnumerator];
  while ((device = [e nextObject]) != nil)
    {
      NSString *name = [device objectForKey:@"name"];
      NSRange r = [name rangeOfString:@" " options:NSBackwardsSearch];

      if (!([[device objectForKey:@"flags"] unsignedIntValue] & MSInputMouse))
        continue;
      if ([name isEqual:@"System mouse"])
        continue;
      if (r.location != NSNotFound
          && [touchpads containsObject:[name substringToIndex:r.location]])
        continue;
      [names addObject:name];
    }
  return names;
}

- (void)rebuildContent
{
  MSFlippedView *content;
  NSMutableArray *sections = [NSMutableArray array];
  CGFloat inner = MSGroupInnerWidth ();
  CGFloat groupWidth = MSWindowWidth - 2 * MSMargin;
  CGFloat height, y;
  NSString *note = nil;
  NSRect frame, newFrame;
  NSUInteger i;

  if (![settings isConnected])
    note = NSLocalizedString(@"WindowServer isn't running. Mouse will connect when it starts.", nil);
  else if (![settings canChangeSettings])
    note = NSLocalizedString(@"This WindowServer can't change mouse settings.", nil);

  if (note == nil)
    {
      [sections addObject:[self headerSection:groupWidth]];
      if ([[self mice] count] > 0)
        {
          [sections addObject:MSGroup (NSLocalizedString(@"Mouse", nil), [self mouseSection:inner],
                                       groupWidth)];
          [sections addObject:MSGroup (NSLocalizedString(@"Scrolling", nil),
                                       [self scrollSection:inner], groupWidth)];
          [sections addObject:[self buttonRow:groupWidth]];
        }
    }

  height = MSTopMargin;
  for (i = 0; i < [sections count]; i++)
    height += NSHeight ([[sections objectAtIndex:i] frame]) + MSGroupGap;
  if (note != nil)
    height += 30;
  height += MSBottomMargin - MSGroupGap;
  height = MAX (height, 120);

  content = AUTORELEASE ([[MSFlippedView alloc]
                           initWithFrame:NSMakeRect (0, 0, MSWindowWidth,
                                                     height)]);
  y = MSTopMargin;
  for (i = 0; i < [sections count]; i++)
    {
      NSView *section = [sections objectAtIndex:i];
      [section setFrameOrigin:NSMakePoint (MSMargin, y)];
      [content addSubview:section];
      y += NSHeight ([section frame]) + MSGroupGap;
    }
  if (note != nil)
    [content addSubview:MSLabel (NSMakeRect (MSMargin, y,
                                             MSWindowWidth - 2 * MSMargin, 20),
                                 note, nil)];

  /* Keep the window's top left where it is. */
  frame = [window frame];
  newFrame = [window frameRectForContentRect:
                       NSMakeRect (0, 0, MSWindowWidth, height)];
  newFrame.origin.x = frame.origin.x;
  newFrame.origin.y = NSMaxY (frame) - newFrame.size.height;
  [window setContentView:content];
  [window setFrame:newFrame display:YES];
}

/* ---- the sections ---- */

/* The icon and the mice's names, or that there's none. */
- (NSView *)headerSection:(CGFloat)width
{
  MSFlippedView *view = AUTORELEASE ([[MSFlippedView alloc]
                                       initWithFrame:NSMakeRect (0, 0, width,
                                                                 MSIconSize)]);
  NSArray *mice = [self mice];
  NSImageView *icon;
  CGFloat x = MSIconSize + MSRowGap;
  NSString *title, *detail;

  icon = AUTORELEASE ([[NSImageView alloc]
                        initWithFrame:NSMakeRect (0, 0, MSIconSize, MSIconSize)]);
  [icon setImage:[NSApp applicationIconImage]];
  [icon setImageScaling:NSScaleProportionally];
  [icon setEditable:NO];
  [view addSubview:icon];

  if ([mice count] == 0)
    {
      title = NSLocalizedString(@"No mouse found", nil);
      detail = NSLocalizedString(@"Connect a mouse, or pair one in Bluetooth, and its settings "
               @"appear here.", nil);
    }
  else
    {
      title = [mice count] > 1 ? NSLocalizedString(@"Mice", nil) : NSLocalizedString(@"Mouse", nil);
      detail = [mice componentsJoinedByString:@", "];
    }
  [view addSubview:MSLabel (NSMakeRect (x, 4, width - x, 20), title,
                            [NSFont boldSystemFontOfSize:13])];
  [view addSubview:MSLabel (NSMakeRect (x, 26, width - x, 16), detail,
                            MSSmallFont ())];
  return view;
}

- (NSView *)mouseSection:(CGFloat)width
{
  MSFlippedView *view = AUTORELEASE ([[MSFlippedView alloc]
                                       initWithFrame:NSMakeRect (0, 0, width, 10)]);
  NSString *speed = [settings valueForKey:@"MouseSpeed"];
  NSString *profile = [settings valueForKey:@"MouseAccelProfile"];
  NSButtonCell *cell;
  NSMatrix *primary;
  CGFloat x = MSLabelWidth + 8, y = 0;

  /* An empty MouseSpeed follows PointerSpeed. */
  y += MSAddSlider (view, y, NSLocalizedString(@"Tracking speed:", nil), -1, 1,
                    [speed length] > 0 ? [speed doubleValue]
                                       : [settings doubleForKey:@"PointerSpeed"],
                    NSLocalizedString(@"Slow", nil), NSLocalizedString(@"Fast", nil), self, @selector (setTrackingSpeed:));
  y += MSRowGap;

  [view addSubview:MSSwitch (NSMakeRect (x, y, 300, MSSwitchHeight),
                             NSLocalizedString(@"Pointer acceleration", nil),
                             [profile caseInsensitiveCompare:@"flat"]
                               != NSOrderedSame,
                             self, @selector (toggleAcceleration:))];
  y += MSSwitchHeight;
  y += MSAddNote (view, x + MSIndent, y, width - x - MSIndent,
                  NSLocalizedString(@"The pointer goes further when the mouse moves faster. "
                  @"Off, it goes the same distance however fast.", nil), 30);
  y += MSRowGap;

  [view addSubview:MSRowLabel (y, NSLocalizedString(@"Primary button:", nil))];
  cell = AUTORELEASE ([[NSButtonCell alloc] init]);
  [cell setButtonType:NSRadioButton];
  primary = AUTORELEASE ([[NSMatrix alloc]
                           initWithFrame:NSMakeRect (x, y + 1, 160, MSSwitchHeight)
                                    mode:NSRadioModeMatrix
                               prototype:cell
                            numberOfRows:1
                         numberOfColumns:2]);
  [primary setCellSize:NSMakeSize (80, MSSwitchHeight)];
  [[primary cellAtRow:0 column:0] setTitle:NSLocalizedString(@"Left", nil)];
  [[primary cellAtRow:0 column:1] setTitle:NSLocalizedString(@"Right", nil)];
  [primary selectCellAtRow:0
                    column:[settings boolForKey:@"LeftHanded"] ? 1 : 0];
  [primary setTarget:self];
  [primary setAction:@selector (choosePrimaryButton:)];
  [view addSubview:primary];
  y += MSRadioLine + 2;
  y += MSAddNote (view, x, y, width - x,
                  NSLocalizedString(@"Right swaps the buttons of the trackpad too.", nil), 16);
  y += MSRowGap;

  /* Fast at the right: the slider runs the other way from the time. */
  y += MSAddSlider (view, y, NSLocalizedString(@"Double-click speed:", nil),
                    -MSDoubleClickSlowest, -MSDoubleClickFastest,
                    -MSDoubleClickTime (settings), NSLocalizedString(@"Slow", nil), NSLocalizedString(@"Fast", nil), self,
                    @selector (setDoubleClickSpeed:));

  [view setFrameSize:NSMakeSize (width, y)];
  return view;
}

- (NSView *)scrollSection:(CGFloat)width
{
  MSFlippedView *view = AUTORELEASE ([[MSFlippedView alloc]
                                       initWithFrame:NSMakeRect (0, 0, width, 10)]);
  double speed = [settings doubleForKey:@"ScrollSpeed"];
  CGFloat x = MSLabelWidth + 8, y = 0;

  [view addSubview:MSSwitch (NSMakeRect (x, y, 300, MSSwitchHeight),
                             NSLocalizedString(@"Natural scrolling", nil),
                             [settings boolForKey:@"NaturalScrolling"], self,
                             @selector (toggleNaturalScrolling:))];
  y += MSSwitchHeight;
  y += MSAddNote (view, x + MSIndent, y, width - x - MSIndent,
                  NSLocalizedString(@"Content follows the wheel, as it follows your fingers on "
                  @"a trackpad.", nil), 30);
  y += MSRowGap;

  y += MSAddSlider (view, y, NSLocalizedString(@"Scroll speed:", nil), MSScrollSlowest, MSScrollFastest,
                    speed > 0 ? log2 (speed) : 0, NSLocalizedString(@"Slow", nil), NSLocalizedString(@"Fast", nil), self,
                    @selector (setScrollSpeed:));
  y += 4;
  y += MSAddNote (view, 0, y, width,
                  NSLocalizedString(@"The scroll direction and speed are the trackpad's too.", nil),
                  16);

  [view setFrameSize:NSMakeSize (width, y)];
  return view;
}

/* Defaults and Revert, at the right. */
- (NSView *)buttonRow:(CGFloat)width
{
  MSFlippedView *view = AUTORELEASE ([[MSFlippedView alloc]
                                       initWithFrame:NSMakeRect (0, 0, width,
                                                                 MSButtonHeight)]);
  NSButton *button;

  button = AUTORELEASE ([[NSButton alloc]
      initWithFrame:NSMakeRect (width - 2 * MSButtonWidth - MSButtonGap, 0,
                                MSButtonWidth,
                                MSButtonHeight)]);
  [button setTitle:NSLocalizedString(@"Defaults", nil)];
  [button setTarget:self];
  [button setAction:@selector (useDefaults:)];
  [view addSubview:button];

  button = AUTORELEASE ([[NSButton alloc]
      initWithFrame:NSMakeRect (width - MSButtonWidth, 0, MSButtonWidth,
                                MSButtonHeight)]);
  [button setTitle:NSLocalizedString(@"Revert", nil)];
  [button setTarget:self];
  [button setAction:@selector (revert:)];
  [button setEnabled:openedWith != nil];
  [view addSubview:button];
  return view;
}

/* An alert for a change WindowServer refused. YES if error is 0. */
- (BOOL)report:(int)error what:(NSString *)what
{
  NSString *why;

  if (error == 0)
    return YES;
  if (error == EPERM)
    why = NSLocalizedString(@"Only the user logged in at the display can change it.", nil);
  else if (error == EINVAL)
    why = [NSString stringWithFormat:NSLocalizedString(@"WindowServer doesn't accept that, so "
                    @"Mouse couldn't %@.", nil), what];
  else
    why = [NSString stringWithFormat:NSLocalizedString(@"WindowServer couldn't %@ (%s).", nil), what,
                    strerror (error)];
  NSRunAlertPanel (NSLocalizedString(@"Mouse", nil), @"%@", @"OK", nil, nil, why);
  return NO;
}

/* ---- actions ---- */

/* After each, the window shows what WindowServer has, even when the
   change was refused. */
#define MSChanged()		\
  do {				\
    DESTROY (shownState);	\
    [self reload];		\
  } while (0)

- (void)setTrackingSpeed:(id)sender
{
  /* Steps of 0.05 */
  double speed = round ([sender doubleValue] * 20.0) / 20.0;

  [self report:[settings setDouble:speed forKey:@"MouseSpeed"]
          what:NSLocalizedString(@"change the tracking speed", nil)];
  MSChanged ();
}

- (void)toggleAcceleration:(id)sender
{
  [self report:[settings setValue:([sender state] == NSOnState
                                   ? @"adaptive" : @"flat")
                           forKey:@"MouseAccelProfile"]
          what:NSLocalizedString(@"change pointer acceleration", nil)];
  MSChanged ();
}

- (void)choosePrimaryButton:(id)sender
{
  [self report:[settings setBool:[sender selectedColumn] == 1
                          forKey:@"LeftHanded"]
          what:NSLocalizedString(@"change the primary button", nil)];
  MSChanged ();
}

- (void)setDoubleClickSpeed:(id)sender
{
  /* Steps of 50 ms */
  int ms = (int) lrint (-[sender doubleValue] / 50.0) * 50;

  [self report:[settings setValue:[NSString stringWithFormat:@"%d", ms]
                           forKey:@"DoubleClickTime"]
          what:NSLocalizedString(@"change the double-click speed", nil)];
  MSChanged ();
}

- (void)toggleNaturalScrolling:(id)sender
{
  [self report:[settings setBool:[sender state] == NSOnState
                          forKey:@"NaturalScrolling"]
          what:NSLocalizedString(@"change the scroll direction", nil)];
  MSChanged ();
}

- (void)setScrollSpeed:(id)sender
{
  double speed = exp2 ([sender doubleValue]);

  /* Close to normal is normal. */
  if (fabs (speed - 1.0) < 0.06)
    speed = 1.0;
  [self report:[settings setDouble:speed forKey:@"ScrollSpeed"]
          what:NSLocalizedString(@"change the scroll speed", nil)];
  MSChanged ();
}

- (void)useDefaults:(id)sender
{
  [self report:[settings resetKeys:MSKeys ()]
          what:NSLocalizedString(@"go back to the defaults", nil)];
  MSChanged ();
}

- (void)revert:(id)sender
{
  if (openedWith != nil)
    [self report:[settings restore:openedWith]
            what:NSLocalizedString(@"go back to the earlier settings", nil)];
  MSChanged ();
}

@end
