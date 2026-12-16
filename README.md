# Agent Fuel

Agent Fuel displays remaining AI usage allowances and reset times on a Mac desktop and an iPhone Home Screen. One Mac collects usage. Other Macs can run the read-only viewer, and the iPhone uses Scriptable. All three use the same gauge layout.

## Reading the gauges

Each gauge starts full and drains clockwise. Green means more than 50% remains, yellow means 26–50%, orange means 11–25%, and red means 10% or less. A dash means the provider has no current reading for that window. Zero means the allowance is exhausted.

The full view separates Codex, Claude, model-specific Claude limits when available, and Antigravity Gemini. The smaller layouts summarize the primary allowances. Antigravity’s separate Claude/GPT allowance is hidden. Daily token counts cover local Codex and Claude activity on the collector Mac, including cached tokens. The large widget splits them into **Cached** (input read from cache) and **Uncached** (all other input, cache writes, and generated output). The **Total** column includes both. Counts reset at local midnight. Each figure is rounded independently. A provider’s quota can include activity from other devices.

## Build and verify

Use an Apple silicon Mac with macOS 14 or newer, Xcode in /Applications, Node.js, the system Python 3, and uv in ~/.local/bin. Run from the checkout root.

```sh
scripts/verify.sh --quick
```

The check builds the collector, runs the Swift, Python and JavaScript tests, and packages the universal Mac viewer. It fetches pinned pyte and wcwidth dependencies on the first build. It uses sample data for previews in `.build/sample-previews/`. You can run the checks without signing in to any AI provider.

## Contributing

Fork this repository, create a branch, and open a pull request with a short description of your changes. Include a regression test for any bug fix and run `scripts/verify.sh --quick` before submitting.

For visual changes, share only the sample previews. Keep personal screenshots, provider responses, credentials, logs, and synced data files out of commits, pull requests and issues. The separate `--preview` option reads live data and is for private use only.

## Set up the collector Mac

Use one collector per iCloud account. The collector looks for Codex sessions in ~/.codex/sessions, Claude transcripts in ~/.claude/projects, and signed-in Claude and Antigravity command-line tools in ~/.local/bin. The Claude usage check runs from ~/Projects. The widget reads local Codex records every minute and requests Claude and Antigravity quota information about every ten minutes while the collector is awake.

```sh
scripts/install.sh
```

The installer runs verification, installs the collector as ~/Applications/Codex Fuel.app, and registers the login job io.brandgentic.codex-fuel. The menu bar controls refresh, visibility, and panel position. The older application filename is retained for upgrades.

## Set up the iPhone

1. Open Scriptable with iCloud Drive enabled on the same Apple Account as the collector.
2. Wait for Agent Fuel to appear in Scriptable, then run it to preview the gauges.
3. Add a large Scriptable widget to the Home Screen. Edit the widget, select Agent Fuel for Script, and leave Parameter blank.

The collector writes Agent Fuel.js and Agent Fuel Data.json to Scriptable’s iCloud folder. The data file contains numeric usage totals, quota windows, timestamps, and status information. Prompts, transcripts and account credentials stay off this sync path. iOS controls widget refresh timing.

## Set up another Mac

Unzip .build/Agent Fuel Viewer.zip and open Agent Fuel Viewer on a Mac running macOS 14 or newer with the same iCloud Drive account. The viewer supports Apple silicon and Intel. It reads the synced JSON and runs the bundled renderer. If the file is missing, use the viewer menu to select Agent Fuel Data.json from iCloud Drive → Scriptable. The builds are ad hoc signed for personal use.

## Source map

| Files | Purpose |
| --- | --- |
| Reader.swift, Services.swift, providers.py | Local usage and provider quota collection |
| Sync.swift, CloudReader.swift | iCloud snapshot delivery and read-only access |
| face.js, Drawing.swift, iphone.js | Shared layout and platform rendering |
| main.swift, Preview.swift, Info.plist | Desktop app, viewer and preview generation |
| scripts/, tests/ | Build, installation and regression checks |
