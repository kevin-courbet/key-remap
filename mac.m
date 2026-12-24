#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <ServiceManagement/ServiceManagement.h>
#import "mac.h"

extern uint8_t kr_filter(CGEventTapProxy, CGEventRef, int64_t, CGEventRef, const KRTap *);
enum { KRPass, KRDelay, KRConsume, KRFailed };

bool kr_login_enabled(void) {
    return SMAppService.mainAppService.status == SMAppServiceStatusEnabled;
}

uint8_t kr_login(bool enabled) {
    @autoreleasepool {
        SMAppService *service = SMAppService.mainAppService;
        if (service.status == (enabled ? SMAppServiceStatusEnabled : SMAppServiceStatusNotRegistered))
            return 0;
        NSError *error = nil;
        BOOL ok = enabled ? [service registerAndReturnError:&error]
                          : [service unregisterAndReturnError:&error];
        if (!ok) {
            fprintf(stderr, "KeyRemap login item: %s\n", error.localizedDescription.UTF8String);
            return 1;
        }
        if (enabled && service.status != SMAppServiceStatusEnabled) {
            fputs("Allow KeyRemap in System Settings > General > Login Items & Extensions.\n", stderr);
            return 1;
        }
        return 0;
    }
}

static CFMachPortRef tap;
static CGEventRef pending;
static KRProfile *profile;
static BOOL pausedByUser;

static void reset(void) {
    if (pending) CFRelease(pending);
    pending = NULL;
}

static CGEventRef callback(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    (void)context;
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        reset();
        CGEventTapEnable(tap, true);
        return event;
    }

    int64_t key = type == kCGEventFlagsChanged
        ? CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode) : -1;
    int64_t held = pending ? CGEventGetIntegerValueField(pending, kCGKeyboardEventKeycode) : key;
    const KRTap *rule = [profile tapForKey:held];
    if (!rule) return event;
    uint8_t action = kr_filter(proxy, event, key, pending, rule);
    reset();
    switch (action) {
        case KRPass: return event;
        case KRDelay:
            pending = CGEventCreateCopy(event);
            if (!pending) fputs("KeyRemap could not copy the modifier press.\n", stderr);
            return pending ? NULL : event;
        case KRConsume: return NULL;
        case KRFailed: fputs("KeyRemap could not create the tap events.\n", stderr); return NULL;
        default: abort();
    }
}

static CFMachPortRef createTap(void) {
    if (!CGPreflightPostEventAccess() && !CGRequestPostEventAccess()) {
        fputs("Allow KeyRemap in System Settings > Privacy & Security > Accessibility.\n", stderr);
        return NULL;
    }
    CGEventMask mask = CGEventMaskBit(kCGEventFlagsChanged) | CGEventMaskBit(kCGEventKeyDown)
        | CGEventMaskBit(kCGEventLeftMouseDown) | CGEventMaskBit(kCGEventRightMouseDown)
        | CGEventMaskBit(kCGEventOtherMouseDown) | CGEventMaskBit(kCGEventScrollWheel);
    CFMachPortRef port = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap,
                                        kCGEventTapOptionDefault, mask, callback, NULL);
    if (!port) fputs("KeyRemap could not create the keyboard event tap.\n", stderr);
    return port;
}

uint8_t kr_authorize(void) {
    CFMachPortRef port = createTap();
    if (!port) return 1;
    CFRelease(port);
    puts("KeyRemap has keyboard access.");
    return 0;
}

static IOHIDEventSystemClientRef client;
static CFRunLoopSourceRef source;

void kr_configure(void) {
    profile = kr_load(YES);
}

bool kr_empty(void) {
    return !profile.mappings.count && !profile.hasTaps;
}

bool kr_authorized(void) {
    return !profile.hasTaps || CGPreflightPostEventAccess();
}

static NSArray *mapping(void) {
    return CFBridgingRelease(IOHIDEventSystemClientCopyProperty(client, CFSTR("UserKeyMapping")));
}

static bool apply(NSArray *value) {
    return IOHIDEventSystemClientSetProperty(client, CFSTR("UserKeyMapping"), (__bridge CFArrayRef)value)
        && [mapping() isEqual:value];
}

bool kr_active(void) {
    return !kr_empty() && (!profile.hasTaps || (tap && CGEventTapIsEnabled(tap)))
        && (!profile.mappings.count || (client && [mapping() isEqual:profile.mappings]));
}

static void releaseTap(void) {
    if (source) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
        CFRelease(source);
        source = NULL;
    }
    if (tap) {
        CFMachPortInvalidate(tap);
        CFRelease(tap);
        tap = NULL;
    }
    reset();
}

static void releaseClient(void) {
    if (client) CFRelease(client);
    client = NULL;
}

void kr_stop(void) {
    // Another remapper may have taken ownership during this session.
    if (client && [mapping() isEqual:profile.mappings] && !apply(@[])) {
        kr_error(@"macOS could not restore the keyboard. Try pausing again before quitting.");
        return;
    }
    releaseClient();
    releaseTap();
    pausedByUser = !kr_empty();
}

static NSString *replaceMappings(NSArray *next) {
    if (!client && !next.count) return nil;
    BOOL owned = client != NULL;
    if (!client) client = IOHIDEventSystemClientCreateSimpleClient(NULL);
    if (!client) return @"macOS could not connect to the keyboard service.";
    NSArray *previous = mapping();
    if (previous.count && ![previous isEqual:profile.mappings]) {
        releaseClient();
        return next.count ? @"Another app has mapped keys. Clear those mappings before resuming." : nil;
    }
    if (![previous isEqual:next] && !apply(next)) {
        if (!owned) releaseClient();
        return @"macOS declined the key mappings. Check your keyboard permissions and try again.";
    }
    if (!next.count) releaseClient();
    return nil;
}

static void activate(KRProfile *next) {
    if ((next.mappings.count || next.hasTaps) &&
        [NSRunningApplication runningApplicationsWithBundleIdentifier:@"org.pqrs.Karabiner-Menu"].count) {
        kr_error(@"Quit Karabiner-Elements before resuming so only one app remaps the keyboard.");
        return;
    }
    // Stage input access before changing the keyboard, including during a live reload.
    BOOL addingTap = next.hasTaps && !tap;
    if (addingTap) {
        tap = createTap();
        if (!tap) {
            if (CGPreflightPostEventAccess()) kr_error(@"macOS could not create the keyboard event tap.");
            else if (kr_active()) kr_error(@"Allow KeyRemap in Accessibility settings, then reload the mappings.");
            return;
        }
        source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
        if (!source) {
            releaseTap();
            kr_error(@"macOS could not connect to the keyboard service.");
            return;
        }
    }
    NSString *issue = replaceMappings(next.mappings);
    if (issue) {
        if (addingTap) releaseTap();
        kr_error(issue);
        return;
    }
    reset();
    profile = next;
    if (!next.hasTaps) releaseTap();
    if (addingTap) CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
}

void kr_start(void) {
    pausedByUser = NO;
    if (kr_empty() || kr_active()) return;
    if (tap && !CGEventTapIsEnabled(tap)) releaseTap();
    activate(profile);
}

void kr_reload(void) {
    KRProfile *next = kr_load(NO);
    if (!next) return;
    if (kr_active()) {
        activate(next);
    } else {
        BOOL paused = pausedByUser;
        kr_stop();
        if (client || tap) return;
        profile = next;
        pausedByUser = paused && !kr_empty();
        if (!pausedByUser) kr_start();
    }
}
