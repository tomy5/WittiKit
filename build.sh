#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build/WittiKit.app/Contents/MacOS
mkdir -p build/WittiKit.iconset build/WittiKit.app/Contents/Resources
clang -Wall -fobjc-arc tools/icons.m -framework Cocoa -o build/icons
build/icons
iconutil -c icns build/WittiKit.iconset -o build/WittiKit.app/Contents/Resources/WittiKit.icns
clang -Wall tests/tap.c -o build/test
build/test
clang -Wall -fobjc-arc tests/autoquit.m -framework Cocoa -framework ApplicationServices -o build/quitTest
build/quitTest
clang -Wall tests/layout.m -framework Cocoa -o build/layout
build/layout
clang -Wall -fobjc-arc tests/menu.m src/windows/WindowTiles.m -framework Cocoa -framework Carbon -framework QuartzCore -framework ApplicationServices -o build/menuTest
build/menuTest
clang -Wall -fobjc-arc tests/screenshot.m -framework Cocoa -framework Carbon -o build/screenshotTest
build/screenshotTest
cp resources/Info.plist build/WittiKit.app/Contents/
clang -Wall -O2 -fobjc-arc -mmacosx-version-min=13.0 src/main.m src/autoquit/AutoQuit.m src/windows/WindowTiles.m src/screenshot/Screenshot.m -framework Carbon -framework QuartzCore -framework Cocoa -framework ApplicationServices -framework ServiceManagement -o build/WittiKit.app/Contents/MacOS/WittiKit
codesign --force --sign - build/WittiKit.app
codesign --verify --strict build/WittiKit.app
