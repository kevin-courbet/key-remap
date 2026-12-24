#import <AppKit/AppKit.h>
#import "mac.h"

// Map canonical USB HID Keyboard/Keypad Page (0x07) usage to macOS virtual key code.
static int macKeyCode(uint16_t usage) {
    switch (usage) {
        case 4: return 0;   case 5: return 11;  case 6: return 8;   case 7: return 2;
        case 8: return 14;  case 9: return 3;   case 10: return 5;  case 11: return 4;
        case 12: return 34; case 13: return 38; case 14: return 40; case 15: return 37;
        case 16: return 46; case 17: return 45; case 18: return 31; case 19: return 35;
        case 20: return 12; case 21: return 15; case 22: return 1;  case 23: return 17;
        case 24: return 32; case 25: return 9;  case 26: return 13; case 27: return 7;
        case 28: return 16; case 29: return 6;
        case 30: return 18; case 31: return 19; case 32: return 20; case 33: return 21;
        case 34: return 23; case 35: return 22; case 36: return 26; case 37: return 28;
        case 38: return 25; case 39: return 29;
        case 40: return 36; case 41: return 53; case 42: return 51; case 43: return 48;
        case 44: return 49; case 45: return 27; case 46: return 24; case 47: return 33;
        case 48: return 30; case 49: return 42; case 51: return 41; case 52: return 39;
        case 53: return 50; case 54: return 43; case 55: return 47; case 56: return 44;
        case 57: return 57;
        case 58: return 122; case 59: return 120; case 60: return 99;  case 61: return 118;
        case 62: return 96;  case 63: return 97;  case 64: return 98;  case 65: return 100;
        case 66: return 101; case 67: return 109; case 68: return 103; case 69: return 111;
        case 74: return 115; case 75: return 116; case 76: return 117; case 77: return 119;
        case 78: return 121; case 79: return 124; case 80: return 123; case 81: return 125;
        case 82: return 126;
        case 104: return 105; case 105: return 107; case 106: return 113; case 107: return 106;
        case 108: return 64;  case 109: return 79;  case 110: return 80;  case 111: return 90;
        case 224: return 59; case 225: return 56; case 226: return 58; case 227: return 55;
        case 228: return 62; case 229: return 60; case 230: return 61; case 231: return 54;
        default: return -1;
    }
}

// Device-specific flags distinguish each side even when both modifiers are held.
static uint64_t macModifierFlag(uint16_t usage) {
    switch (usage) {
        case KR_USAGE_LEFT_CONTROL: return 1;
        case KR_USAGE_LEFT_SHIFT: return 2;
        case KR_USAGE_RIGHT_SHIFT: return 4;
        case KR_USAGE_LEFT_SUPER: return 8;
        case KR_USAGE_RIGHT_SUPER: return 16;
        case KR_USAGE_LEFT_ALT: return 32;
        case KR_USAGE_RIGHT_ALT: return 64;
        case KR_USAGE_RIGHT_CONTROL: return 8192;
        default: return 0;
    }
}

@implementation KRProfile {
    NSMutableArray<NSDictionary *> *_pairs;
    // macOS virtual keyboard codes occupy the range 0...127.
    KRMacTap _taps[128];
    NSString *_error;
}

- (instancetype)init {
    if ((self = [super init])) _pairs = [NSMutableArray array];
    return self;
}

- (NSArray *)mappings { return _pairs; }

- (const KRMacTap *)tapForKey:(int64_t)code {
    return code >= 0 && code < 128 && _taps[code].flag ? &_taps[code] : NULL;
}

void kr_map(void *raw, uint16_t from_usage, uint16_t to_usage) {
    KRProfile *profile = (__bridge KRProfile *)raw;
    [profile->_pairs addObject:@{
        @"HIDKeyboardModifierMappingSrc": @(0x700000000ULL | (uint64_t)from_usage),
        @"HIDKeyboardModifierMappingDst": @(0x700000000ULL | (uint64_t)to_usage)
    }];
}

