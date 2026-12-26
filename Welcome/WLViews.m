/* Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
   SPDX-License-Identifier: BSD-2-Clause */

#import "WLViews.h"

static NSColor *
WLAccent (void)
{
  return [NSColor colorWithCalibratedRed:0.0 green:0.83 blue:1.0 alpha:1.0];
}

static NSDictionary *
WLText (CGFloat size, BOOL bold, NSColor *color)
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
      bold ? [NSFont boldSystemFontOfSize:size] : [NSFont systemFontOfSize:size],
      NSFontAttributeName, color, NSForegroundColorAttributeName, nil];
}

/* The same pictures as Workspace Preferences' style presets
   (FVDesktopSettings.m, FVPresetImage), 120x72: NeXT (a floating menu
   at the top left, the Dock down the right as tiles), Mac (a menu bar,
   a see-through Dock along the bottom), Windows (menus inside the
   windows, the taskbar along the bottom with its icons in the middle).
   Keep the two alike. */
NSImage *
WLPresetImage (NSInteger preset)
{
  NSSize size = NSMakeSize (120, 72);
  NSImage *image = AUTORELEASE ([[NSImage alloc] initWithSize:size]);
  NSColor *desk = [NSColor colorWithCalibratedRed:0.10 green:0.22 blue:0.30 alpha:1];
  NSColor *bar = [NSColor colorWithCalibratedWhite:0.10 alpha:1];
  NSColor *window = [NSColor colorWithCalibratedWhite:0.82 alpha:1];
  NSColor *title = [NSColor colorWithCalibratedWhite:0.35 alpha:1];
  NSColor *icon = [NSColor colorWithCalibratedRed:0.30 green:0.70 blue:0.95 alpha:1];
  NSUInteger i;

  [image lockFocus];
  [desk set];
  NSRectFill (NSMakeRect (0, 0, size.width, size.height));
  if (preset == 0)
    {
      [window set];
      NSRectFill (NSMakeRect (30, 14, 56, 40));
      [title set];
      NSRectFill (NSMakeRect (30, 50, 56, 4));
      [bar set];
      NSRectFill (NSMakeRect (4, 46, 18, 22));
      for (i = 0; i < 4; i++)
        {
          [[NSColor colorWithCalibratedWhite:0.30 alpha:1] set];
          NSRectFill (NSMakeRect (102, 56 - i * 16, 14, 14));
          [icon set];
          NSRectFill (NSMakeRect (105, 59 - i * 16, 8, 8));
        }
    }
  else if (preset == 1)
    {
      [[bar colorWithAlphaComponent:0.8] set];
      NSRectFill (NSMakeRect (0, 66, size.width, 6));
      [window set];
      NSRectFill (NSMakeRect (24, 20, 64, 38));
      [title set];
      NSRectFill (NSMakeRect (24, 54, 64, 4));
      [[NSColor colorWithCalibratedWhite:0.12 alpha:0.55] set];
      [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect (34, 2, 52, 13)
                                       xRadius:4 yRadius:4] fill];
      [icon set];
      for (i = 0; i < 4; i++)
        NSRectFill (NSMakeRect (38 + i * 12, 5, 8, 8));
    }
  else
    {
      [window set];
      NSRectFill (NSMakeRect (14, 26, 60, 40));
      NSRectFill (NSMakeRect (46, 20, 62, 36));
      [title set];
      NSRectFill (NSMakeRect (14, 62, 60, 4));
      NSRectFill (NSMakeRect (46, 52, 62, 4));
      [[NSColor colorWithCalibratedWhite:0.62 alpha:1] set];
      NSRectFill (NSMakeRect (46, 48, 62, 3));
      [bar set];
      NSRectFill (NSMakeRect (0, 0, size.width, 13));
      [icon set];
      for (i = 0; i < 4; i++)
        NSRectFill (NSMakeRect (38 + i * 12, 3, 8, 8));
      [[NSColor colorWithCalibratedWhite:0.75 alpha:1] set];
      NSRectFill (NSMakeRect (104, 5, 12, 3));
    }
  [image unlockFocus];
  return image;
}

@implementation WLFlippedView
- (BOOL)isFlipped
{
  return YES;
}
@end

@implementation WLStepRail

- (BOOL)isFlipped
{
  return YES;
}

- (void)dealloc
{
  RELEASE (titles);
  DEALLOC;
}

