#import "../WindowTiles.m"

static BOOL checkPlacement(id win, NSRect expected) {
    BOOL ok=writeFrame(win,expected);
    NSRect actual=windowFrame(win);
    NSLog(@"Qt check write=%d expected=%@ got=%@",ok,NSStringFromRect(expected),NSStringFromRect(actual));
    if (!ok) {
        AXUIElementRef target=(__bridge AXUIElementRef)win;
        Boolean canSize=false;
        AXError query=AXUIElementIsAttributeSettable(target,kAXSizeAttribute,&canSize);
        NSRect r=flipped(expected);
        id size=CFBridgingRelease(AXValueCreate(kAXValueCGSizeType,&r.size));
        id pos=CFBridgingRelease(AXValueCreate(kAXValueCGPointType,&r.origin));
        AXError a=AXUIElementSetAttributeValue(target,kAXSizeAttribute,(__bridge CFTypeRef)size);
        AXError b=AXUIElementSetAttributeValue(target,kAXPositionAttribute,(__bridge CFTypeRef)pos);
        NSLog(@"Qt check query=%d writable=%d size=%d pos=%d",query,canSize,a,b);
    }
    return ok && NSEqualRects(actual,expected);
}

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
    if (!checkPlacement(win,half)) return 6;
    // A virtual target area allows the single-display runner to test transfer and restore.
    NSRect target=NSInsetRect(area,60,40);
    NSRect moved=transferFrame(windowFrame(win),area,target);
    if (!NSEqualRects(moved,tileFrame(target,RightHalf)) || !checkPlacement(win,moved)) return 7;
    if (!checkPlacement(win,first)) return 8;
    return 0;
}
