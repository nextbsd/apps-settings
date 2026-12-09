/* Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
   SPDX-License-Identifier: BSD-2-Clause */

#import <AppKit/AppKit.h>
#import "WLController.h"

int
main (int argc, const char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  WLController *controller;

  [NSApplication sharedApplication];
  controller = [WLController new];
  [NSApp setDelegate:controller];
  [NSApp run];
  [controller release];
  [pool release];
  return 0;
}
