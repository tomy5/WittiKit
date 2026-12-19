#import "Screenshot.h"
#import <Carbon/Carbon.h>

static NSString *const disabledKey = @"disableScreenshotKey";
static const OSType signature = 'WtSc';

@interface Screenshot ()
- (void)showChoices;
@end

static OSStatus screenshotKey(EventHandlerCallRef next, EventRef event, void *context) {
    EventHotKeyID key;
    if (GetEventParameter(event,kEventParamDirectObject,typeEventHotKeyID,NULL,sizeof(key),NULL,&key)
        || key.signature!=signature || key.id!=1) return eventNotHandledErr;
    Screenshot *controller=(__bridge Screenshot *)context;
    dispatch_async(dispatch_get_main_queue(), ^{ [controller showChoices]; });
    return noErr;
}

// screencapture uses one-based screen numbers. Resolve the saved display ID
// again after the menu closes, in case the display list has changed.
static NSArray<NSString *> *captureArguments(NSNumber *display, NSArray<NSNumber *> *ids) {
    if (!display) return @[@"-c", @"-i", @"-s"];
    NSUInteger index=[ids indexOfObject:display];
    if (index==NSNotFound) return nil;
    return @[@"-c", [NSString stringWithFormat:@"-D%lu",(unsigned long)index+1]];
}

@implementation Screenshot {
    EventHotKeyRef hotKey;
    EventHandlerRef handler;
    BOOL busy;
}
- (void)dealloc {
    if (hotKey) UnregisterEventHotKey(hotKey);
    if (handler) RemoveEventHandler(handler);
}
- (void)configure {
    if (hotKey) { UnregisterEventHotKey(hotKey); hotKey=NULL; }
    NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
    if (handler && ![prefs boolForKey:disabledKey]) {
        EventHotKeyID key={signature,1};
        OSStatus result=RegisterEventHotKey(kVK_ANSI_S,controlKey|optionKey,key,GetApplicationEventTarget(),0,&hotKey);
        if (result!=noErr) hotKey=NULL;
    }
    [prefs setBool:hotKey!=NULL forKey:@"screenshotKeyRegistered"];
}
- (void)start {
    EventTypeSpec event={kEventClassKeyboard,kEventHotKeyPressed};
    InstallApplicationEventHandler(screenshotKey,1,&event,(__bridge void *)self,&handler);
    [self configure];
}
- (void)toggle:(NSMenuItem *)item {
    [NSUserDefaults.standardUserDefaults setBool:hotKey!=NULL forKey:disabledKey];
    [self configure];
}
- (void)addItemsToMenu:(NSMenu *)menu {
    NSMenuItem *parent=[menu addItemWithTitle:@"スクリーンショット" action:nil keyEquivalent:@""];
    NSMenu *sub=[NSMenu new];
    parent.submenu=sub;
    NSMenuItem *choose=[sub addItemWithTitle:@"撮影方法を選ぶ…" action:@selector(openChoices:) keyEquivalent:@""];
    choose.target=self;
    [sub addItem:NSMenuItem.separatorItem];
    NSMenuItem *toggle=[sub addItemWithTitle:@"⌃⌥S で開く" action:@selector(toggle:) keyEquivalent:@""];
    toggle.target=self;
    toggle.state=hotKey ? NSControlStateValueOn : NSControlStateValueOff;
    if (!hotKey && ![NSUserDefaults.standardUserDefaults boolForKey:disabledKey])
        [sub addItemWithTitle:@"⌃⌥S を登録できませんでした" action:nil keyEquivalent:@""];
}
- (void)openChoices:(id)sender {
    dispatch_async(dispatch_get_main_queue(), ^{ [self showChoices]; });
}
- (NSMenu *)choicesFor:(NSScreen *)screen {
    NSMenu *menu=[NSMenu new];
    [menu addItemWithTitle:@"撮影してクリップボードにコピー" action:nil keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *region=[menu addItemWithTitle:@"範囲選択" action:@selector(choose:) keyEquivalent:@"1"];
    region.image=[NSImage imageWithSystemSymbolName:@"selection.pin.in.out" accessibilityDescription:nil];
    NSString *title=@"画面全体";
    if (NSScreen.screens.count>1) title=[title stringByAppendingFormat:@"（%@）",screen.localizedName];
    NSMenuItem *full=[menu addItemWithTitle:title action:@selector(choose:) keyEquivalent:@"2"];
    full.image=[NSImage imageWithSystemSymbolName:@"display" accessibilityDescription:nil];
    full.representedObject=screen.deviceDescription[@"NSScreenNumber"];
    for (NSMenuItem *item in @[region,full]) {
        item.target=self;
        item.keyEquivalentModifierMask=0;
    }
    return menu;
}
- (void)showChoices {
    if (busy) return;
    NSPoint p=NSEvent.mouseLocation;
    NSScreen *screen=NSScreen.mainScreen;
    for (NSScreen *s in NSScreen.screens)
        if (NSPointInRect(p,s.frame)) { screen=s; break; }
    if (!screen) return;
    busy=YES;
    NSMenu *menu=[self choicesFor:screen];
    if (![menu popUpMenuPositioningItem:nil atLocation:p inView:nil]) busy=NO;
}
- (void)choose:(NSMenuItem *)item {
    NSNumber *display=item.representedObject;
    // Let the popup disappear before capturing. Do not block other utilities.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        [self capture:display];
    });
}
- (void)capture:(NSNumber *)display {
    NSMutableArray *ids=[NSMutableArray array];
    for (NSScreen *screen in NSScreen.screens)
        [ids addObject:screen.deviceDescription[@"NSScreenNumber"]];
    NSArray *arguments=captureArguments(display,ids);
    if (!arguments) { busy=NO; NSBeep(); return; }
    if (!CGPreflightScreenCaptureAccess() && !CGRequestScreenCaptureAccess()) {
        busy=NO;
        NSAlert *alert=[NSAlert new];
        alert.messageText=@"画面収録の許可が必要です";
        alert.informativeText=@"システム設定の「プライバシーとセキュリティ」でWittiKitの画面収録を許可し、必要に応じて再起動してください。";
        [alert addButtonWithTitle:@"システム設定を開く"];
        [alert addButtonWithTitle:@"キャンセル"];
        if ([alert runModal]==NSAlertFirstButtonReturn)
            [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"]];
        return;
    }
    NSTask *task=[NSTask new];
    task.executableURL=[NSURL fileURLWithPath:@"/usr/sbin/screencapture"];
    task.arguments=arguments;
    task.terminationHandler=^(NSTask *finished) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->busy=NO;
            // Esc also returns a nonzero exit code during interactive selection.
            if (display && finished.terminationStatus!=0) NSBeep();
        });
    };
    NSError *error=nil;
    if (![task launchAndReturnError:&error]) {
        busy=NO;
        [[NSAlert alertWithError:error] runModal];
    }
}
@end
