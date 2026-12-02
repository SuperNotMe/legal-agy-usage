<div align="center">

<img src="docs/icon.png" alt="Agy Usage icon" width="128" height="128" />

# Agy Usage

**Native macOS menu bar & live Dock icon app for Antigravity CLI (`agy`) quota.**

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111111?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white)
![Zero Dependencies](https://img.shields.io/badge/dependencies-0-2563EB?style=flat-square)

English · [简体中文](README.zh-CN.md)

</div>

Agy Usage keeps your remaining Antigravity CLI (`agy`) quota visible in the macOS menu bar and as a live Dock icon. It stays strictly within the official CLI boundary by running `agy -p "/usage"` locally—with zero third-party dependencies, zero hooks, and zero credential access.

> [!NOTE]
> **Why `legal-agy-usage`?**
> The app never reads login tokens, Keychain items, browser cookies, or internal state databases, and makes no direct network requests of its own. All quota data comes from invoking your locally authenticated `agy` binary. The only file written to disk is a local snapshot cache at `~/Library/Application Support/agy-usage/quota.json` for instant display on launch.

## Features

### Menu Bar

- **Compact status item**: Displays a monochrome Gemini icon alongside the floor-rounded remaining percentage (`—` when no data is available).
- **Selectable primary window**: Tracks `gemini-5h` by default and can be switched to any percentage-based Gemini bucket from the panel. Automatically falls back to the lowest remaining Gemini bucket if the selected one is absent.
- **Instant toggle**: Left-click to open or close the quota panel.

### Live Dock Icon

- **Dynamic 3D tile**: CoreGraphics-rendered rounded glass tile updated in real time with the Gemini badge, window label (`5 Hour`, `Day`, `Week`, `Month`), and large monospaced percentage.
- **14-segment primary bar**: Recessed unlit grooves and glossy lit segments with threshold colors:
  - `> 20%` — Black
  - `11%–20%` — Amber (`#E58506`)
  - `0%–10%` — Red (`#DC2626`)
- **Companion bars**: Up to two slim bars beneath the primary gauge—the lowest remaining secondary Gemini window, plus the lowest `Claude / GPT` (`3p`) window when third-party quotas are enabled.
- **Context menu**: Right-click the Dock icon to toggle the panel, refresh immediately, switch display locations, toggle `Claude / GPT`, or change the refresh interval.

### Floating Quota Panel

- **Light glass styling**: Borderless `320 pt` floating `NSPanel` using native Liquid Glass (`.glassEffect`) on macOS 26+ and `.regularMaterial` on macOS 14–15, paired with a jelly spring open animation and smooth fade-out close.
- **Detailed breakdown**: Grouped `Gemini` and optional `Claude / GPT` cards showing two-decimal remaining percentages, slim progress bars, and live reset countdowns.
- **Pin primary metric**: Click the eye button on any Gemini percentage row to promote it to the menu bar and primary Dock gauge.
- **Overlay settings dropdown**: Toggle display locations, third-party visibility, and refresh intervals (`5`, `15`, `30`, `60` min) without resizing the panel.

### Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘R` | Refresh quota now |
| `⌘Q` | Quit Agy Usage |
| `Esc` | Close the quota panel |

## Quick Start

### Requirements

- **Runtime**: macOS 14.0 or later.
- **Build toolchain**: Swift 6.0 via Xcode Command Line Tools (full Xcode is not required). Building from source requires a toolchain with the macOS 26 SDK because the panel references `#available(macOS 26, *)` and `.glassEffect`.
- **CLI dependency**: Antigravity CLI (`agy`) installed and signed in. Agy Usage searches `/opt/homebrew/bin`, `/usr/local/bin`, `~/.local/bin`, and `PATH`.

### Build

```sh
scripts/build-app.sh
```

This compiles the release binary, self-exports `AppIcon.icns` from the same CoreGraphics renderer used for the live Dock icon, packages `build/AgyUsage.app`, and applies an ad-hoc signature (`codesign --force --sign -`)—no Apple Developer certificate required.

### Install & Launch

```sh
cp -R build/AgyUsage.app /Applications/
open /Applications/AgyUsage.app
```

## Configuration

Display surfaces and polling intervals can be changed from the panel's `...` dropdown or the Dock icon's right-click menu. At least one of **Menu Bar** or **Dock** always stays enabled.

| Setting | `UserDefaults` Key | Default | Values & Behavior |
| --- | --- | --- | --- |
| Show in Menu Bar | `showInMenuBar` | `true` | Disabled in UI when Dock display is off |
| Show in Dock | `showInDock` | `true` | Disabled in UI when Menu Bar display is off |
| Show Claude / GPT | `showThirdParty` | `false` | Shows `3p` group in panel and second companion bar in Dock |
| Refresh Interval | `refreshIntervalMinutes` | `5` | `5`, `15`, `30`, or `60` minutes (invalid values fall back to `5`) |
| Primary Metric | `menuBarBucket` | `"gemini-5h"` | Any Gemini percentage bucket ID |

> [!TIP]
> All five keys are observed via KVO at runtime, so `defaults write io.github.supernotme.agy-usage <key> <value>` takes effect immediately without restarting the app. If both `showInMenuBar` and `showInDock` are externally set to `false`, the app automatically restores `showInMenuBar = true`.

## How It Works

1. **CLI invocation**: Runs `agy -p /usage --output-format json --print-timeout 20s` with null stdin, a 25-second watchdog timeout, and single-process concurrency control. Sets `AGY_USAGE_REFRESHING=1` in the child environment so custom hooks can skip recursion.
2. **Parsing**: Reads `command.data.groups[].buckets`, drops `disabled` entries, groups by ID prefix (`gemini` → `Gemini`, `3p` → `Claude / GPT`), and treats missing or elapsed `reset_time` values as unused (`100%`).
3. **Timers & wake handling**: Maintains a polling timer on your configured interval and a 60-second display tick to keep countdowns and relative timestamps fresh. Automatically refreshes on wake from sleep if the cached snapshot is stale.
4. **Resilience & logging**: When a refresh fails while cached data exists, the last snapshot stays visible and the error is shown alongside the timestamp in the footer status pill. Detailed failure logs go to Apple's unified log (`subsystem: io.github.supernotme.agy-usage`, `category: AgyCLI`).

## Development

### Run Tests

```sh
swift test
```

The test suite uses Swift Testing (`Tests/AgyUsageTests/QuotaTests.swift`) and covers JSON parsing, grouping and sorting, percentage truncation, countdown formatting, cache round-trips, `agy` binary discovery, refresh interval validation, display-location guards, and Dock segment rendering logic.

### Export App Icons

```sh
swift run AgyUsage --render-app-icon /tmp/AppIcon.iconset
```

Generates the 10-size `.iconset` PNGs (`16`–`512 pt` at `1x` and `2x`) directly from `DockIconRenderer`.
