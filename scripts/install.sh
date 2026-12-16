#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$HOME/Applications/Codex Fuel.app"
id=io.brandgentic.codex-fuel
agent="$HOME/Library/LaunchAgents/$id.plist"
domain="gui/$(id -u)"
if [[ -e "$app" && "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$id" ]]; then
    echo "A different app already uses that name." >&2
    exit 1
fi
if [[ -e "$agent" && "$(/usr/bin/plutil -extract ProgramArguments.0 raw "$agent")" != "$app/Contents/MacOS/CodexFuel" ]]; then
    echo "An existing login job uses that name." >&2
    exit 1
fi
scripts/verify.sh --quick
mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
/usr/bin/python3 - "$id" "$app" "$agent" <<'PY'
import sys,plistlib
_,job,app,agent=sys.argv
with open(agent,"wb") as h:
    plistlib.dump(dict(Label=job,ProgramArguments=[app+"/Contents/MacOS/CodexFuel"],
        RunAtLoad=True, LimitLoadToSessionType="Aqua",ProcessType="Interactive"),h)
PY
plutil -lint "$agent"
if launchctl print "$domain/$id" >/dev/null 2>&1; then
    launchctl bootout "$domain/$id"
fi
ditto ".build/Codex Fuel.app" "$app"
codesign --verify --strict "$app"
launchctl bootstrap "$domain" "$agent"
sleep 5
launchctl print "$domain/$id" | grep -E '^\s*(state =|pid =|last exit code =)'
pgrep -x CodexFuel
