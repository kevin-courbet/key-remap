#import <AppKit/AppKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import "mac.h"

extern void kr_menu(NSMenu *menu);
extern void kr_action(uint8_t tag);
extern void kr_refresh(void);

@interface MenuController : NSObject <NSApplicationDelegate, NSMenuDelegate>
- (void)performAction:(NSMenuItem *)item;
@end

static NSStatusItem *statusItem;

void kr_status(const char *name, const char *label) {
    NSStatusBarButton *button = statusItem.button;
    button.image = [NSImage imageWithSystemSymbolName:@(name) accessibilityDescription:nil];
    button.toolTip = @(label);
    button.accessibilityLabel = @(label);
}

NSMenuItem *kr_item(const char *title, uint8_t tag) {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:@(title)
        action:tag ? @selector(performAction:) : nil keyEquivalent:@""];
    item.target = NSApp.delegate;
    item.tag = tag;
    return item;
}

void kr_error(NSString *message) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"KeyRemap";
    alert.informativeText = message;
    [NSApp activate];
    [alert runModal];
}

void kr_settings(bool privacy) {
    if (!privacy) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    NSURL *url = [NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    if (![NSWorkspace.sharedWorkspace openURL:url])
        kr_error(@"Open System Settings, then choose Privacy & Security and Accessibility.");
}

void kr_quit(void) {
    [NSApp terminate:nil];
}

@implementation MenuController
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    statusItem.autosaveName = @"KeyRemap";
    statusItem.menu = [[NSMenu alloc] initWithTitle:@"KeyRemap"];
    statusItem.menu.delegate = self;
    kr_configure();
    kr_start();
    kr_refresh();
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    kr_refresh();
    kr_menu(menu);
}

- (void)performAction:(NSMenuItem *)item {
    kr_action((uint8_t)item.tag);
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {
    [statusItem.button performClick:nil];
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    kr_stop();
}
@end

static dispatch_source_t handleSignal(int sig) {
    signal(sig, SIG_IGN);
    dispatch_source_t source = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, sig, 0,
                                                       dispatch_get_main_queue());
    dispatch_source_set_event_handler(source, ^{
        if (sig == SIGHUP) {
            kr_reload();
            kr_refresh();
        } else {
            kr_quit();
        }
    });
    dispatch_activate(source);
    return source;
}

uint8_t kr_app(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        MenuController *controller __attribute__((objc_precise_lifetime)) = [MenuController new];
        app.delegate = controller;
        dispatch_source_t term = handleSignal(SIGTERM);
        dispatch_source_t interrupt = handleSignal(SIGINT);
        dispatch_source_t reload = handleSignal(SIGHUP);
        [app run];
        dispatch_source_cancel(term);
        dispatch_source_cancel(interrupt);
        dispatch_source_cancel(reload);
        return 0;
    }
}
