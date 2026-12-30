/*
 * Copyright (C) 2026 wainohito
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "NBJapaneseInput.h"

NSString *const NBUserBundlesKey = @"GSAppKitUserBundles";

static NSString *const NBInputMethod
    = @"/System/Library/Bundles/NBInputMethod.bundle";

BOOL
NBSetJapaneseInput (NSMutableDictionary *global, BOOL on)
{
  id list = [global objectForKey:NBUserBundlesKey];
  id system = [[[NSUserDefaults standardUserDefaults]
                 volatileDomainForName:@"GSConfigDomain"]
                 objectForKey:NBUserBundlesKey];
  NSMutableArray *bundles = [NSMutableArray array];
  BOOL listed = NO;
  NSEnumerator *e;
  id path;

  if (![system isKindOfClass:[NSArray class]])
    system = [NSArray array];
  if (![list isKindOfClass:[NSArray class]])
    list = system;
  e = [list objectEnumerator];
  while ((path = [e nextObject]) != nil)
    {
      if ([path isKindOfClass:[NSString class]]
          && [[path lastPathComponent] isEqual:[NBInputMethod lastPathComponent]])
        listed = YES;
      else
        [bundles addObject:path];
    }
  if (on == listed
      || (on && ![[NSFileManager defaultManager] fileExistsAtPath:NBInputMethod]))
    return NO;
  if (on)
    [bundles addObject:NBInputMethod];
  if ([bundles isEqual:system])
    [global removeObjectForKey:NBUserBundlesKey];
  else
    [global setObject:bundles forKey:NBUserBundlesKey];
  return YES;
}

void
NBAnnounceJapaneseInput (BOOL on)
{
  NS_DURING
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName:@"org.nextbsd.NBInputMethod.settingsChanged"
                      object:nil
                    userInfo:[NSDictionary dictionaryWithObjectsAndKeys:
                                @"TurnedOn", @"Key",
                                [NSNumber numberWithBool:on], @"Value", nil]
          deliverImmediately:YES];
  NS_HANDLER
    NSLog (@"can't announce Japanese input: %@", [localException reason]);
  NS_ENDHANDLER
}

BOOL
NBLanguagesHaveJapanese (NSArray *languages)
{
  NSEnumerator *e = [languages objectEnumerator];
  id name;

  while ((name = [e nextObject]) != nil)
    {
      if (![name isKindOfClass:[NSString class]])
        continue;
      /* "ja", "ja-JP", or GNUstep's own name, "Japanese". */
      if ([name isEqual:@"ja"] || [name hasPrefix:@"ja-"]
          || [name hasPrefix:@"ja_"] || [name isEqual:@"Japanese"])
        return YES;
    }
  return NO;
}
