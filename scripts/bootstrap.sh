#!/usr/bin/env bash
# Sets up both sides of the repo on a fresh Mac.
set -euo pipefail
cd "$(dirname "$0")/.."

command -v brew >/dev/null || { echo "Homebrew is required: https://brew.sh"; exit 1; }
command -v uv   >/dev/null || { echo "uv is required: https://docs.astral.sh/uv/"; exit 1; }
command -v swift >/dev/null || { echo "Install Xcode command line tools: xcode-select --install"; exit 1; }

if ! brew list libusb >/dev/null 2>&1; then
    echo "installing libusb…"
    brew install libusb
fi

if [ "$(uname -m)" != "arm64" ]; then
    cat <<'WARN'
warning: this build expects Homebrew at /opt/homebrew (Apple silicon). On an Intel Mac,
         edit app/Sources/CUSB/module.modulemap and app/Package.swift to /usr/local.
WARN
fi

echo "syncing the Python side…"
uv sync

echo "building the app…"
(cd app && swift build -c release)

cat <<'DONE'

Ready. Next:

  cd app && ./make-app.sh --install   # build + install to /Applications
  uv run macropad --help              # the CLI
  cd app && swift test                # 38 tests
  uv run pytest -q                    # 25 tests

For Learn (Input Monitoring) see "Granting Input Monitoring" in README.md.
DONE
