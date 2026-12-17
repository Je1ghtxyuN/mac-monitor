#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swiftc -target arm64-apple-macos13.0 -swift-version 5 -module-cache-path build/cache -import-objc-header Sources/Hardware.h \
    Sources/Monitor.swift Sources/Language.swift Sources/Device.swift Sources/Sampling.swift Tests/main.swift build/Hardware.o build/Report.o -framework IOKit -o build/Tests
build/Tests
