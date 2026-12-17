#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="build/Mac Monitor.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/cache
swift -module-cache-path build/cache Tools/Icon.swift
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
export MACOSX_DEPLOYMENT_TARGET=15.0
for name in Hardware Report; do clang -Wall -O2 -c "Sources/$name.c" -o "build/$name.o"; done
swiftc -O -whole-module-optimization -swift-version 5 -module-cache-path build/cache -import-objc-header Sources/Hardware.h Sources/*.swift build/Hardware.o build/Report.o -framework IOKit -o "$app/Contents/MacOS/MacMonitor"
cp Info.plist "$app/Contents/"
codesign --force --sign - "$app"
