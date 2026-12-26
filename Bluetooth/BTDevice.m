/*
 * Copyright (C) 2026 Joseph Maloney <pkgdemonteam@gmail.com>
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "BTDevice.h"
#import <GNUstepBase/GNUstep.h>

/* The Class of Device's major class, and the minor where it matters
   (bluetooth(8)'s class_str). */
static NSString *
BTClassKind (int cod)
{
  int major = (cod >> 8) & 0x1f, minor = (cod >> 2) & 0x3f;

  switch (major)
    {
    case 0x01: return NSLocalizedString(@"Computer", nil);
    case 0x02: return NSLocalizedString(@"Phone", nil);
    case 0x03: return NSLocalizedString(@"Network", nil);
    case 0x04:
      switch (minor)
        {
        case 0x01: return NSLocalizedString(@"Headset", nil);
        case 0x02: return NSLocalizedString(@"Hands-free", nil);
        case 0x05: return NSLocalizedString(@"Speaker", nil);
        case 0x06: return NSLocalizedString(@"Headphones", nil);
        case 0x0a: return NSLocalizedString(@"Hi-Fi Audio", nil);
        default: return NSLocalizedString(@"Audio", nil);
        }
    case 0x05:
      switch (minor & 0x30)
        {
        case 0x10: return NSLocalizedString(@"Keyboard", nil);
        case 0x20: return NSLocalizedString(@"Mouse", nil);
        case 0x30: return NSLocalizedString(@"Keyboard and Mouse", nil);
        default: return NSLocalizedString(@"Input Device", nil);
        }
    case 0x06: return NSLocalizedString(@"Printer or Camera", nil);
    case 0x07: return NSLocalizedString(@"Wearable", nil);
    case 0x08: return NSLocalizedString(@"Toy", nil);
    case 0x09: return NSLocalizedString(@"Health", nil);
    default: return nil;
    }
}

/* An LE device's GAP appearance: category in the top ten bits
   (bluetooth(8)'s appearance_str). */
static NSString *
BTAppearanceKind (int appearance)
{
  int cat = (appearance >> 6) & 0x3ff, sub = appearance & 0x3f;

  switch (cat)
    {
    case 0x001: return NSLocalizedString(@"Phone", nil);
    case 0x002: return NSLocalizedString(@"Computer", nil);
    case 0x003: return NSLocalizedString(@"Watch", nil);
    case 0x00f:
      switch (sub)
        {
        case 0x01: return NSLocalizedString(@"Keyboard", nil);
        case 0x02: return NSLocalizedString(@"Mouse", nil);
        case 0x03: return NSLocalizedString(@"Joystick", nil);
        case 0x04: return NSLocalizedString(@"Gamepad", nil);
        case 0x05: return NSLocalizedString(@"Tablet", nil);
        default: return NSLocalizedString(@"Input Device", nil);
        }
    case 0x021: return NSLocalizedString(@"Speaker", nil);
    case 0x025: return NSLocalizedString(@"Headphones", nil);
    default: return nil;
    }
}

@implementation BTDevice

+ (BTDevice *)deviceWithInfo:(const BTClientDevice *)info
{
  BTDevice *d = AUTORELEASE ([[self alloc] init]);
  NSString *profiles;

  d->_address = RETAIN ([NSString stringWithUTF8String:info->address]);
  d->_name = [[NSString alloc] initWithUTF8String:info->name];
  if (d->_name == nil)		/* not UTF-8 */
    d->_name = [[NSString alloc] initWithCString:info->name
                                        encoding:NSISOLatin1StringEncoding];
  profiles = [NSString stringWithUTF8String:info->profiles];
  d->_profiles = RETAIN ([profiles length] > 0
                         ? [profiles componentsSeparatedByString:@","]
                         : [NSArray array]);
  d->_classOfDevice = info->classOfDevice & 0xffffff;
  d->_appearance = info->appearance;
  d->_state = info->state;
  d->_rssi = info->rssi;
  d->_paired = info->paired != 0;
  d->_autoconnect = info->autoconnect != 0;
  d->_audio = info->audio != 0;
  d->_battery = info->battery;
  return d;
}

- (void)dealloc
{
  RELEASE (_address);
  RELEASE (_name);
  RELEASE (_profiles);
  [super dealloc];
}

- (NSString *)address
{
  return _address;
}

- (BOOL)hasName
{
  return [_name length] > 0;
}

- (NSString *)displayName
{
  return [self hasName] ? _name : _address;
}

