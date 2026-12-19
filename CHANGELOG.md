# Changelog

All notable changes to AntiDub are documented in this file.

## [1.0.0] - 2026-12-19

### Added

- macOS menu-bar app with a keyboard chatter filter built on `CGEventTap`.
- Dedicated suppression window for the Space key.
- Protection against repeated `keyDown` events while a key is logically held down.
- Menu controls for regular-key and Space-key thresholds.
- Observed and suppressed event statistics.
- Launch at login through `SMAppService`.
- Universal build for Intel and Apple Silicon.
- Custom application icon and menu-bar logo.
- Unit tests for the debounce filter.
- GitHub Actions workflows for CI and release publishing.
