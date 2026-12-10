# Changelog

All notable changes to this project. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versioning: [SemVer](https://semver.org/).

## [0.1.0] — 2026-12-10

First source release. The pad keeps its assignments in flash so the app can be closed
after programming.

### Added

- **SwiftUI app** for programming keystrokes, media and mouse actions, with macOS shortcut presets.
- **Show control IDs** displays the six key numbers and all three knob control numbers.
- **Learn** captures a single action, including Mute, Volume Down and Volume Up from the tested knob.
- **Python CLI** previews HID frames and writes keyboard, media, mouse and backlight settings with `--apply`.
- Both implementations check shared golden frames against the [documented USB protocol](docs/protocol.md).

### Known limits

- The config channel is **write-only** (`MI_01` has no IN endpoint), so the app shows what it
  last wrote; it cannot read assignments back out of the pad.
- `F13`–`F24` are dropped by the firmware; only the boot keyboard range works.
- Modifier usages (`0xE0`–`0xE7`) in a key slot are ignored; a modifier needs a carrier key.
- Layer numbering on the wire is not proven; the tools default to the value that works.
- Persistence of newly programmed knob assignments remains unverified on hardware.

[0.1.0]: https://github.com/dabeljo/macropad-studio/tree/v0.1.0
