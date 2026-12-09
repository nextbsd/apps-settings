/* Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
   SPDX-License-Identifier: BSD-2-Clause

   Welcome's own controls: the step list down the left, the desktop
   style cards, the Dark and Light circles and the round Help button. */

#import <AppKit/AppKit.h>

@interface WLFlippedView : NSView
@end

/* The pages, top to bottom: done ones ticked, the current one lit. */
@interface WLStepRail : NSView
{
  NSArray *titles;
  NSUInteger current;
}
- (void)setTitles:(NSArray *)list current:(NSUInteger)index;
@end

/* A picture of a desktop style, its name and a line about it; clicking
   it sends the action. The pictures are Workspace Preferences' own
   (Desktop tab), drawn the same way. */
@interface WLStyleCard : NSControl
{
  NSInteger preset;		/* 0 NeXT, 1 Mac, 2 Windows */
  NSString *title;
  NSString *detail;
  BOOL chosen;
}
- (id)initWithFrame:(NSRect)frame preset:(NSInteger)n title:(NSString *)t
             detail:(NSString *)d;
- (NSInteger)preset;
- (void)setChosen:(BOOL)flag;
@end

/* A round swatch with its name: Dark or Light. */
@interface WLLookButton : NSControl
{
  BOOL light;
  BOOL chosen;
}
- (id)initWithFrame:(NSRect)frame light:(BOOL)isLight;
- (BOOL)isLight;
- (void)setChosen:(BOOL)flag;
@end

/* The round "?" at the bottom left. */
@interface WLHelpButton : NSControl
@end

NSImage *WLPresetImage (NSInteger preset);
