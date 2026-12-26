/*
 * Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "ULAccountPanel.h"
#import "ULAccounts.h"
#import <GNUstepBase/GNUstep.h>

#include <math.h>

/* As NBAuthorizationPanel's; spacing from AppearanceMetrics.h
   (nextbsd/nextbsd#871). */
#define ULPanelWidth 460.0
#define ULPanelMargin 24.0	/* METRICS_CONTENT_SIDE_MARGIN, METRICS_ICON_TOP */
#define ULPanelBottom 20.0	/* METRICS_CONTENT_BOTTOM_MARGIN */
#define ULIconSize 48.0
#define ULLabelWidth 120.0
#define ULTextX (ULPanelMargin + ULIconSize + 16)	/* METRICS_SPACE_16 */
#define ULFieldX (ULTextX + ULLabelWidth + 8)	/* METRICS_SPACE_8 */
#define ULFieldWidth (ULPanelWidth - ULFieldX - ULPanelMargin)
#define ULTitleHeight 22.0
#define ULTitleGap 8.0		/* METRICS_TITLE_MESSAGE_GAP */
#define ULMessageHeight 36.0
#define ULErrorHeight 18.0
#define ULLabelGap 8.0		/* METRICS_SPACE_8 */
#define ULRowGap 16.0		/* METRICS_SPACE_16: controls stacked */
#define ULGroupGap 20.0		/* METRICS_SPACE_20: two groups */
#define ULFieldHeight 22.0	/* METRICS_TEXT_INPUT_FIELD_HEIGHT */
#define ULSwitchHeight 18.0	/* METRICS_RADIO_BUTTON_SIZE */
#define ULButtonHeight 20.0	/* METRICS_BUTTON_HEIGHT */
#define ULButtonWidth 100.0	/* METRICS_BUTTON_MIN_WIDTH */
#define ULOKWidth 140.0		/* "Change Password" */
#define ULButtonGap 12.0	/* METRICS_BUTTON_HORIZ_INTERSPACE */
#define ULFieldStep (ULFieldHeight + ULRowGap)
/* The panel's top to the first field's bottom: the title, the message,
   then the fields. */
#define ULFieldsTop (ULPanelMargin + ULTitleHeight + ULTitleGap \
                     + ULMessageHeight + ULGroupGap + ULFieldHeight)
/* The panel's bottom to the last control's bottom: the buttons, then the
   error line. */
#define ULButtonsTop (ULPanelBottom + ULButtonHeight + ULGroupGap \
                      + ULErrorHeight + ULLabelGap)

static NSTextField *
ULLabel (NSRect frame, NSString *text, NSFont *font)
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

@interface ULAccountPanel (Private)
- (void)newPanelWithHeight:(CGFloat)height title:(NSString *)title
                      text:(NSString *)text;
- (id)field:(Class)class label:(NSString *)label y:(CGFloat)y;
- (void)buttons:(NSString *)ok y:(CGFloat)y;
- (NSInteger)runOver:(NSWindow *)window first:(NSView *)first;
- (BOOL)passwordsMatch;
- (void)ok:(id)sender;
- (void)cancel:(id)sender;
@end

@implementation ULAccountPanel

+ (NSDictionary *)runNewAccountTakenNames:(NSArray *)names
                                forWindow:(NSWindow *)window
{
  ULAccountPanel *p = AUTORELEASE ([[self alloc] init]);
  CGFloat height = ULFieldsTop + 3 * ULFieldStep + ULRowGap + ULSwitchHeight
                   + ULButtonsTop;
  CGFloat y = height - ULFieldsTop;

  ASSIGN (p->taken, names);
  [p newPanelWithHeight:height title:NSLocalizedString(@"Add a user", nil)
                   text:NSLocalizedString(@"The account's home will be in /Local/Users. Leave "
                        @"the password empty for an account without one.", nil)];
  p->fullName = [p field:[NSTextField class] label:NSLocalizedString(@"Full name:", nil) y:y];
  [p->fullName setDelegate:p];
  y -= ULFieldStep;
  p->shortName = [p field:[NSTextField class] label:NSLocalizedString(@"Short name:", nil) y:y];
  [p->shortName setDelegate:p];
  y -= ULFieldStep;
  p->password = [p field:[NSSecureTextField class] label:NSLocalizedString(@"Password:", nil) y:y];
  y -= ULFieldStep;
  p->verify = [p field:[NSSecureTextField class] label:NSLocalizedString(@"Verify:", nil) y:y];
  y -= ULRowGap + ULSwitchHeight;
  p->adminBox = AUTORELEASE ([[NSButton alloc]
                               initWithFrame:NSMakeRect (ULFieldX - 2, y,
                                                         ULFieldWidth + 2,
                                                         ULSwitchHeight)]);
  [p->adminBox setButtonType:NSSwitchButton];
  [p->adminBox setTitle:NSLocalizedString(@"Administrator", nil)];
  [[p->panel contentView] addSubview:p->adminBox];
  [p buttons:NSLocalizedString(@"Create User", nil) y:y];

  if ([p runOver:window first:p->fullName] != NSOKButton)
    return nil;
  return [NSDictionary dictionaryWithObjectsAndKeys:
                         [p->fullName stringValue], @"fullName",
                         [p->shortName stringValue], @"name",
                         [p->password stringValue], @"password",
                         [NSNumber numberWithBool:
                                     [p->adminBox state] == NSOnState],
                         @"admin", nil];
}

