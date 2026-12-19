#import <Cocoa/Cocoa.h>
int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSMutableArray *windows = [NSMutableArray array];
        for (int i=0;i<2;i++){
            NSWindow *w=[[NSWindow alloc] initWithContentRect:NSMakeRect(80+220*i,90,200,80) styleMask: NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable backing:NSBackingStoreBuffered defer:NO];
            w.title=@"WitchKit 動作テスト";
            w.releasedWhenClosed=NO;
            [windows addObject:w];
            [w orderFront:nil];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),dispatch_get_main_queue(),^{[app terminate:nil];});
        [app run];
        [windows removeAllObjects];
    }
}
