#import "WindowTiles.h"
#import "Layout.h"
#import <Carbon/Carbon.h>
#import <ApplicationServices/ApplicationServices.h>

enum { ActionCount = TileCount + 4 };
static const UInt32 keys[ActionCount] = {kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow,
    kVK_ANSI_U,kVK_ANSI_I,kVK_ANSI_J,kVK_ANSI_K,kVK_Return,kVK_Delete,
    kVK_LeftArrow,kVK_RightArrow,kVK_UpArrow,kVK_DownArrow};
static NSString *const noDrag = @"disableEdgeDrag";
static NSString *const noKeys = @"disableTileKeys";

static id readAX(id obj, CFStringRef key) {
    if (!obj) return nil;
    CFTypeRef result = NULL;
    if (AXUIElementCopyAttributeValue((__bridge AXUIElementRef)obj,key,&result)!=kAXErrorSuccess) return nil;
    return CFBridgingRelease(result);
}
// Qt on macOS exposes Moove's frameless player as a non-modal AXDialog.
// Keep this exception local to window placement, never automatic termination.
static BOOL canTileWindow(id win, NSString *bundleID) {
    id subrole=readAX(win,kAXSubroleAttribute);
    if (![subrole isEqual:(__bridge id)kAXStandardWindowSubrole]) {
        if (![bundleID isEqual:@"local.moove.player"] ||
            ![subrole isEqual:(__bridge id)kAXDialogSubrole] ||
            ![readAX(win,kAXModalAttribute) isEqual:@NO] ||
            readAX(win,kAXCloseButtonAttribute)) return NO;
    }
    return ![readAX(win,CFSTR("AXFullScreen")) boolValue] &&
           ![readAX(win,kAXMinimizedAttribute) boolValue];
}
static id focusedWindow(void) {
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    pid_t pid = front.processIdentifier;
    if (pid<=0 || pid==getpid()) return nil;
    id app = CFBridgingRelease(AXUIElementCreateApplication(pid));
    AXUIElementSetMessagingTimeout((__bridge AXUIElementRef)app,0.15);
    id win = readAX(app,kAXFocusedWindowAttribute);
    return canTileWindow(win,front.bundleIdentifier) ? win : nil;
}
static NSRect flipped(NSRect r) {
    return flipRect(r,NSMaxY(NSScreen.screens.firstObject.frame));
}
static NSRect windowFrame(id win) {
    id pos = readAX(win,kAXPositionAttribute), size = readAX(win,kAXSizeAttribute);
    NSRect r;
    if (!pos || !size || !AXValueGetValue((__bridge AXValueRef)pos,kAXValueCGPointType,&r.origin) ||
        !AXValueGetValue((__bridge AXValueRef)size,kAXValueCGSizeType,&r.size)) return NSZeroRect;
    return flipped(r);
}
static NSScreen *displayFor(NSRect r) {
    NSScreen *best = nil;
    CGFloat area = 0;
    for (NSScreen *s in NSScreen.screens) {
        NSRect overlap = NSIntersectionRect(s.frame,r);
        CGFloat a = overlap.size.width * overlap.size.height;
        if (a>area) { best=s; area=a; }
    }
    return best;
}
static NSScreen *neighbor(NSScreen *from, Tile direction, BOOL allowVerticalPair) {
    NSArray<NSScreen *> *screens=NSScreen.screens;
    NSScreen *best=nil;
    CGFloat cost=CGFLOAT_MAX;
    for (NSScreen *s in screens) {
        if ([s isEqual:from]) continue;
        CGFloat d=directionCost(from.frame,s.frame,direction);
        if (d<cost) { cost=d; best=s; }
    }
    // With two vertically stacked displays either horizontal edge reaches the other one.
    if (!best && allowVerticalPair && screens.count==2) {
        NSScreen *other=[screens.firstObject isEqual:from] ? screens.lastObject : screens.firstObject;
        if (directionCost(from.frame,other.frame,LeftHalf)==CGFLOAT_MAX &&
            directionCost(from.frame,other.frame,RightHalf)==CGFLOAT_MAX) return other;
    }
    return best;
}
static BOOL applyFrame(id win, NSRect frame) {
    AXUIElementRef target = (__bridge AXUIElementRef)win;
    Boolean resizable = false;
    if (AXUIElementIsAttributeSettable(target,kAXSizeAttribute,&resizable)!=kAXErrorSuccess || !resizable)
        return NO;
    NSRect r = flipped(frame);
    id pos = CFBridgingRelease(AXValueCreate(kAXValueCGPointType,&r.origin));
    id size = CFBridgingRelease(AXValueCreate(kAXValueCGSizeType,&r.size));
    // Resize on both sides of the move for apps that constrain size to the current display.
    AXUIElementSetAttributeValue(target,kAXSizeAttribute,(__bridge CFTypeRef)size);
    AXError moved = AXUIElementSetAttributeValue(target,kAXPositionAttribute,(__bridge CFTypeRef)pos);
    AXError resized = AXUIElementSetAttributeValue(target,kAXSizeAttribute,(__bridge CFTypeRef)size);
    return moved==kAXErrorSuccess && resized==kAXErrorSuccess;
}

