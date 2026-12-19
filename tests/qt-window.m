#import "../WindowTiles.m"

// Access only this process's Qt window. No global shortcuts or user input.
int checkWindow(int kind) {
    id app=CFBridgingRelease(AXUIElementCreateApplication(getpid()));
    id win=readAX(app,kAXFocusedWindowAttribute);
    if (!win) return 1;
    NSLog(@"Qt Cocoa subrole=%@ modal=%@ closeButton=%d",
          readAX(win,kAXSubroleAttribute),readAX(win,kAXModalAttribute),
          readAX(win,kAXCloseButtonAttribute)!=nil);
    BOOL player=canTileWindow(win,@"local.moove.player");
    BOOL other=canTileWindow(win,@"org.example.other");
    if (kind==1) return (player || other) ? 2 : 0;
    if (kind==2) return (player && other) ? 0 : 3;
    if (!player || other) return 4;

    NSRect first=windowFrame(win);
    if (NSIsEmptyRect(first)) return 5;
    NSRect area=displayFor(first).visibleFrame;
    NSRect half=tileFrame(area,RightHalf);
    if (!writeFrame(win,half) || !NSEqualRects(windowFrame(win),half)) return 6;
    // A virtual target area allows the single-display runner to test transfer and restore.
    NSRect target=NSInsetRect(area,60,40);
    NSRect moved=transferFrame(windowFrame(win),area,target);
    if (!writeFrame(win,moved) || !NSEqualRects(windowFrame(win),tileFrame(target,RightHalf))) return 7;
    if (!writeFrame(win,first) || !NSEqualRects(windowFrame(win),first)) return 8;
    return 0;
}
