#import "../src/screenshot/Screenshot.m"
#include <assert.h>
// Exercise cancellation and both actions without touching the user's clipboard.
@interface CancelMenu : NSMenu
@end
@implementation CancelMenu
- (BOOL)popUpMenuPositioningItem:(NSMenuItem *)item atLocation:(NSPoint)p inView:(NSView *)view {
    return NO;
}
@end
@interface TestScreenshot : Screenshot
@property NSInteger openings;
@property NSInteger captures;
@property(strong) NSNumber *lastDisplay;
@end
@implementation TestScreenshot
- (NSMenu *)choicesFor:(NSScreen *)screen {
    self.openings++;
    return [CancelMenu new];
}
- (void)capture:(NSNumber *)display {
    self.captures++;
    self.lastDisplay=display;
}
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSArray *screens=@[@987,@123];
        NSArray *region=@[@"-c",@"-i",@"-s"];
        NSArray *first=@[@"-c",@"-D1"];
        NSArray *second=@[@"-c",@"-D2"];
        assert([captureArguments(nil,screens) isEqual:region]);
        assert([captureArguments(@987,screens) isEqual:first]);
        assert([captureArguments(@123,screens) isEqual:second]);
        assert(!captureArguments(@123,@[@987]));
        Screenshot *shot=[Screenshot new];
        NSMenu *root=[NSMenu new];
        [shot addItemsToMenu:root];
        NSMenu *submenu=root.itemArray.firstObject.submenu;
        assert([submenu itemWithTitle:@"⌃⌥S で開く"]);
        assert(![submenu itemWithTitle:@"⌘⇧S で開く"]);
        NSScreen *screen=NSScreen.screens.firstObject;
        if (screen) {
            NSMenu *menu=[shot choicesFor:screen];
            assert([menu itemAtIndex:2].representedObject==nil);
            assert([[menu itemAtIndex:3].representedObject isEqual:screen.deviceDescription[@"NSScreenNumber"]]);
        }
        TestScreenshot *test=[TestScreenshot new];
        [test showChoices];
        [test showChoices];
        assert(test.openings==2 && test.captures==0);
        NSMenuItem *action=[NSMenuItem new];
        [test choose:action];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.35]];
        assert(test.captures==1 && !test.lastDisplay);
        action.representedObject=@987;
        [test choose:action];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.35]];
        assert(test.captures==2 && [test.lastDisplay isEqual:@987]);
        puts("Screenshot menu, cancellation and clipboard argument tests passed");
    }
}