// Chrome can acknowledge a second AX write while undoing the first one.
// Keep only the latest request per window while a change is settling.
@interface ChromePlacement : NSObject
@property NSRect goal;
@property NSRect observed;
@property PlacementStep applied;
@end
@implementation ChromePlacement
@end
static NSMapTable *pendingPlacements;

static NSRect requestedFrame(id win) {
    ChromePlacement *pending=win ? [pendingPlacements objectForKey:win] : nil;
    return pending ? pending.goal : windowFrame(win);
}

static BOOL advanceChrome(id win, ChromePlacement *pending) {
    NSRect current=windowFrame(win);
    if (NSIsEmptyRect(current) || !displayFor(pending.goal)) return NO;
    PlacementStep step=placementStep(current,pending.goal,pending.applied);
    if (step==PlacementDone) return YES;
    pending.applied |= step;
    NSRect target=flipped(pending.goal);
    BOOL move=step==MoveOnly;
    id value=move ? CFBridgingRelease(AXValueCreate(kAXValueCGPointType,&target.origin))
                  : CFBridgingRelease(AXValueCreate(kAXValueCGSizeType,&target.size));
    AXError result=AXUIElementSetAttributeValue((__bridge AXUIElementRef)win,
        move ? kAXPositionAttribute : kAXSizeAttribute,(__bridge CFTypeRef)value);
    if (result!=kAXErrorSuccess) return NO;
    pending.observed=windowFrame(win);
    [pendingPlacements setObject:pending forKey:win];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if ([pendingPlacements objectForKey:win]!=pending) return;
        [pendingPlacements removeObjectForKey:win];
        // Do not override a manual drag or operate on a newly selected window.
        if ((NSEvent.pressedMouseButtons & 1) || !NSEqualRects(windowFrame(win),pending.observed) ||
            !canTileWindow(win,@"com.google.Chrome")) return;
        advanceChrome(win,pending);
    });
    return YES;
}

static BOOL queueChrome(id win, NSRect goal) {
    if (!pendingPlacements) pendingPlacements=[NSMapTable strongToStrongObjectsMapTable];
    ChromePlacement *pending=[pendingPlacements objectForKey:win];
    BOOL queued=pending!=nil;
    if (!pending) pending=[ChromePlacement new];
    pending.goal=goal;
    pending.applied=0;
    return queued || advanceChrome(win,pending);
}

static BOOL writeFrame(id win, NSRect frame) {
    pid_t pid=0;
    if (AXUIElementGetPid((__bridge AXUIElementRef)win,&pid)==kAXErrorSuccess &&
        [[NSRunningApplication runningApplicationWithProcessIdentifier:pid].bundleIdentifier isEqual:@"com.google.Chrome"])
        return queueChrome(win,frame);
    NSScreen *before = displayFor(windowFrame(win));
    NSScreen *after = displayFor(frame);
    BOOL success = applyFrame(win,frame);
    if (before && after && before!=after) {
        // AppKit can still enforce the old screen's bounds during the first resize.
        // Retry only if the user has not moved or resized this window in the meantime.
        NSRect first = windowFrame(win);
        if (!NSEqualRects(first,frame) && displayFor(first)==after) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,140*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                if (!(NSEvent.pressedMouseButtons & 1) && [win isEqual:focusedWindow()] &&
                    NSEqualRects(windowFrame(win),first) && [NSScreen.screens containsObject:after])
                    applyFrame(win,frame);
            });
        }
    }
    return success;
}

@interface WindowTiles ()
- (void)performTile:(Tile)tile fromKey:(BOOL)fromKey;
- (void)moveDirection:(Tile)direction;
@end

static OSStatus handleKey(EventHandlerCallRef next,EventRef event,void *context) {
    EventHotKeyID key;
    if (GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(key),NULL,&key)
        || key.signature!='WtKt' || key.id>=ActionCount) return eventNotHandledErr;
    WindowTiles *tiles=(__bridge WindowTiles *)context;
    if (key.id<TileCount) [tiles performTile:key.id fromKey:YES];
    else [tiles moveDirection:key.id-TileCount];
    return noErr;
}

