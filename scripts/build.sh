#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=".build/Codex Fuel.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res"
cp Info.plist "$app/Contents/"
cp face.js providers.py "$res/"
if [[ ! -f .build/terminal/pyte/__init__.py || ! -f .build/terminal/wcwidth/__init__.py ]]; then
    "$HOME/.local/bin/uv" pip install --no-config --target .build/terminal --python /usr/bin/python3 'pyte==0.8.2' 'wcwidth==0.2.13'
fi
for package in pyte wcwidth pyte-0.8.2.dist-info wcwidth-0.2.13.dist-info; do
    ditto ".build/terminal/$package" "$res/$package"
done
{
    echo '// Variables used by Scriptable.'
    echo '// icon-color: green; icon-glyph: gas-pump;'
    echo '// Agent Fuel · personal widget v1'
    cat face.js iphone.js
} > "$res/Agent Fuel.js"
scripts/swiftc.sh -O Reader.swift Services.swift Sync.swift Drawing.swift Preview.swift main.swift -o "$app/Contents/MacOS/CodexFuel"
/usr/bin/codesign --force --sign - "$app"
/usr/bin/codesign --verify --strict "$app"
