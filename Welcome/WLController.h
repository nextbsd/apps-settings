/* Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
   SPDX-License-Identifier: BSD-2-Clause

   Welcome (nextbsd/nextbsd#851): a few pages at the first login, each
   skippable. Which pages show depends on where it runs:

     live media    Welcome, Your desktop, Network, Install
     first login   Welcome, Your desktop, Language, Time zone, Network,
                   Where things are
     opened again  Your desktop, Where things are (-WLReopened YES)

   Live media is a unionfs root, the same test as the Server's login
   banner (nextbsd-fetch). The Network page is left out when a cable has
   an address or a known wireless network is joined, the Time zone page
   when one is set. On an installed system it runs once per account
   (org.nextbsd.Welcome WelcomeDone). */

#import <AppKit/AppKit.h>

@class WLStepRail, NBAuthorization;

@interface WLController : NSObject
{
  NSWindow *window;
  WLStepRail *rail;
  NSView *page;
  NSButton *back, *next, *skip;
  NSArray *pages;
  NSUInteger step;
  BOOL live, reopened;

  /* Your desktop */
  NSInteger style;		/* 0 NeXT, 1 Mac, 2 Windows */
  BOOL light, macKeys;
  NSMutableArray *cards, *looks;

  /* Language */
  NSPopUpButton *languagePopUp, *layoutPopUp;
  BOOL addedInputMethod;	/* by this run of Welcome */

  /* Time zone */
  NSArray *zones, *shownZones;
  NSTableView *zoneTable;
  NSSearchField *zoneSearch;
  NSTextField *zoneChosen;
  NSString *zoneName;

  /* Network */
  NSArray *networks;
  NSTableView *netTable;
  NSSecureTextField *passphrase;
  NSTextField *netStatus;
  NSString *wlanInterface;
  NSTimer *netTimer;
  NSUInteger shown;		/* bumped by every page shown */
  NSInteger wlanRunning;	/* wlan(8) tasks not finished */
  NSString *joining;		/* the network wlan is joining */
  BOOL joiningTyped;		/* ...with a passphrase typed */
}
@end
