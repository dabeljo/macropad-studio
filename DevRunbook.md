# MacroPad Studio development runbook

Use an Apple Silicon Mac with macOS 15 or later, Swift 6, and the standard Apple
Silicon Homebrew installation. The Python CLI requires Python 3.11 or later and
`uv`. Both implementations use libusb.

## Setup

Run commands from the repository root.

```bash
brew install libusb uv
uv sync
```

## Build and run

```bash
./app/make-app.sh
open "./app/dist/MacroPad Studio.app"
uv run macropad --help
```

Verify that the app opens. To exercise Learn on a connected pad, grant Input
Monitoring as described in the [README](README.md#granting-input-monitoring).

## Tests

```bash
(cd app && swift test)
uv run pytest -q
```

The default test run leaves the pad's flash alone. To test a write on a spare pad,
run `(cd app && MACROPAD_LIVE=1 swift test --filter LiveDeviceTests)`. This
overwrites key 1 with Ctrl+C.

Run these checks locally. The repository has GitHub Actions disabled.
