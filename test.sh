#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swiftc -swift-version 5 -module-cache-path build/cache -import-objc-header Sources/Hardware.h \
    Sources/Monitor.swift Sources/Language.swift Tests/main.swift build/Hardware.o build/Report.o -framework IOKit -o build/Tests
build/Tests
