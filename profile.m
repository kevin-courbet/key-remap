#import <AppKit/AppKit.h>
#import "mac.h"

extern void kr_parse(KRProfile *profile, const uint8_t *bytes, size_t count);

@implementation KRProfile {
    NSMutableArray<NSDictionary *> *_pairs;
    // macOS virtual keyboard codes occupy the range 0...127.
    KRTap _taps[128];
    NSString *_error;
}

- (instancetype)init {
    if ((self = [super init])) _pairs = [NSMutableArray array];
    return self;
}

- (NSArray *)mappings { return _pairs; }

- (const KRTap *)tapForKey:(int64_t)code {
    return code >= 0 && code < 128 && _taps[code].flag ? &_taps[code] : NULL;
}

void kr_map(KRProfile *profile, uint64_t from, uint64_t to) {
    [profile->_pairs addObject:@{
        @"HIDKeyboardModifierMappingSrc": @(from),
        @"HIDKeyboardModifierMappingDst": @(to)
    }];
}

void kr_tap(KRProfile *profile, const KRTap *rule) {
    NSCAssert(rule->modifier >= 0 && rule->modifier < 128, @"Invalid modifier code");
    profile->_taps[rule->modifier] = *rule;
    profile->_hasTaps = YES;
}

void kr_reject(KRProfile *profile, const char *bytes, size_t count) {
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
    kr_parse(profile, data.bytes, data.length);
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
