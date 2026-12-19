#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <ServiceManagement/ServiceManagement.h>
#include <dlfcn.h>
#include "trackpad/Tap.h"
#import "autoquit/AutoQuit.h"
#import "windows/WindowTiles.h"
#import "screenshot/Screenshot.h"

// MultitouchSupport contact frame ABI. Copy only active contacts before returning.
typedef struct {
    int frame;
    double timestamp;
    int path, state, finger, hand;
    float x, y, unused[14];
} Contact;
_Static_assert(sizeof(Contact) == 96, "Unexpected contact layout");
typedef void (*Callback)(void *, Contact *, int, double, int);
static CFArrayRef (*devicesList)(void);
static void (*subscribe)(void *, Callback), (*unsubscribe)(void *, Callback);
static int (*startDevice)(void *, int), (*stopDevice)(void *);
static NSArray *devices;
static NSMutableDictionary<NSValue *, NSMutableData *> *trackers;
static BOOL paused;

static void middleClick(void) {
    if (!CGPreflightPostEventAccess() || [NSEvent pressedMouseButtons]) return;
    CGEventRef cursor = CGEventCreate(NULL);
    if (!cursor) return;
    CGPoint point = CGEventGetLocation(cursor);
    CFRelease(cursor);
    CGEventRef down = CGEventCreateMouseEvent(NULL,kCGEventOtherMouseDown,point,kCGMouseButtonCenter);
    CGEventRef up = CGEventCreateMouseEvent(NULL,kCGEventOtherMouseUp,point,kCGMouseButtonCenter);
    if (down && up) {
        CGEventSetIntegerValueField(down,kCGMouseEventClickState,1);
        CGEventSetIntegerValueField(up,kCGMouseEventClickState,1);
        CGEventPost(kCGHIDEventTap,down);
        CGEventPost(kCGHIDEventTap,up);
    }
    if (down) CFRelease(down);
    if (up) CFRelease(up);
}

static void receive(void *device, Contact *contacts, int n, double time, int frame) {
    struct { Finger p[4]; int count; } sample = {0};
    for (int i=0; i<n && sample.count<4; ++i) {
        Contact c = contacts[i];
        if (c.state == 3 || c.state == 4)
            sample.p[sample.count++] = (Finger){c.path,c.x,c.y};
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        if (paused) return;
        Tap *tap = trackers[[NSValue valueWithPointer:device]].mutableBytes;
        if (tap && updateTap(tap,time,sample.p,sample.count)) middleClick();
    });
}

static void reconnect(void) {
    if (!devicesList || !subscribe || !unsubscribe || !startDevice || !stopDevice) return;
    for (id device in devices) {
        void *d = (__bridge void *)device;
        unsubscribe(d,receive);
        stopDevice(d);
    }
    trackers = [NSMutableDictionary dictionary];
    devices = CFBridgingRelease(devicesList());
    for (id device in devices) {
        void *d = (__bridge void *)device;
        subscribe(d,receive);
        startDevice(d,0);
        trackers[[NSValue valueWithPointer:d]] = [NSMutableData dataWithLength:sizeof(Tap)];
    }
}

