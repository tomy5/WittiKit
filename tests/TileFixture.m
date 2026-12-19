// End-to-end test of the installed hotkeys. Send only while our fixture is active.
#import "../src/windows/Layout.h"
#import <Carbon/Carbon.h>
static void pauseFor(double seconds) {
    NSDate *end=[NSDate dateWithTimeIntervalSinceNow:seconds];
    while (end.timeIntervalSinceNow>0) {
        NSEvent *e=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:end inMode:NSDefaultRunLoopMode dequeue:YES];
        if (e) [NSApp sendEvent:e];
        [NSApp updateWindows];
    }
}
static BOOL closeEnough(NSRect a, NSRect b) {
    return fabs(a.origin.x-b.origin.x)<=1 && fabs(a.origin.y-b.origin.y)<=1 &&
           fabs(a.size.width-b.size.width)<=1 && fabs(a.size.height-b.size.height)<=1;
}
static BOOL testDrag(NSWindow *win) {
    CGPoint start=NSMakePoint(NSMidX(win.frame), NSMaxY(win.frame)-14);
    if (!win.keyWindow || !NSApp.active || NSEvent.pressedMouseButtons ||
        [NSWindow windowNumberAtPoint:start belowWindowWithWindowNumber:0]!=win.windowNumber) return NO;
    NSRect area=win.screen.visibleFrame;
    CGFloat end=NSMinX(win.screen.frame)+6;
    CGFloat h=NSMaxY(NSScreen.screens.firstObject.frame);
    CGPoint old=NSEvent.mouseLocation;
    start.y=h-start.y;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        for (int i=0;i<=31;i++) {
            CGPoint point=CGPointMake(start.x+(end-start.x)*MIN(i,30)/30.,start.y);
            CGEventType kind=i==0?kCGEventLeftMouseDown:i==31?kCGEventLeftMouseUp:kCGEventLeftMouseDragged;
            CGEventRef event=CGEventCreateMouseEvent(NULL,kind,point,kCGMouseButtonLeft);
            CGEventSetIntegerValueField(event,kCGMouseEventClickState,1);
            CGEventPost(kCGHIDEventTap,event);
            CFRelease(event);
            usleep(i==30?160000:22000);
        }
        CGWarpMouseCursorPosition(CGPointMake(old.x,h-old.y));
    });
    pauseFor(1.65);
    NSLog(@"Drag result %@ expected %@",NSStringFromRect(win.frame),NSStringFromRect(tileFrame(area,LeftHalf)));
    return closeEnough(win.frame,tileFrame(area,LeftHalf));
}
static void shortcut(NSWindow *win, CGKeyCode key, BOOL shift) {
    if (NSApp.active && !win.keyWindow) [win makeKeyWindow];
    if (!NSApp.active || !win.keyWindow || NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier!=getpid()) {
        NSLog(@"テストウインドウが手前にないため検証を中止しました");
        exit(2);
    }
    CGEventFlags flags=kCGEventFlagMaskControl|kCGEventFlagMaskAlternate;
    if (shift) flags|=kCGEventFlagMaskShift;
    if (key>=kVK_LeftArrow && key<=kVK_UpArrow) flags|=kCGEventFlagMaskNumericPad|kCGEventFlagMaskSecondaryFn;
    for (int down=1;down>=0;down--) {
        CGEventRef event=CGEventCreateKeyboardEvent(NULL,key,down);
        CGEventSetFlags(event,flags);
        CGEventPost(kCGHIDEventTap,event);
        CFRelease(event);
    }
    pauseFor(.55);
}
static BOOL testEdges(NSWindow *win) {
    NSScreen *a=win.screen;
    NSArray *screens=NSScreen.screens;
    if (screens.count!=2) return NO;
    NSScreen *b=[a isEqual:screens.firstObject] ? screens.lastObject : screens.firstObject;
    NSRect original=win.frame;
    BOOL left=directionCost(a.frame,b.frame,LeftHalf)<CGFLOAT_MAX;
    CGKeyCode forward=left?kVK_LeftArrow:kVK_RightArrow;
    CGKeyCode back=left?kVK_RightArrow:kVK_LeftArrow;
    Tile local=left?LeftHalf:RightHalf, remote=left?RightHalf:LeftHalf;
    shortcut(win,forward,NO);
    if (!closeEnough(win.frame,tileFrame(a.visibleFrame,local))) return NO;
    shortcut(win,forward,NO);
    if (!closeEnough(win.frame,tileFrame(b.visibleFrame,remote))) return NO;
    shortcut(win,back,NO);
    if (!closeEnough(win.frame,tileFrame(a.visibleFrame,local))) return NO;
    shortcut(win,left?kVK_ANSI_J:kVK_ANSI_K,NO);
    shortcut(win,forward,NO);
    if (!closeEnough(win.frame,tileFrame(b.visibleFrame,left?BottomRight:BottomLeft))) return NO;
    shortcut(win,kVK_Delete,NO);
    if (!closeEnough(win.frame,original)) return NO;
    puts("Edge crossing, reverse, quarter and restore passed");
    return YES;
}
static BOOL testDisplays(NSWindow *win) {
    NSScreen *source=win.screen, *other=nil;
    for (NSScreen *s in NSScreen.screens) if (s!=source) { other=s; break; }
    if (!other) return NO;
    CGFloat dx=NSMidX(other.frame)-NSMidX(source.frame),dy=NSMidY(other.frame)-NSMidY(source.frame);
    CGKeyCode forward=fabs(dy)>fabs(dx)? (dy>0?kVK_UpArrow:kVK_DownArrow) : (dx>0?kVK_RightArrow:kVK_LeftArrow);
    CGKeyCode back=fabs(dy)>fabs(dx)? (dy>0?kVK_DownArrow:kVK_UpArrow) : (dx>0?kVK_LeftArrow:kVK_RightArrow);
    NSRect original=win.frame;
    for (int i=0;i<3;i++) {
        if (i==1) shortcut(win,kVK_LeftArrow,NO);
        if (i==2) shortcut(win,kVK_ANSI_K,NO);
        NSRect start=win.frame, area=source.visibleFrame;
        NSRect expected=transferFrame(start,area,other.visibleFrame);
        shortcut(win,forward,YES);
        NSLog(@"%@ to %@ expected %@ got %@",source.localizedName,other.localizedName,NSStringFromRect(expected),NSStringFromRect(win.frame));
        if (!closeEnough(win.frame,expected)) return NO;
        shortcut(win,back,YES);
        NSLog(@"back expected %@ got %@",NSStringFromRect(start),NSStringFromRect(win.frame));
        if (!closeEnough(win.frame,start)) return NO;
    }
    shortcut(win,kVK_Delete,NO);
    NSLog(@"restore expected %@ got %@",NSStringFromRect(original),NSStringFromRect(win.frame));
    return closeEnough(win.frame,original);
}
int main(int argc, const char **argv) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        dispatch_async(dispatch_get_main_queue(), ^{
        NSWindow *win=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,480,320)
           styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskResizable|NSWindowStyleMaskClosable
           backing:NSBackingStoreBuffered defer:NO];
        win.releasedWhenClosed=NO;
        win.title=@"WittiKit 画面分割テスト";
        [win center];
        [win makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        pauseFor(1.1);
        if (argc==2 && !strcmp(argv[1],"--edges")) exit(testEdges(win)?0:1);
        if (argc==2 && !strcmp(argv[1],"--drag")) exit(testDrag(win)?0:1);
        if (argc==2 && !strcmp(argv[1],"--displays")) exit(testDisplays(win)?0:1);
        NSRect original=win.frame, area=win.screen.visibleFrame;
        CGKeyCode keys[]={kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow,
            kVK_ANSI_U,kVK_ANSI_I,kVK_ANSI_J,kVK_ANSI_K,kVK_Return,kVK_Delete};
        int passed=0;
        for (Tile t=0;t<TileCount;t++) {
            shortcut(win,keys[t],NO);
            NSRect expected=t==Restore ? original : tileFrame(area,t);
            if (closeEnough(win.frame,expected)) passed++;
            else NSLog(@"Tile %ld expected %@ got %@",(long)t,NSStringFromRect(expected),NSStringFromRect(win.frame));
        }
        printf("%d/10 placements passed\n",passed);
        exit(passed==10?0:1);
        });
        [app run];
    }
}
