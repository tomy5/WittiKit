#import "AutoQuit.h"
#import <ApplicationServices/ApplicationServices.h>

static NSString *const disabledKey = @"autoQuitDisabled";
static NSString *const exclusionsKey = @"autoQuitExclusions";

static BOOL protectedID(NSString *identifier) {
    return !identifier.length || [identifier.lowercaseString isEqual:@"com.apple.finder"] ||
        [identifier isEqual:@"local.hiromu.ThreePin"] ||
        [identifier isEqual:NSBundle.mainBundle.bundleIdentifier];
}

static BOOL eligible(NSRunningApplication *app) {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    return app && !app.terminated && app.activationPolicy == NSApplicationActivationPolicyRegular &&
        !protectedID(app.bundleIdentifier) && ![prefs boolForKey:disabledKey] &&
        ![prefs dictionaryForKey:exclusionsKey][app.bundleIdentifier];
}

// Only an explicit, successful empty AXWindows result permits termination.
// Minimized windows and windows on other Spaces still count.
static id attribute(AXUIElementRef element, CFStringRef name) {
    CFTypeRef value = NULL;
    if (AXUIElementCopyAttributeValue(element,name,&value) != kAXErrorSuccess) return nil;
    return CFBridgingRelease(value);
}

@interface WindowWatch : NSObject {
    AXObserverRef observer;
    AXUIElementRef root;
    NSUInteger generation;
}
@property(nonatomic,strong) NSRunningApplication *app;
- (instancetype)initWithApp:(NSRunningApplication *)app;
- (void)scan;
- (void)closed;
@end

static void changed(AXObserverRef observer, AXUIElementRef element, CFStringRef name, void *context) {
    WindowWatch *watch = (__bridge WindowWatch *)context;
    if (CFEqual(name,kAXUIElementDestroyedNotification)) [watch closed];
    else [watch scan];
}

@implementation WindowWatch
- (instancetype)initWithApp:(NSRunningApplication *)app {
    if (!(self = [super init])) return nil;
    _app = app;
    pid_t pid = app.processIdentifier;
    if (AXObserverCreate(pid,changed,&observer) != kAXErrorSuccess) return nil;
    root = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(root,0.2);
    CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),kCFRunLoopDefaultMode);
    AXObserverAddNotification(observer,root,kAXWindowCreatedNotification,(__bridge void *)self);
    AXObserverAddNotification(observer,root,kAXFocusedWindowChangedNotification,(__bridge void *)self);
    [self scan];
    return self;
}
- (void)dealloc {
    if (observer) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),kCFRunLoopDefaultMode);
        CFRelease(observer);
    }
    if (root) CFRelease(root);
}
- (void)scan {
    NSArray *windows = attribute(root,kAXWindowsAttribute);
    if (![windows isKindOfClass:NSArray.class] || !windows.count) return;
    ++generation;
    for (id obj in windows) {
        AXUIElementRef window = (__bridge AXUIElementRef)obj;
        if ([attribute(window,kAXSubroleAttribute) isEqual:(__bridge NSString *)kAXStandardWindowSubrole])
            AXObserverAddNotification(observer,window,kAXUIElementDestroyedNotification,(__bridge void *)self);
    }
}
- (BOOL)empty {
    if (!eligible(_app) || _app.hidden || !AXIsProcessTrusted()) return NO;
    NSArray *windows = attribute(root,kAXWindowsAttribute);
    return [windows isKindOfClass:NSArray.class] && windows.count == 0;
}
- (void)closed {
    NSUInteger token = ++generation;
    __weak WindowWatch *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        WindowWatch *watch = weak;
        if (!watch || watch->generation != token || ![watch empty]) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            WindowWatch *current = weak;
            if (current && current->generation == token && [current empty])
                [current.app terminate]; // Let the app ask about unsaved work or cancel.
        });
    });
}
@end

@implementation AutoQuit {
    NSMutableDictionary<NSNumber *,WindowWatch *> *watches;
    BOOL trusted;
}
- (void)watch:(NSRunningApplication *)app {
    if (!trusted || !eligible(app)) return;
    NSNumber *pid = @(app.processIdentifier);
    if (watches[pid]) [watches[pid] scan];
    else watches[pid] = [[WindowWatch alloc] initWithApp:app];
}
- (void)reload {
    [watches removeAllObjects];
    trusted = AXIsProcessTrusted();
    if (!trusted) return;
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications)
        [self watch:app];
}
- (void)activated:(NSNotification *)note {
    if (trusted != AXIsProcessTrusted()) [self reload];
    else [self watch:note.userInfo[NSWorkspaceApplicationKey]];
}
- (void)terminated:(NSNotification *)note {
    NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
    [watches removeObjectForKey:@(app.processIdentifier)];
}
- (void)start {
    watches = [NSMutableDictionary dictionary];
    NSNotificationCenter *center = NSWorkspace.sharedWorkspace.notificationCenter;
    [center addObserver:self selector:@selector(activated:) name:NSWorkspaceDidActivateApplicationNotification object:nil];
    [center addObserver:self selector:@selector(activated:) name:NSWorkspaceDidLaunchApplicationNotification object:nil];
    [center addObserver:self selector:@selector(terminated:) name:NSWorkspaceDidTerminateApplicationNotification object:nil];
    [self reload];
}
- (void)toggleEnabled:(NSMenuItem *)item {
    [NSUserDefaults.standardUserDefaults setBool:item.state == NSControlStateValueOn forKey:disabledKey];
    [self reload];
}
- (void)exclude:(NSMenuItem *)item {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *excluded = [[prefs dictionaryForKey:exclusionsKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSString *key = item.representedObject;
    if (excluded[key]) [excluded removeObjectForKey:key];
    else excluded[key] = item.title;
    [prefs setObject:excluded forKey:exclusionsKey];
    [self reload];
}
- (void)addItemsToMenu:(NSMenu *)menu {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSMenuItem *toggle = [menu addItemWithTitle:@"最後のウインドウを閉じたら終了" action:@selector(toggleEnabled:) keyEquivalent:@""];
    toggle.target = self;
    toggle.state = ![prefs boolForKey:disabledKey];
    NSMenuItem *item = [menu addItemWithTitle:@"自動終了しないアプリ" action:nil keyEquivalent:@""];
    NSMenu *sub = [[NSMenu alloc] initWithTitle:item.title];
    item.submenu = sub;
    [sub addItemWithTitle:@"常に除外  ·  Finder、WitchKit" action:nil keyEquivalent:@""];
    [sub addItem:NSMenuItem.separatorItem];
    NSDictionary *excluded = [prefs dictionaryForKey:exclusionsKey] ?: @{};
    NSMutableDictionary *apps = [excluded mutableCopy];
    for (NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications)
        if (app.activationPolicy == NSApplicationActivationPolicyRegular && !protectedID(app.bundleIdentifier))
            apps[app.bundleIdentifier] = app.localizedName ?: app.bundleIdentifier;
    for (NSString *key in [apps keysSortedByValueUsingSelector:@selector(localizedStandardCompare:)]) {
        NSMenuItem *row = [sub addItemWithTitle:apps[key] action:@selector(exclude:) keyEquivalent:@""];
        row.target = self;
        row.representedObject = key;
        row.state = excluded[key] != nil;
    }
}
@end
