#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build.sh
scripts/swiftc.sh Reader.swift Services.swift Sync.swift CloudReader.swift tests/main.swift -o .build/tests
.build/tests
PYTHONPATH="$PWD/.build/terminal:$PWD" /usr/bin/python3 -B tests/providers_test.py
node tests/face.cjs
".build/Codex Fuel.app/Contents/MacOS/CodexFuel" --sample-preview .build/sample-previews
scripts/viewer.sh
