#import "../WindowTiles.m"

// Call the in-process AppKit accessibility provider, without controlling any other app.
int checkWindow(void *view) {
    NSWindow *w = [(__bridge NSView *)view window];
    if (!w) return 1;
    NSLog(@"Qt Cocoa role=%@ subrole=%@ modal=%d sizeWritable=%d positionWritable=%d",
          w.accessibilityRole, w.accessibilitySubrole, w.isAccessibilityModal,
          [w isAccessibilitySelectorAllowed:@selector(setAccessibilitySize:)],
          [w isAccessibilitySelectorAllowed:@selector(setAccessibilityPosition:)]);
    id app=CFBridgingRelease(AXUIElementCreateApplication(getpid()));
    id window=readAX(app,kAXFocusedWindowAttribute);
    NSLog(@"AX focused=%d main=%d count=%lu subrole=%@",window!=nil,readAX(app,kAXMainWindowAttribute)!=nil,
          (unsigned long)[readAX(app,kAXWindowsAttribute) count],readAX(window,kAXSubroleAttribute));
    [w setAccessibilitySize:NSMakeSize(480,320)];
    [w setAccessibilityPosition:NSMakePoint(80,100)];
    return 0;
}