- (void)setTitles:(NSArray *)list current:(NSUInteger)index
{
  ASSIGN (titles, list);
  current = index;
  [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirty
{
  NSRect b = [self bounds];
  NSUInteger i;

  [[[NSColor windowBackgroundColor] shadowWithLevel:0.25] set];
  NSRectFill (b);
  [[NSColor gridColor] set];
  NSRectFill (NSMakeRect (NSMaxX (b) - 1, 0, 1, NSHeight (b)));
  for (i = 0; i < [titles count]; i++)
    {
      CGFloat y = 15 + i * 26;
      NSRect dot = NSMakeRect (14, y + 4, 16, 16);
      BOOL done = i < current, on = i == current;
      NSColor *text = on ? [NSColor controlTextColor] : [NSColor disabledControlTextColor];
      NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:NSInsetRect (dot, 0.5, 0.5)];
      NSString *mark = done ? @"✓" : [NSString stringWithFormat:@"%lu", (unsigned long)i + 1];
      NSDictionary *markAttrs;
      NSSize ms;

      if (on)
        {
          [WLAccent () set];
          [circle fill];
          markAttrs = WLText (10, YES, [NSColor blackColor]);
        }
      else
        {
          [(done ? [NSColor disabledControlTextColor] : [NSColor gridColor]) set];
          if (done)
            [circle fill];
          else
            [circle stroke];
          markAttrs = WLText (10, YES, done ? [NSColor controlBackgroundColor]
                                            : [NSColor disabledControlTextColor]);
        }
      ms = [mark sizeWithAttributes:markAttrs];
      [mark drawAtPoint:NSMakePoint (NSMidX (dot) - ms.width / 2, NSMidY (dot) - ms.height / 2)
         withAttributes:markAttrs];
      [[titles objectAtIndex:i] drawAtPoint:NSMakePoint (38, y + 3)
                             withAttributes:WLText (13, on, text)];
    }
}

@end

@implementation WLStyleCard

/* An action cell, so the control has a target and an action. */
+ (Class)cellClass
{
  return [NSActionCell class];
}

- (id)initWithFrame:(NSRect)frame preset:(NSInteger)n title:(NSString *)t
             detail:(NSString *)d
{
  if ((self = [super initWithFrame:frame]) != nil)
    {
      preset = n;
      ASSIGN (title, t);
      ASSIGN (detail, d);
    }
  return self;
}

- (void)dealloc
{
  RELEASE (title);
  RELEASE (detail);
  DEALLOC;
}

- (BOOL)isFlipped
{
  return YES;
}

- (NSInteger)preset
{
  return preset;
}

- (void)setChosen:(BOOL)flag
{
  chosen = flag;
  [self setNeedsDisplay:YES];
}

- (void)mouseDown:(NSEvent *)event
{
  [self sendAction:[self action] to:[self target]];
}

- (void)drawRect:(NSRect)dirty
{
  NSRect b = NSInsetRect ([self bounds], 1, 1);
  NSBezierPath *box = [NSBezierPath bezierPathWithRoundedRect:b xRadius:8 yRadius:8];
  NSImage *picture = WLPresetImage (preset);
  NSRect pic = NSMakeRect (NSMinX (b) + 8, NSMinY (b) + 8, NSWidth (b) - 16,
                           (NSWidth (b) - 16) * 72.0 / 120.0);
  NSMutableParagraphStyle *wrap = AUTORELEASE ([[NSMutableParagraphStyle alloc] init]);
  NSMutableDictionary *small;

  [[NSColor controlBackgroundColor] set];
  [box fill];
  [box setLineWidth:chosen ? 2 : 1];
  [(chosen ? WLAccent () : [NSColor gridColor]) set];
  [box stroke];
  [picture drawInRect:pic fromRect:NSZeroRect operation:NSCompositeSourceOver
             fraction:1.0 respectFlipped:YES hints:nil];
  [title drawAtPoint:NSMakePoint (NSMinX (pic), NSMaxY (pic) + 6)
      withAttributes:WLText (13, YES, [NSColor controlTextColor])];
  [wrap setLineBreakMode:NSLineBreakByWordWrapping];
  small = [NSMutableDictionary dictionaryWithDictionary:
             WLText (11, NO, [NSColor disabledControlTextColor])];
  [small setObject:wrap forKey:NSParagraphStyleAttributeName];
  [detail drawInRect:NSMakeRect (NSMinX (pic), NSMaxY (pic) + 25, NSWidth (pic),
                                 NSMaxY (b) - NSMaxY (pic) - 28)
      withAttributes:small];
}

@end

@implementation WLLookButton

/* An action cell, so the control has a target and an action. */
+ (Class)cellClass
{
  return [NSActionCell class];
}

- (id)initWithFrame:(NSRect)frame light:(BOOL)isLight
{
  if ((self = [super initWithFrame:frame]) != nil)
    light = isLight;
  return self;
}

- (BOOL)isFlipped
{
  return YES;
}

- (BOOL)isLight
{
  return light;
}

- (void)setChosen:(BOOL)flag
{
  chosen = flag;
  [self setNeedsDisplay:YES];
}

- (void)mouseDown:(NSEvent *)event
{
  [self sendAction:[self action] to:[self target]];
}

- (void)drawRect:(NSRect)dirty
{
  NSRect swatch = NSMakeRect (2, 1, 20, 20);
  NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:swatch];

  [(light ? [NSColor colorWithCalibratedWhite:0.95 alpha:1]
          : [NSColor colorWithCalibratedWhite:0.10 alpha:1]) set];
  [circle fill];
  [circle setLineWidth:chosen ? 3 : 1];
  [(chosen ? WLAccent () : [NSColor gridColor]) set];
  [circle stroke];
  [(light ? NSLocalizedString(@"Light", nil) : NSLocalizedString(@"Dark", nil)) drawAtPoint:NSMakePoint (29, 3)
                            withAttributes:WLText (13, NO, [NSColor controlTextColor])];
}

@end

@implementation WLHelpButton

/* An action cell, so the control has a target and an action. */
+ (Class)cellClass
{
  return [NSActionCell class];
}

- (BOOL)isFlipped
{
  return YES;
}

- (void)mouseDown:(NSEvent *)event
{
  [self sendAction:[self action] to:[self target]];
}

- (void)drawRect:(NSRect)dirty
{
  NSRect b = NSInsetRect ([self bounds], 1, 1);
  NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:b];
  NSDictionary *attrs = WLText (12, YES, [NSColor controlTextColor]);
  NSSize s = [@"?" sizeWithAttributes:attrs];

  [[NSColor controlBackgroundColor] set];
  [circle fill];
  [[NSColor gridColor] set];
  [circle stroke];
  [@"?" drawAtPoint:NSMakePoint (NSMidX (b) - s.width / 2, NSMidY (b) - s.height / 2)
     withAttributes:attrs];
}

@end
