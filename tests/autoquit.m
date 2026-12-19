// Only watch the temporary fixture launched by this test.
#import "../src/autoquit/AutoQuit.m"
#include <assert.h>
static void waitFor(double seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
int main(int argc, char **argv) {
    @autoreleasepool {
        assert(protectedID(@"com.apple.finder") && protectedID(@"local.hiromu.ThreePin") && protectedID(nil));
        assert(!protectedID(@"local.WittiKit.WindowTest"));
        if (argc < 2) { puts("Exclusion tests passed"); return 0; }
        if (!AXIsProcessTrusted()) { puts("AX unavailable"); return 2; }
        NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
        config.activates = NO;
        __block NSRunningApplication *fixture;
        [NSWorkspace.sharedWorkspace openApplicationAtURL:[NSURL fileURLWithPath:@(argv[1])]
            configuration:config completionHandler:^(NSRunningApplication *app,NSError *error){ fixture=app; }];
        for (int i=0;i<50 && !fixture;i++) waitFor(.1);
        assert([fixture.bundleIdentifier isEqual:@"local.WittiKit.WindowTest"]);
        waitFor(.6);
        // With --installed, only the running WittiKit app may terminate the fixture.
        BOOL installed = argc == 3 && !strcmp(argv[2],"--installed");
        WindowWatch *watch = installed ? nil : [[WindowWatch alloc] initWithApp:fixture];
        assert(installed || watch);
        AXUIElementRef app = AXUIElementCreateApplication(fixture.processIdentifier);
        NSArray *(^windows)(void) = ^NSArray *{return attribute(app,kAXWindowsAttribute);};
        assert(windows().count == 2);
        AXUIElementRef second = (__bridge AXUIElementRef)windows().lastObject;
        assert(AXUIElementSetAttributeValue(second,kAXMinimizedAttribute,kCFBooleanTrue)==kAXErrorSuccess);
        waitFor(.4);
        assert(windows().count == 2);
        for (int n=2;n>0;n--) {
            AXUIElementRef win = (__bridge AXUIElementRef)windows().firstObject;
            if (n==2 && CFEqual(win,second)) win = (__bridge AXUIElementRef)windows().lastObject;
            if (n==1) {
                assert([attribute(win,kAXMinimizedAttribute) boolValue]);
                AXUIElementSetAttributeValue(win,kAXMinimizedAttribute,kCFBooleanFalse);
                waitFor(.4);
            }
            id button = attribute(win,kAXCloseButtonAttribute);
            assert(button && AXUIElementPerformAction((__bridge AXUIElementRef)button,kAXPressAction)==kAXErrorSuccess);
            waitFor(1.6);
            NSLog(@"After closing window: alive=%d windows=%lu",!fixture.terminated,windows().count);
            if (n==2) assert(!fixture.terminated && windows().count==1);
        }
        assert(fixture.terminated);
        CFRelease(app);
        (void)[watch app];
        puts("Window closure tests passed");
    }
}
