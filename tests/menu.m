#import "../src/windows/WindowTiles.h"
#import "../src/windows/Layout.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        WindowTiles *tiles = [WindowTiles new];
        NSMenu *menu = [NSMenu new];
        [tiles addItemsToMenu:menu];
        NSMenu *layout = menu.itemArray.firstObject.submenu;
        NSInteger count = 0;
        for (NSMenuItem *item in layout.itemArray) {
            if (item.action == NSSelectorFromString(@"selectTile:")) {
                assert(item.tag == count);
                count++;
            }
        }
        assert(count == TileCount);
        assert([layout itemWithTitle:@"ディスプレイへ移動"]);
        puts("Menu tests passed");
    }
}
