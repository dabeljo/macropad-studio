# MacroPad Studio

[![license](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A native macOS app and CLI for the cheap **6-key + 1-knob macro pad** that enumerates as
`1189:8890` — the one that ships with a Windows-only vendor tool called *MINI KeyBoard*.

Program the pad from a Mac, with no background daemon and nothing invented: assignments are
written to the pad's own flash, so they work on any computer with no software running.

![MacroPad Studio with a connected six-key pad and the keystroke editor open](docs/screenshot.png)

## Supported hardware

The tested layout has **six keys in two rows of three and one pushable rotary knob**.
Connect it over USB. Look for vendor ID **`0x1189`** and product ID **`0x8890`** in
**System Information → Hardware → USB** on your Mac. Other layouts can share these IDs,
so check the key and knob count too. The project's test unit exposes configuration
interface `MI_01` with interrupt OUT endpoint `0x02`. See the [USB protocol notes](docs/protocol.md).

### Example listings

These are shopping references for the same layout. Compatibility with MacroPad Studio
has been verified on the project's test unit. Confirm the USB IDs and wired six-key
variant with the seller before buying.

- **Romoral, wired six-key + one knob.** A community report includes photos and confirms
  `1189:8890` for the wired variant. [AliExpress listing](https://he.aliexpress.com/item/1005005240862051.html)
  · [Hardware report](https://gist.github.com/danielrosehill/bff0f0c459849d818cc04e10860b5a11/81b9937ae7930aeaa58aa35473c28cd40afcc441)
- **SinLoon Mini Macro Programmable Keyboard, six-key + one knob.** Another project
  reports a SinLoon unit with the same layout and USB IDs. [Newegg listing](https://www.newegg.com/p/3C6-03PZ-00331?Item=9SIC7KNM1N0544)
  · [Hardware report](https://github.com/denniswjpg/padkit#is-this-your-device)

## Why

The vendor software is Windows-only, is lost for a lot of these pads, and the copies floating
around GitHub are not trustworthy. The pad itself, though, speaks a small, well-behaved HID
protocol on interface `MI_01`. This project reimplements that protocol from published
reverse-engineering notes and from descriptors read off the hardware — no vendor binary, and
no third-party tool, was ever executed here.

## What works

| | |
|---|---|
| Keystrokes | up to 5 supported HID keystrokes per control, with separate left and right modifiers |
| Held modifiers | a key that holds ⌘ / ⌥ / ⌃ / ⇧ on its own, using `PrintScreen` as carrier |
| Media keys | play/pause, prev, next, mute, volume up/down, stop |
| Mouse | left/right/middle click and wheel up/down, with optional modifiers in the CLI |
| Backlight | the four firmware presets — **CLI only** (`--apply led N`) |
| macOS action library | Mission Control, Spaces, Spotlight, screenshots, app switching, editing |
| Knob input | Learn recognizes the tested pad’s Mute press, Volume Down turn, and Volume Up turn |

| | |
|---|---|
| Read the pad's current settings | **impossible** — the config channel has no IN endpoint |
| Bare modifier with no carrier key | firmware ignores it |
| `F13`–`F24` as triggers | outside the keycode range this firmware accepts |
| Macro longer than 5 keystrokes | firmware limit |
| Launching a specific app | not HID — use a trigger combo with macOS Shortcuts.app |
| Reprogramming knob actions | supported by the frame writer. Persistence of changed knob assignments remains unverified on hardware |

## Build from source

MacroPad Studio is MIT-licensed. Build the macOS app locally from this repository or
check out the [`v0.1.0` source tag](https://github.com/dabeljo/macropad-studio/tree/v0.1.0).

The app build requires an Apple Silicon Mac with macOS 15 or later, Xcode or Command Line
Tools with Swift 6, and Homebrew installed under `/opt/homebrew`.

```bash
brew install libusb
git clone https://github.com/dabeljo/macropad-studio.git
cd macropad-studio
./app/make-app.sh --install
open "/Applications/MacroPad Studio.app"
```

For the Python CLI on macOS, install `uv` and `libusb`. Run these commands from the
repository root. The CLI requires Python 3.11 or later, which `uv` can provision.

```bash
brew install uv libusb
uv sync
uv run macropad --help
```

## Use — app

Click a key or knob control on the pad drawing, choose **Keystrokes**, **Media** or **Mouse**,
then **Apply to pad** (⌘⏎) and confirm. After a successful write, the console lists the
65-byte reports sent.

- To hold a modifier, choose **Print Screen** from the keystroke menu, then select the
  modifier to hold.
- **Common Mac actions** fills in a native shortcut (Mission Control, Spaces, Spotlight,
  screenshots, …) so those need no extra software.
- **Show control IDs** displays the protocol numbers for keys 1–6 and knob controls
  13 (turn left), 14 (press), and 15 (turn right).
- **Learn** listens for the action the pad sends over USB. Select a control in the app,
  click **Learn**, then press or turn the physical control. This requires Input Monitoring.
  If the control emits no event, Learn keeps listening until you stop it.

### Granting Input Monitoring

Three ways work: the app asks (`IOHIDRequestAccess`), you pick it with **+**, or you **drag
the app bundle onto the list** — the pane accepts a dropped `.app`, but the bundle lives in a
build directory, so dragging it out of Finder is a hunt. **Drag me…** in the app opens the pane
*and* parks a floating panel holding a draggable copy of the app icon next to it (top-aligned
with the window when System Settings can be found). Drop it on the list. The panel closes
itself once the grant lands. **Device ▸ Show Drag Helper** (⌘⇧D) brings it back.

The grant is bound to the build's code signature. An *ad-hoc* signature is keyed on the
binary's cdhash, which changes on every build — macOS then sees a different app and the row
goes dead. `make-app.sh` therefore signs with a local identity called **MacroPad Local** when
one exists, which makes the requirement `identifier + certificate` instead of a hash. Create
it once:

```bash
openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes -config /dev/stdin \
  -keyout key.pem -out cert.pem <<'CONF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = MacroPad Local
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CONF
openssl pkcs12 -export -legacy -inkey key.pem -in cert.pem \
  -name "MacroPad Local" -out identity.p12 -passout pass:macropad
security import identity.p12 -k ~/Library/Keychains/login.keychain-db \
  -P macropad -T /usr/bin/codesign -T /usr/bin/security
security add-trusted-cert -r trustRoot -p codeSign \
  -k ~/Library/Keychains/login.keychain-db cert.pem
rm key.pem identity.p12
```

Then check it and build as usual:

```bash
security find-identity -v -p codesigning    # expect "MacroPad Local"
cd app && ./make-app.sh                     # prints "signed with: MacroPad Local"
```

Without that identity the build falls back to ad-hoc and every rebuild needs a fresh grant.
`MACROPAD_SIGN_IDENTITY` overrides the name, so a Developer ID works too.

## Use — CLI

```bash
uv run macropad list                       # USB interfaces and local CLI write records
uv run macropad keys                       # accepted names, including firmware-limited usages

uv run macropad key 1 ctrl+c               # preview only, prints the HID frames
uv run macropad --apply key 1 ctrl+c       # write to flash
uv run macropad --apply key 4 rgui+printscreen   # key 4 holds Right ⌘
uv run macropad --apply media 14 mute      # knob press
uv run macropad --apply mouse 6 --wheel up --mod ctrl
uv run macropad --apply led 1              # backlight preset
```

`--apply` is required for writes.

## How it works

Config goes to interface `MI_01`, a vendor HID collection (usage page `0xFF00`, report ID 3) as
65-byte output reports; keys, media, mouse and backlight are four frame types. Modifiers are
bits in one byte, with separate bits for left and right modifiers. See the
[USB protocol reference](docs/protocol.md) for packet layouts and firmware limits.

## Layout

```
app/                     Swift package
  Sources/MacroPadKit/   protocol, HID tables, layout model, libusb transport, action library
  Sources/MacroPadStudio/ SwiftUI app
  Sources/CUSB/          libusb as a system module
  Tests/                 golden frames + live hardware tests (MACROPAD_LIVE=1)
  make-app.sh            release build → self-contained .app
  tools/make-icon.swift  the icon, drawn in CoreGraphics
src/macropad/            Python implementation used as the protocol reference
tests/                   its tests, including the shared corpus
fixtures/frames.json     golden frames that BOTH suites must reproduce
docs/                    protocol reference and app screenshot
scripts/bootstrap.sh     one-shot dev setup
CHANGELOG.md             what changed, per release
DevRunbook.md            local build and test commands
```

Two implementations exist on purpose: the Python one is a readable reference, the Swift one is
the product. They cannot drift silently — `fixtures/frames.json` is asserted by both suites.

## Tests

```bash
(cd app && swift test)
uv run pytest
```

See the [development runbook](DevRunbook.md) for the opt-in hardware test, which
overwrites key 1 on a connected pad.

## Notes and warnings

- The app and CLI keep separate local write records in
  `~/Library/Application Support/macropad/`. The app uses `app-layout.json`, and the CLI uses
  `layout.json`. These files record writes made by each tool.
- Nothing here flashes firmware. If a tool offers to "update" your pad, that is not this one.
- Local builds use ad-hoc signing by default. After rebuilding, grant Input Monitoring
  again if you use Learn, or set up the stable signing identity described above.
- Not affiliated with, or endorsed by, the manufacturer or any seller.

## Prior art

Standing on: [`jgt87/Macropad`](https://github.com/jgt87/Macropad) (protocol write-up),
[`kriomant/ch57x-keyboard-tool`](https://github.com/kriomant/ch57x-keyboard-tool) (the original
MIT tool), [`intelarc/meowpc-macropad`](https://github.com/intelarc/meowpc-macropad) (vendor
write-up for this device, source of the right-hand modifier bits),
[`otnc/OpenMiniKeyboardManager`](https://github.com/otnc/OpenMiniKeyboardManager) and
VMacropad (cross-checks).

## License

MIT — see [LICENSE](LICENSE).