+ (NSDictionary *)runPasswordFor:(ULAccount *)account
                    askOldPassword:(BOOL)askOld
                         forWindow:(NSWindow *)window
{
  ULAccountPanel *p = AUTORELEASE ([[self alloc] init]);
  CGFloat height = ULFieldsTop + (askOld ? 2 : 1) * ULFieldStep
                   + ULButtonsTop;
  CGFloat y = height - ULFieldsTop;
  NSMutableDictionary *answer;

  [p newPanelWithHeight:height
                  title:[NSString stringWithFormat:
                                    NSLocalizedString(@"Change the password of \"%@\"", nil),
                                  [account fullName]]
                   text:NSLocalizedString(@"Leave the new password empty for no password.", nil)];
  if (askOld)
    {
      p->oldPassword = [p field:[NSSecureTextField class]
                          label:NSLocalizedString(@"Old password:", nil) y:y];
      y -= ULFieldStep;
    }
  p->password = [p field:[NSSecureTextField class] label:NSLocalizedString(@"New password:", nil)
                       y:y];
  y -= ULFieldStep;
  p->verify = [p field:[NSSecureTextField class] label:NSLocalizedString(@"Verify:", nil) y:y];
  [p buttons:NSLocalizedString(@"Change Password", nil) y:y];

  if ([p runOver:window first:askOld ? p->oldPassword : p->password]
      != NSOKButton)
    return nil;
  answer = [NSMutableDictionary dictionaryWithObject:[p->password stringValue]
                                              forKey:@"password"];
  if (askOld)
    [answer setObject:[p->oldPassword stringValue] forKey:@"oldPassword"];
  return answer;
}

- (void)dealloc
{
  /* The passwords aren't left in the fields. */
  [oldPassword setStringValue:@""];
  [password setStringValue:@""];
  [verify setStringValue:@""];
  RELEASE (panel);
  RELEASE (taken);
  [super dealloc];
}

/* The short name follows the full name until it's typed in itself. */
- (void)controlTextDidChange:(NSNotification *)note
{
  if ([note object] == shortName)
    shortNameTyped = [[shortName stringValue] length] > 0;
  else if ([note object] == fullName && !shortNameTyped)
    [shortName setStringValue:ULShortNameFor ([fullName stringValue])];
  [error setStringValue:@""];
}

@end

@implementation ULAccountPanel (Private)

- (void)newPanelWithHeight:(CGFloat)height title:(NSString *)title
                      text:(NSString *)text
{
  CGFloat textW = ULPanelWidth - ULTextX - ULPanelMargin;
  NSImageView *icon;
  NSTextField *label;

  panel = [[NSPanel alloc]
      initWithContentRect:NSMakeRect (0, 0, ULPanelWidth, height)
                styleMask:NSTitledWindowMask
                  backing:NSBackingStoreBuffered
                    defer:NO];
  [panel setTitle:NSLocalizedString(@"Users & Login", nil)];
  [panel setLevel:NSModalPanelWindowLevel];
  [panel setReleasedWhenClosed:NO];
  [panel setHidesOnDeactivate:NO];
  icon = AUTORELEASE ([[NSImageView alloc]
                        initWithFrame:NSMakeRect (ULPanelMargin,
                                                  height - ULPanelMargin
                                                  - ULIconSize,
                                                  ULIconSize, ULIconSize)]);
  [icon setImage:[NSApp applicationIconImage]];
  [icon setImageScaling:NSScaleProportionally];
  [icon setEditable:NO];
  [[panel contentView] addSubview:icon];
  [[panel contentView] addSubview:
      ULLabel (NSMakeRect (ULTextX, height - ULPanelMargin - ULTitleHeight,
                           textW, ULTitleHeight), title,
               [NSFont boldSystemFontOfSize:13])];
  label = ULLabel (NSMakeRect (ULTextX, height - ULPanelMargin - ULTitleHeight
                               - ULTitleGap - ULMessageHeight, textW,
                               ULMessageHeight), text,
                   [NSFont systemFontOfSize:[NSFont smallSystemFontSize]]);
  [[label cell] setWraps:YES];
  [[panel contentView] addSubview:label];
}