- (NSString *)kind
{
  NSString *kind = nil;

  if (_classOfDevice == 0 && _appearance != 0)
    kind = BTAppearanceKind (_appearance);
  else if (_classOfDevice != 0)
    kind = BTClassKind (_classOfDevice);
  /* A paired LE device keeps no class: say what it does. */
  if (kind == nil)
    {
      if ([_profiles containsObject:@"HFP"])
        kind = NSLocalizedString(@"Headset", nil);
      else if ([_profiles containsObject:@"A2DPSink"])
        kind = NSLocalizedString(@"Headphones", nil);
      else if ([_profiles containsObject:@"HID"]
               || [_profiles containsObject:@"HOGP"])
        kind = NSLocalizedString(@"Input Device", nil);
      else if ([_profiles containsObject:@"A2DPSource"])
        kind = NSLocalizedString(@"Audio Source", nil);
      else
        kind = NSLocalizedString(@"Device", nil);
    }
  return kind;
}

- (NSArray *)profiles
{
  return _profiles;
}

- (BOOL)isPaired
{
  return _paired;
}

- (int)linkState
{
  return _state;
}

- (BOOL)isConnected
{
  return _state == BTDeviceConnected;
}

- (BOOL)autoconnect
{
  return _autoconnect;
}

- (int)rssi
{
  return _rssi;
}

- (BOOL)isHeadset
{
  int major = (_classOfDevice >> 8) & 0x1f;

  if ([_profiles containsObject:@"A2DPSink"]
      || [_profiles containsObject:@"HFP"])
    return YES;
  /* Its services not read yet: go by its class. */
  return [_profiles count] == 0 && major == 0x04;
}

- (BOOL)audioEnabled
{
  return _audio;
}

- (void)setPlaying:(BOOL)playing route:(int)route
{
  _playing = playing;
  _route = route;
}

- (void)setHandsFree:(BOOL)handsFree microphone:(BOOL)mic battery:(int)battery
{
  _handsFree = handsFree;
  _microphone = mic;
  /* A bluetoothd without bt_device_battery still says it here. */
  if (_battery < 0)
    _battery = battery;
}

- (BOOL)isPlaying
{
  return _playing;
}

- (int)route
{
  return _route;
}

- (BOOL)hasHandsFree
{
  return _handsFree;
}

- (int)battery
{
  return _battery;
}

- (NSString *)batteryText
{
  if (_state != BTDeviceConnected || _battery < 0)
    return @"";
  return [NSString stringWithFormat:[self batteryLow] ? NSLocalizedString(@"%d%% (low)", nil) : @"%d%%",
                   _battery];
}

- (BOOL)batteryLow
{
  return _state == BTDeviceConnected && _battery >= 0
    && _battery <= BTBatteryLow;
}

- (NSString *)statusText
{
  switch (_state)
    {
    case BTDeviceConnected:
      if (_microphone)
        return NSLocalizedString(@"Connected, microphone on", nil);
      if (_playing)
        return NSLocalizedString(@"Connected, audio", nil);
      return NSLocalizedString(@"Connected", nil);
    case BTDeviceConnecting:
      return NSLocalizedString(@"Connecting...", nil);
    case BTDevicePairing:
      return NSLocalizedString(@"Pairing...", nil);
    default:
      return _paired ? NSLocalizedString(@"Not Connected", nil) : @"";
    }
}

- (NSString *)signalText
{
  if (_rssi == 127)
    return @"";
  if (_rssi >= -55)
    return NSLocalizedString(@"Strong", nil);
  if (_rssi >= -70)
    return NSLocalizedString(@"Good", nil);
  if (_rssi >= -80)
    return NSLocalizedString(@"Fair", nil);
  return NSLocalizedString(@"Weak", nil);
}

- (NSString *)detailText
{
  NSMutableString *s = [NSMutableString stringWithString:_address];

  if ([_profiles count] > 0)
    [s appendFormat:NSLocalizedString(@"   Services: %@", nil),
       [_profiles componentsJoinedByString:@", "]];
  if (_battery >= 0)
    [s appendFormat:NSLocalizedString(@"   Battery: %d%%", nil), _battery];
  return s;
}

- (NSString *)stateDescription
{
  return [NSString stringWithFormat:@"%@|%@|%@|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%@",
                   _address, _name, _profiles, _classOfDevice, _appearance,
                   _state, _paired, _autoconnect, _audio, _playing, _route,
                   _handsFree, _microphone, _battery, [self signalText]];
}

@end