@interface App : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(strong) Screenshot *screenshot;
@property(strong) WindowTiles *tiles;
@property(strong) AutoQuit *autoQuit;
@property(strong) NSStatusItem *item;
@end
@implementation App
- (void)applicationDidFinishLaunching:(NSNotification *)note {
    void *lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",RTLD_NOW);
    if (lib) {
        devicesList = dlsym(lib,"MTDeviceCreateList");
        subscribe = dlsym(lib,"MTRegisterContactFrameCallback");
        unsubscribe = dlsym(lib,"MTUnregisterContactFrameCallback");
        startDevice = dlsym(lib,"MTDeviceStart");
        stopDevice = dlsym(lib,"MTDeviceStop");
    }
    reconnect();
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(wake:)
        name:NSWorkspaceDidWakeNotification object:nil];
    self.screenshot = [Screenshot new];
    [self.screenshot start];
    self.tiles = [WindowTiles new];
    [self.tiles start];
    self.autoQuit = [AutoQuit new];
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSImage *witch = [NSImage imageNamed:@"Witch"];
    witch.template = YES;
    self.item.button.image = witch;
    self.item.button.imagePosition = NSImageLeft;
    [self.item.button setAccessibilityLabel:@"WittiKit"];
    self.item.button.toolTip = @"WittiKit — 画面分割・3本指タップ・自動終了";
    self.item.menu = [NSMenu new];
    self.item.menu.delegate = self;
    [self menuNeedsUpdate:self.item.menu];
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    if (![prefs boolForKey:@"loginInitialized"]) {
        if (SMAppService.mainAppService.status != SMAppServiceStatusEnabled)
            [self login:nil];
        [prefs setBool:YES forKey:@"loginInitialized"];
    }
    [self recordStatus];
    [NSTimer scheduledTimerWithTimeInterval:5 repeats:NO block:^(NSTimer *timer){ [self recordStatus]; }];
    if (!AXIsProcessTrusted()) [self permissions:nil];
    [self.autoQuit start];
}
- (void)recordStatus {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    [prefs setInteger:trackers.count forKey:@"deviceCount"];
    [prefs setInteger:SMAppService.mainAppService.status forKey:@"loginStatus"];
    [prefs setBool:AXIsProcessTrusted() forKey:@"accessibility"];
    [prefs setBool:CGPreflightPostEventAccess() forKey:@"canPost"];
}
- (void)wake:(NSNotification *)note {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{ reconnect(); });
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self recordStatus];
    [menu removeAllItems];
    [menu addItemWithTitle:@"WittiKit" action:nil keyEquivalent:@""];
    if (!AXIsProcessTrusted())
        [menu addItemWithTitle:@"アクセシビリティを許可…" action:@selector(permissions:) keyEquivalent:@""];
    if (!trackers.count)
        [menu addItemWithTitle:@"トラックパッドが見つかりません" action:nil keyEquivalent:@""];
    [menu addItemWithTitle:paused ? @"3本指タップを再開" : @"3本指タップを一時停止" action:@selector(toggle:) keyEquivalent:@""];
    [menu addItemWithTitle:@"トラックパッドを再検出" action:@selector(rescan:) keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    [self.screenshot addItemsToMenu:menu];
    [self.tiles addItemsToMenu:menu];
    [self.autoQuit addItemsToMenu:menu];
    [menu addItem:NSMenuItem.separatorItem];
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    NSMenuItem *login = [menu addItemWithTitle:status == SMAppServiceStatusRequiresApproval ?
        @"ログイン項目を許可…" : @"ログイン時に起動" action:@selector(login:) keyEquivalent:@""];
    login.state = status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"WittiKitを終了" action:@selector(terminate:) keyEquivalent:@"q"];
}
- (void)permissions:(id)sender {
    NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
    if (AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options)) return;
    if (!sender) return;
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[NSBundle.mainBundle.bundleURL]];
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}
- (void)toggle:(id)sender {
    paused = !paused;
    self.item.button.title = paused ? @" Ⅱ" : @"";
    for (NSMutableData *data in trackers.allValues) memset(data.mutableBytes,0,sizeof(Tap));
}
- (void)rescan:(id)sender { reconnect(); }
- (void)login:(id)sender {
    SMAppService *service = SMAppService.mainAppService;
    if (service.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    NSError *error = nil;
    if (service.status == SMAppServiceStatusEnabled) [service unregisterAndReturnError:&error];
    else [service registerAndReturnError:&error];
    if (error) [[NSAlert alertWithError:error] runModal];
    else if (service.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
}
@end
int main(int argc, const char **argv) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        App *delegate = [App new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