- (id)field:(Class)class label:(NSString *)text y:(CGFloat)y
{
  NSTextField *label, *field;

  label = ULLabel (NSMakeRect (ULTextX, y + 1, ULLabelWidth, 20), text, nil);
  [label setAlignment:NSRightTextAlignment];
  [[panel contentView] addSubview:label];
  field = AUTORELEASE ([[class alloc]
                         initWithFrame:NSMakeRect (ULFieldX, y, ULFieldWidth,
                                                   ULFieldHeight)]);
  [[panel contentView] addSubview:field];
  return field;
}

/* The error line under the last control (its bottom at y), then Cancel
   and the default button. */
- (void)buttons:(NSString *)ok y:(CGFloat)y
{
  NSButton *b;

  error = ULLabel (NSMakeRect (ULTextX, y - ULLabelGap - ULErrorHeight,
                               ULPanelWidth - ULTextX - ULPanelMargin,
                               ULErrorHeight), @"",
                   [NSFont systemFontOfSize:[NSFont smallSystemFontSize]]);
  [error setTextColor:[NSColor redColor]];
  [[panel contentView] addSubview:error];

  b = AUTORELEASE ([[NSButton alloc]
                     initWithFrame:NSMakeRect (ULPanelWidth - ULPanelMargin
                                               - ULOKWidth, ULPanelBottom,
                                               ULOKWidth, ULButtonHeight)]);
  [b setTitle:ok];
  [b setKeyEquivalent:@"\r"];
  [b setTarget:self];
  [b setAction:@selector (ok:)];
  [[panel contentView] addSubview:b];
  b = AUTORELEASE ([[NSButton alloc]
                     initWithFrame:NSMakeRect (ULPanelWidth - ULPanelMargin
                                               - ULOKWidth - ULButtonGap
                                               - ULButtonWidth, ULPanelBottom,
                                               ULButtonWidth,
                                               ULButtonHeight)]);
  [b setTitle:NSLocalizedString(@"Cancel", nil)];
  [b setKeyEquivalent:@"\e"];
  [b setTarget:self];
  [b setAction:@selector (cancel:)];
  [[panel contentView] addSubview:b];
}

- (NSInteger)runOver:(NSWindow *)window first:(NSView *)first
{
  NSRect over, frame;
  NSInteger answer;

  over = window != nil ? [window frame] : [[NSScreen mainScreen] visibleFrame];
  frame = [panel frame];
  frame.origin.x = floor (NSMidX (over) - NSWidth (frame) / 2);
  frame.origin.y = floor (NSMaxY (over) - NSHeight (frame) - 40);
  [panel setFrame:frame display:NO];
  [panel setInitialFirstResponder:first];
  [NSApp activateIgnoringOtherApps:YES];
  answer = [NSApp runModalForWindow:panel];
  [panel orderOut:self];
  return answer;
}

- (BOOL)passwordsMatch
{
  if ([[password stringValue] isEqual:[verify stringValue]])
    return YES;
  [error setStringValue:NSLocalizedString(@"The two passwords aren't the same.", nil)];
  [verify setStringValue:@""];
  [panel makeFirstResponder:verify];
  return NO;
}

- (void)ok:(id)sender
{
  if (shortName != nil)
    {
      NSString *name = [shortName stringValue];
      NSString *problem = ULShortNameProblem (name);

      if ([[[fullName stringValue]
             stringByTrimmingCharactersInSet:
               [NSCharacterSet whitespaceCharacterSet]] length] == 0)
        problem = NSLocalizedString(@"Type the full name of the person the account is for.", nil);
      else if ([[fullName stringValue] rangeOfString:@":"].location
               != NSNotFound)
        problem = NSLocalizedString(@"A full name can't have a \":\".", nil);
      else if (problem == nil && [taken containsObject:name])
        problem = NSLocalizedString(@"There's already an account with that short name.", nil);
      if (problem != nil)
        {
          [error setStringValue:problem];
          return;
        }
    }
  if (![self passwordsMatch])
    return;
  [NSApp stopModalWithCode:NSOKButton];
}

- (void)cancel:(id)sender
{
  [NSApp stopModalWithCode:NSCancelButton];
}

@end
