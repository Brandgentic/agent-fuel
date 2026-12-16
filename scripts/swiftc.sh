#!/bin/bash
set -eu
dev=/Applications/Xcode.app/Contents/Developer
exec "$dev/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc" -swift-version 5 -target "${FUEL_ARCH:-arm64}-apple-macos14.0" -sdk "$dev/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk" "$@"