@implementation WindowTiles {
    EventHotKeyRef hotKeys[ActionCount];
    NSMapTable *originals;
    NSPanel *preview;
    id monitor, dragged;
    NSRect startFrame;
    NSPoint down;
    Tile candidate;
    NSScreen *destination;
    BOOL moving;
}
- (void)start {
    originals = [NSMapTable strongToStrongObjectsMapTable];
    EventTypeSpec event = {kEventClassKeyboard,kEventHotKeyPressed};
    InstallApplicationEventHandler(handleKey,1,&event,(__bridge void *)self,NULL);
    [self configure];
}
- (void)configure {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    int count=0;
    for (UInt32 i=0;i<ActionCount;i++) {
        if (hotKeys[i]) UnregisterEventHotKey(hotKeys[i]);
        hotKeys[i]=NULL;
        if (![prefs boolForKey:noKeys]) {
            EventHotKeyID key={'WtKt',i};
            if (RegisterEventHotKey(keys[i],controlKey|optionKey|(i>=TileCount ? shiftKey : 0),key,GetApplicationEventTarget(),0,&hotKeys[i])==noErr)
                count++;
        }
    }
    [prefs setInteger:count forKey:@"registeredTileKeys"];
    if (monitor) { [NSEvent removeMonitor:monitor]; monitor=nil; }
    [self resetDrag];
    if (![prefs boolForKey:noDrag]) {
        __weak WindowTiles *weak = self;
        monitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown |
            NSEventMaskLeftMouseDragged | NSEventMaskLeftMouseUp handler:^(NSEvent *event){
            [weak mouse:event];
        }];
    }
}
- (void)place:(id)win tile:(Tile)t screen:(NSScreen *)s original:(NSRect)r {
    if (!win || !s || NSIsEmptyRect(r)) { NSBeep(); return; }
    NSValue *saved = [originals objectForKey:win];
    if (t==Restore) {
        if (!saved || !displayFor(saved.rectValue) || !writeFrame(win,saved.rectValue)) { NSBeep(); return; }
        [originals removeObjectForKey:win];
    } else if (writeFrame(win,t==NoTile ? transferFrame(r,displayFor(r).visibleFrame,s.visibleFrame)
                                       : tileFrame(s.visibleFrame,t))) {
        if (!saved) {
            if (originals.count>=128) [originals removeObjectForKey:originals.keyEnumerator.nextObject];
            [originals setObject:[NSValue valueWithRect:r] forKey:win];
        }
    } else NSBeep();
}
- (void)performTile:(Tile)t fromKey:(BOOL)fromKey {
    id win=focusedWindow();
    NSRect r=requestedFrame(win);
    NSScreen *screen=displayFor(r);
    if (fromKey && screen) {
        Tile next=crossingTile(r,screen.visibleFrame,t);
        if (next!=NoTile) {
            NSScreen *other=neighbor(screen,t,YES);
            if (other) { screen=other; t=next; }
        }
    }
    [self place:win tile:t screen:screen original:r];
}
- (void)moveDirection:(Tile)direction {
    id win=focusedWindow();
    NSRect r=requestedFrame(win);
    NSScreen *from=displayFor(r);
    if (!from) { NSBeep(); return; }
    NSScreen *best=neighbor(from,direction,NO);
    if (best) [self place:win tile:NoTile screen:best original:r];
}
- (void)selectDisplay:(NSMenuItem *)item {
    id win=focusedWindow();
    NSRect r=requestedFrame(win);
    NSScreen *from=displayFor(r);
    for (NSScreen *s in NSScreen.screens) {
        if (from && [s.deviceDescription[@"NSScreenNumber"] isEqual:item.representedObject]) {
            if (s!=from) [self place:win tile:NoTile screen:s original:r];
            return;
        }
    }
    NSBeep();
}
- (void)resetDrag {
    dragged=nil;
    destination=nil;
    moving=NO;
    candidate=NoTile;
    [preview orderOut:nil];
}
- (void)showPreview {
    if (!preview) {
        preview = [[NSPanel alloc] initWithContentRect:NSZeroRect styleMask:NSWindowStyleMaskBorderless |
            NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
        preview.opaque=NO;
        preview.backgroundColor=NSColor.clearColor;
        preview.ignoresMouseEvents=YES;
        preview.level=NSFloatingWindowLevel;
        preview.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorTransient;
        preview.contentView.wantsLayer=YES;
        CALayer *layer=preview.contentView.layer;
        layer.cornerRadius=14;
        layer.borderWidth=3;
        layer.borderColor=NSColor.controlAccentColor.CGColor;
        layer.backgroundColor=[NSColor.controlAccentColor colorWithAlphaComponent:.22].CGColor;
    }
    [preview setFrame:NSInsetRect(tileFrame(destination.visibleFrame,candidate),5,5) display:YES];
    [preview orderFrontRegardless];
}
- (void)mouse:(NSEvent *)event {
    NSPoint p=NSEvent.mouseLocation;
    if (event.type==NSEventTypeLeftMouseDown) {
        [self resetDrag];
        down=p;
        return;
    }
    if (event.type==NSEventTypeLeftMouseUp) {
        id win=dragged;
        Tile t=candidate;
        NSScreen *screen=destination;
        NSRect original=startFrame;
        BOOL apply=moving && screen && t!=NoTile && edgeTile(screen.frame,p)==t;
        [self resetDrag];
        if (apply) {
            // Let the app finish its native move before writing the new bounds.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                if ([win isEqual:focusedWindow()] && !(NSEvent.pressedMouseButtons & 1))
                    [self place:win tile:t screen:screen original:original];
            });
        }
        return;
    }
    if (!dragged) {
        dragged=focusedWindow() ?: NSNull.null;
        if (dragged==NSNull.null) return;
        startFrame=windowFrame(dragged);
        if (!NSPointInRect(down,startFrame)) dragged=NSNull.null;
    }
    if (dragged==NSNull.null) return;
    if (!moving) {
        if (hypot(p.x-down.x,p.y-down.y)<6) return;
        NSRect current=windowFrame(dragged);
        if (!NSEqualSizes(current.size,startFrame.size)) { dragged=NSNull.null; return; }
        if (hypot(current.origin.x-startFrame.origin.x,current.origin.y-startFrame.origin.y)<3) return;
        moving=YES;
    }
    NSScreen *s=nil;
    for (NSScreen *display in NSScreen.screens)
        if (NSPointInRect(p,display.frame)) { s=display; break; }
    Tile t=s ? edgeTile(s.frame,p) : NoTile;
    if (t==candidate && s==destination) return;
    destination=s;
    candidate=t;
    if (candidate==NoTile) [preview orderOut:nil];
    else [self showPreview];
}
- (void)selectTile:(NSMenuItem *)item { [self performTile:item.tag fromKey:NO]; }
- (void)toggle:(NSMenuItem *)item {
    [NSUserDefaults.standardUserDefaults setBool:item.state==NSControlStateValueOn forKey:item.representedObject];
    [self configure];
}
- (void)addItemsToMenu:(NSMenu *)menu {
    NSMenuItem *parent=[menu addItemWithTitle:@"画面分割" action:nil keyEquivalent:@""];
    NSMenu *sub=[[NSMenu alloc] initWithTitle:parent.title];
    parent.submenu=sub;
    NSArray *titles=@[@"左半分",@"右半分",@"上半分",@"下半分",@"左上",@"右上",@"左下",@"右下",@"最大化",@"元の位置とサイズに戻す"];
    NSArray *labels=@[@"←",@"→",@"↑",@"↓",@"U",@"I",@"J",@"K",@"↩",@"⌫"];
    for (Tile i=0;i<TileCount;i++) {
        if (i==TopLeft || i==FillScreen) [sub addItem:NSMenuItem.separatorItem];
        NSString *title=titles[i];
        if (hotKeys[i]) title=[title stringByAppendingFormat:@"　⌃⌥%@",labels[i]];
        NSMenuItem *row=[sub addItemWithTitle:title action:@selector(selectTile:) keyEquivalent:@""];
        row.target=self;
        row.tag=i;
    }
    [sub addItem:NSMenuItem.separatorItem];
    [sub addItemWithTitle:@"ディスプレイへ移動" action:nil keyEquivalent:@""];
    NSArray *screens=NSScreen.screens;
    if (screens.count<2) [sub addItemWithTitle:@"ほかの画面がありません" action:nil keyEquivalent:@""];
    else {
        NSMutableArray *arrows=[NSMutableArray array];
        for (int i=0;i<4;i++) if (hotKeys[TileCount+i]) [arrows addObject:labels[i]];
        if (arrows.count) [sub addItemWithTitle:[@"方向を指定　⌃⌥⇧ " stringByAppendingString:
            [arrows componentsJoinedByString:@" "]] action:nil keyEquivalent:@""];
        for (NSScreen *s in screens) {
            NSString *name=[NSString stringWithFormat:@"%lu. %@",(unsigned long)[screens indexOfObject:s]+1,s.localizedName];
            NSMenuItem *row=[sub addItemWithTitle:name action:@selector(selectDisplay:) keyEquivalent:@""];
            row.target=self;
            row.representedObject=s.deviceDescription[@"NSScreenNumber"];
        }
    }
    [sub addItem:NSMenuItem.separatorItem];
    for (NSString *key in @[noDrag,noKeys]) {
        NSString *label=[key isEqual:noDrag] ? @"画面端へドラッグして配置" : @"キーボードショートカット";
        NSMenuItem *row=[sub addItemWithTitle:label action:@selector(toggle:) keyEquivalent:@""];
        row.target=self;
        row.representedObject=key;
        row.state=![NSUserDefaults.standardUserDefaults boolForKey:key];
    }
}
@end
