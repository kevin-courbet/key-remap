#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <ServiceManagement/ServiceManagement.h>
#include <signal.h>
#include <unistd.h>
#import "mac.h"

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

uint8_t kr_signal_reload(void) {
    @autoreleasepool {
        NSArray<NSRunningApplication *> *apps = [NSRunningApplication
            runningApplicationsWithBundleIdentifier:@"io.github.kevin-courbet.KeyRemap"];
        pid_t selfPid = getpid();
        BOOL signaled = NO;
        for (NSRunningApplication *app in apps) {
            pid_t pid = app.processIdentifier;
            if (pid > 0 && pid != selfPid) {
                if (kill(pid, SIGHUP) == 0) signaled = YES;
            }
        }
        if (!signaled) {
            fputs("KeyRemap is not running.\n", stderr);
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

static bool sendTapKey(CGEventTapProxy proxy, CGEventFlags flags, uint16_t target) {
    CGEventRef down = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)target, true);
    if (!down) return false;
    CGEventRef up = CGEventCreateKeyboardEvent(NULL, (CGKeyCode)target, false);
    if (!up) {
        CFRelease(down);
        return false;
    }
    CGEventSetFlags(down, flags);
    CGEventSetFlags(up, flags);
    CGEventTapPostEvent(proxy, down);
    CGEventTapPostEvent(proxy, up);
    CFRelease(up);
    CFRelease(down);
    return true;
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
    const KRMacTap *rule = [profile tapForKey:held];
    if (!rule) return event;

    CGEventFlags flags = CGEventGetFlags(event);
    bool modDown = (flags & rule->flag) != 0;
    uint8_t kind = (key == rule->modifier)
        ? (modDown ? KR_EVENT_MODIFIER_DOWN : KR_EVENT_MODIFIER_UP)
        : (modDown ? KR_EVENT_OTHER_DOWN : KR_EVENT_OTHER_UP);
    uint64_t pendingTs = pending ? CGEventGetTimestamp(pending) : 0;
    uint8_t action = kr_decide(kind, CGEventGetTimestamp(event), pending != NULL, pendingTs, rule->timeout_ns);

    switch (action) {
        case KR_DECIDE_PASS:
            reset();
            return event;
        case KR_DECIDE_DELAY:
            reset();
            pending = CGEventCreateCopy(event);
            if (!pending) fputs("KeyRemap could not copy the modifier press.\n", stderr);
            return pending ? NULL : event;
        case KR_DECIDE_CHORD:
            if (pending) CGEventTapPostEvent(proxy, pending);
            reset();
            return event;
        case KR_DECIDE_SEND:
            reset();
            if (!sendTapKey(proxy, flags, rule->target))
                fputs("KeyRemap could not create the tap events.\n", stderr);
            return NULL;
        case KR_DECIDE_DISCARD:
            reset();
            return NULL;
        default:
            abort();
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
