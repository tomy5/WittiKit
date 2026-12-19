#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build/WitchKit.app/Contents/MacOS
mkdir -p build/WitchKit.iconset build/WitchKit.app/Contents/Resources
clang -Wall -fobjc-arc icons.m -framework Cocoa -o build/icons
build/icons
iconutil -c icns build/WitchKit.iconset -o build/WitchKit.app/Contents/Resources/WitchKit.icns
clang -Wall test.c -o build/test
build/test
clang -Wall -fobjc-arc AutoQuitTest.m -framework Cocoa -framework ApplicationServices -o build/quitTest
build/quitTest
clang -Wall tests/layout.m -framework Cocoa -o build/layout
build/layout
clang -Wall -fobjc-arc tests/menu.m WindowTiles.m -framework Cocoa -framework Carbon -framework QuartzCore -framework ApplicationServices -o build/menuTest
build/menuTest
cp Info.plist build/WitchKit.app/Contents/
clang -Wall -O2 -fobjc-arc -mmacosx-version-min=13.0 main.m AutoQuit.m WindowTiles.m -framework Carbon -framework QuartzCore -framework Cocoa -framework ApplicationServices -framework ServiceManagement -o build/WitchKit.app/Contents/MacOS/WitchKit
codesign --force --sign - build/WitchKit.app
codesign --verify --strict build/WitchKit.app
