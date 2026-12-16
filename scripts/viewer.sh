#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Agent Fuel Viewer.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string io.brandgentic.agent-fuel-viewer "$plist"
plutil -replace CFBundleDisplayName -string "Agent Fuel Viewer" "$plist"
plutil -replace CFBundleName -string "Agent Fuel Viewer" "$plist"
plutil -replace CFBundleExecutable -string AgentFuelViewer "$plist"
cp face.js "$app/Contents/Resources/"
for arch in arm64 x86_64; do
  FUEL_ARCH="$arch" scripts/swiftc.sh -O -D VIEWER Reader.swift Services.swift Sync.swift CloudReader.swift Drawing.swift main.swift -o ".build/Viewer-$arch"
done
toolchain=/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin
"$toolchain/lipo" -create .build/Viewer-arm64 .build/Viewer-x86_64 -output "$app/Contents/MacOS/AgentFuelViewer"
codesign --force --sign - "$app"
codesign --verify --strict --all-architectures "$app"
ditto -c -k --keepParent "$app" ".build/Agent Fuel Viewer.zip"