void kr_tap(void *raw, uint16_t modifier_usage, uint16_t target_usage, uint64_t timeout_ns) {
    KRProfile *profile = (__bridge KRProfile *)raw;
    int modCode = macKeyCode(modifier_usage);
    int dstCode = macKeyCode(target_usage);
    uint64_t flag = macModifierFlag(modifier_usage);
    NSCAssert(modCode >= 0 && modCode < 128 && dstCode >= 0 && dstCode < 128 && flag != 0,
              @"Invalid macOS tap mapping");
    profile->_taps[modCode] = (KRMacTap){
        .flag = flag,
        .timeout_ns = timeout_ns,
        .modifier = modCode,
        .target = (uint16_t)dstCode,
    };
    profile->_hasTaps = YES;
}

void kr_reject(void *raw, const char *bytes, size_t count) {
    KRProfile *profile = (__bridge KRProfile *)raw;
    profile->_error = [[NSString alloc] initWithBytes:bytes length:count encoding:NSUTF8StringEncoding];
}

static KRProfile *readProfile(NSURL *url, NSString **problem) {
    NSError *error = nil;
    NSNumber *regular = nil;
    if (![url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:&error] || !regular.boolValue) {
        *problem = error.localizedDescription ?: @"Select a regular JSON file.";
        return nil;
    }
    NSFileHandle *file = [NSFileHandle fileHandleForReadingFromURL:url error:&error];
    NSData *data = [file readDataUpToLength:65537 error:&error];
    if (!data) {
        *problem = error.localizedDescription;
        return nil;
    }
    if (data.length > 65536) {
        *problem = @"The mappings file exceeds 64 KiB.";
        return nil;
    }
    KRProfile *profile = [KRProfile new];
    kr_parse((__bridge void *)profile, data.bytes, data.length);
    *problem = profile->_error;
    return *problem ? nil : profile;
}
@end

static NSURL *configURL(void) {
    NSURL *base = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory
                                                       inDomains:NSUserDomainMask].firstObject;
    return [base URLByAppendingPathComponent:@"KeyRemap/config.json"];
}

static BOOL ensureConfig(NSURL *url) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm fileExistsAtPath:url.path]) return YES;
    NSError *error = nil;
    NSData *empty = [@"{\n  \"mappings\": [],\n  \"taps\": []\n}\n" dataUsingEncoding:NSUTF8StringEncoding];
    if (![fm createDirectoryAtURL:url.URLByDeletingLastPathComponent withIntermediateDirectories:YES
                       attributes:@{NSFilePosixPermissions: @0700} error:&error] ||
        ![empty writeToURL:url options:NSDataWritingWithoutOverwriting error:&error]) {
        kr_error(error.localizedDescription);
        return NO;
    }
    return YES;
}

KRProfile *kr_load(BOOL create) {
    NSURL *url = configURL();
    if (create && !ensureConfig(url)) return nil;
    NSString *issue = nil;
    KRProfile *profile = readProfile(url, &issue);
    if (!profile) kr_error([NSString stringWithFormat:@"Could not load config.json.\n\n%@", issue]);
    return profile;
}

void kr_edit(void) {
    NSURL *url = configURL();
    if (ensureConfig(url) && ![NSWorkspace.sharedWorkspace openURL:url])
        kr_error([NSString stringWithFormat:@"Open %@ in a text editor.", url.path]);
}

uint8_t kr_check(const char *path, size_t count) {
    @autoreleasepool {
        NSString *name = [[NSString alloc] initWithBytes:path length:count encoding:NSUTF8StringEncoding];
        if (!name.length) return 64;
        NSString *issue = nil;
        if (!readProfile([NSURL fileURLWithPath:name], &issue)) {
            fprintf(stderr, "KeyRemap: %s\n", issue.UTF8String);
            return 1;
        }
        puts("The mappings are valid.");
        return 0;
    }
}
