#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/Fixture.app/Contents/MacOS
cp tests/Fixture.plist build/Fixture.app/Contents/Info.plist
clang -fobjc-arc tests/Fixture.m -framework Cocoa -o build/Fixture.app/Contents/MacOS/Fixture
codesign -s - -f build/Fixture.app
clang -Wall -fobjc-arc tests/autoquit.m -framework Cocoa -framework ApplicationServices -o build/quitTest
build/quitTest "$PWD/build/Fixture.app" "$@"
