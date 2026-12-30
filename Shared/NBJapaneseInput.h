/*
 * Copyright (C) 2026 wainohito
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * NBJapaneseInput: turns the Japanese input method on or off for this
 * user, for the apps where a language is chosen (Welcome, Language &
 * Region).
 *
 * The input method is a bundle, NBInputMethod.bundle, which libs-gui
 * loads into each app the user opens when it's in their NSGlobalDomain's
 * GSAppKitUserBundles. That list replaces the system's (GlobalDefaults)
 * and may hold other bundles, so it starts from the system's and the
 * others stay. Its own settings app has a switch that does the same.
 */

#import <Foundation/Foundation.h>

/* The NSGlobalDomain key. */
extern NSString *const NBUserBundlesKey;

/* Lists the input method in this NSGlobalDomain, or takes it out; the
   caller saves the domain. NO when that changes nothing: it's so already,
   or the system doesn't have the input method. */
BOOL NBSetJapaneseInput (NSMutableDictionary *global, BOOL on);

/* Tells the Dock's Japanese Input extra and the open apps, once saved. An
   open app can stop using it at once, and starts when it's next opened. */
void NBAnnounceJapaneseInput (BOOL on);

/* Whether a list of languages (NSLanguages) has Japanese. */
BOOL NBLanguagesHaveJapanese (NSArray *languages);
