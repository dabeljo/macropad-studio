# Protocol notes — `1189:8890` 6-key + 1-knob macro pad

Everything here was read off the hardware (`libusb` descriptors, report descriptors) or taken
from published reverse-engineering work that targeted this exact device.

## Device

| | |
|---|---|
| USB IDs | `1189:8890`, `bcdDevice 0x0000`, `bcdUSB 0x0110`, full speed, **no string descriptors** |
| MCU family | WCH `CH57x` (per prior art; never reflashed here) |
| Sold as | "MINI KeyBoard", "6-key macro pad with knob", numerous AliExpress listings |

Four HID interfaces:

| Interface | Class/Sub/Proto | Endpoints | Role |
|---|---|---|---|
| MI_00 | `3/1/1` boot keyboard | `0x81` IN | the keys, as macOS sees them |
| **MI_01** | `3/0/0` | **`0x02` OUT only** | **configuration channel** (unclaimed by macOS) |
| MI_02 | `3/0/0` | `0x83` IN | second keyboard collection + consumer (the knob) |
| MI_03 | `3/1/2` boot mouse | `0x82` IN | mouse buttons / wheel |

MI_01 report descriptor, verbatim from the device:

```
06 00 FF  09 01  A1 01  85 03
09 02  15 00  26 00 FF  75 08  95 40  81 06
09 02  15 00  26 00 FF  75 08  95 40  91 06  C0
```

→ vendor usage page `0xFF00`, usage 1, **report ID 3**, 64-byte input and 64-byte output.

On the tested pad, macOS delivers the knob's media actions from MI_02 as report ID 2
followed by a 16-bit little-endian consumer usage. The captured reports were
`02 E2 00` (press, Mute), `02 EA 00` (turn left, Volume Down), and
`02 E9 00` (turn right, Volume Up). Each was followed by `02 00 00` (release).
These reports describe the assigned action without carrying a physical control number.

## Frames

Each command is a **65-byte output report** on `MI_01` endpoint `0x02`:
`[0x03] + 8 meaningful bytes + 56 zero bytes`.

```
byte 0    key id — keys 1–6; knob 13 = turn left, 14 = press, 15 = turn right
          (or an opcode: 0xA1 layer, 0xAA commit, 0xB0 LED target)
byte 1    (layer << 4) | type
byte 2-7  type-specific
```

| type | meaning | payload after byte 1 |
|---|---|---|
| `1` | keyboard / macro | `[count, 0, mod0, 0]` then `count × [index, mod_i, usage_i]`, then commit |
| `2` | consumer (media) | `[code]` |
| `3` | mouse | `[buttons, x, y, wheel, mods]` |
| `8` | LED mode | target `0xB0`, then `[mode]` |

Commit is `[0xAA, 0xAA, …]` for keys/media/mouse. LED uses `[0xAA, 0xA1, …]` in the vendor
tool; the plain commit is reported to work on real hardware too.

## Modifier byte

Eight bits, and this is where most of the confusion lives:

| bit | modifier | bit | modifier |
|---|---|---|---|
| `0x01` | Left ⌃ | `0x10` | Right ⌃ |
| `0x02` | Left ⇧ | `0x20` | Right ⇧ |
| `0x04` | Left ⌥ | `0x40` | Right ⌥ |
| `0x08` | Left ⌘ | `0x80` | Right ⌘ |

Modifiers are always a **prefix on a key**. Consequences, all tested on hardware:

- Usages `0xE0`–`0xE7` in the key slot are **ignored** — there is no "modifier keycode".
- A row with **no key** (`usage 0`) does not produce a held modifier.
- A modifier **is** held when it travels with an ordinary key. The trick that works is a
  carrier key macOS gives no meaning to: `PrintScreen` (`0x46`), `ScrollLock` (`0x47`) or
  `Pause` (`0x48`). So "a key that acts as Right ⌘" is `0x80 + 0x46`, and the pad holds
  Command for as long as the key is down.
- `F13`–`F24` (`0x68`–`0x73`) are outside the boot keycode range and are dropped by this
  firmware — they cannot be used as carriers or triggers.

## Limits

| Limit | Detail |
|---|---|
| Keystrokes per control | 5 |
| Config read-back | **impossible** — MI_01 has no IN endpoint; `GET_REPORT` returns one canned `0xAA` byte for every report ID and length |
| LED | 4 presets; no colour, brightness or per-key control |
| Layers | the opcode exists; whether the pad can switch layers is unknown, so this project writes one layer |
| Keycode range | boot range only; high F-keys are ignored |

## Sources

| Source | Used for |
|---|---|
| `jgt87/Macropad` (`custom/PROTOCOL.md`) | frame layout, key numbering, opcodes, 5-step limit |
| `kriomant/ch57x-keyboard-tool` | original MIT tool; modifiers are prefix-only |
| `intelarc/meowpc-macropad` | vendor write-up for this device; right-hand modifier bits |
| `otnc/OpenMiniKeyboardManager`, `visiuun/VMacropad` | cross-checks and sibling-model differences |
