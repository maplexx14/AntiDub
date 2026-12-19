<p align="center">
  <img src="Resources/AppIcon-1024.png" width="160" alt="AntiDub">
</p>

<h1 align="center">AntiDub</h1>

<p align="center">A lightweight macOS menu-bar app that removes accidental double key presses caused by keyboard chatter.</p>

<p align="center">
  <a href="https://github.com/maplexx14/AntiDub/releases/latest"><img src="https://img.shields.io/github/v/release/maplexx14/AntiDub" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/maplexx14/AntiDub" alt="License"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue" alt="macOS 13+">
  <a href="https://github.com/maplexx14/AntiDub/actions/workflows/ci.yml"><img src="https://github.com/maplexx14/AntiDub/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
</p>

## Features

- Suppresses a repeated `keyDown` together with its matching `keyUp`, leaving the first normal press untouched.
- Uses a dedicated suppression window for the Space key, set to 80 ms by default.
- Uses a 35 ms default window for regular keys.
- Handles chatter both after key release and while a key is still logically held down.
- Preserves normal macOS `autorepeat` behavior.
- Lets you adjust both thresholds from 15 ms to 120 ms in the menu.
- Shows observed and suppressed event counters.
- Supports launch at login through `SMAppService`.
- Ships as a universal binary for Intel and Apple Silicon.

## Installation

1. Download the latest `AntiDub-*-macOS-universal.zip` from [Releases](https://github.com/maplexx14/AntiDub/releases/latest).
2. Unzip the archive and move `AntiDub.app` to `/Applications`.
3. Open the app. If Gatekeeper warns about an unidentified developer, right-click the app and choose **Open**.
4. Grant access in `System Settings` → `Privacy & Security` → `Accessibility`.

If macOS still refuses to open the app, remove the quarantine attribute:

```sh
xattr -dr com.apple.quarantine /Applications/AntiDub.app
```

The app is ad-hoc signed and not notarized by Apple, so a Gatekeeper warning on first launch is expected.

## Usage

After launch, the AntiDub logo appears in the menu bar:

- normal icon — filtering is active;
- icon with `!` — Accessibility permission is missing;
- icon with `–` — filtering is paused manually.

The menu lets you:

- enable or pause the filter;
- adjust the regular-key and Space-key thresholds;
- reset statistics;
- enable or disable launch at login;
- quit the app.

## How It Works

AntiDub creates an active `CGEventTap` and listens only to `keyDown` and `keyUp` events.

- Each key has its own logical pressed state.
- The first key press passes without delay.
- A repeated `keyDown` inside the selected window is suppressed together with its matching `keyUp`.
- While a key is still logically held down, an extra non-autorepeat `keyDown` is always suppressed.
- macOS autorepeat events carry the `keyboardEventAutorepeat` flag and are always allowed through.

AntiDub does not record typed text or store key contents. It uses only numeric key codes and timing intervals.

## Build From Source

Requirements: macOS 13+ and Xcode Command Line Tools.

```sh
./scripts/build.sh
open AntiDub.app
```

The script builds a universal `x86_64 + arm64` binary and ad-hoc signs the app bundle. To build only for the current architecture:

```sh
ARCHS="$(uname -m)" ./scripts/build.sh
```

Create a release archive and checksum:

```sh
./scripts/package-release.sh
```

## Tests

```sh
./scripts/run-tests.sh
```

The tests cover normal key presses, chatter after release, chatter while held, the separate Space-key threshold, `autorepeat`, per-key independence, and statistics.

## Limitations

This is a software filter, not a keyboard repair. It helps with rapid repeated key presses but cannot fix missed or mechanically stuck keys. Very old keyboards may require a larger suppression window.

## License

Licensed under the [MIT License](LICENSE).
