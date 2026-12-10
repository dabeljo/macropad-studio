"""Frame builders for the macropad vendor protocol.

The device's config channel is interface MI_01 (vendor HID usage page 0xFF00,
report ID 3). Every command is a 65-byte output report: report ID, then 8
meaningful payload bytes, then zero padding.
"""

from __future__ import annotations

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from typing import Final

from . import keycodes as kc

REPORT_ID: Final = 3
PAYLOAD_SIZE: Final = 8
REPORT_SIZE: Final = 65

TYPE_KEYBOARD: Final = 0x1
TYPE_MEDIA: Final = 0x2
TYPE_MOUSE: Final = 0x3
TYPE_LED: Final = 0x8

OP_SWITCH_LAYER: Final = 0xA1
OP_SAVE: Final = 0xAA
OP_LED: Final = 0xB0

MAX_MACRO_STROKES: Final = 5


@dataclass(frozen=True, slots=True)
class Stroke:
    """One keystroke inside a macro: a modifier bitmask plus a HID usage."""

    modifier: int
    usage: int


def report(payload: Sequence[int]) -> bytes:
    """Wrap 8 payload bytes into the 65-byte report buffer."""
    if len(payload) != PAYLOAD_SIZE:
        raise ValueError(f"payload must be {PAYLOAD_SIZE} bytes, got {len(payload)}")
    return bytes([REPORT_ID, *payload, *([0] * (REPORT_SIZE - 1 - PAYLOAD_SIZE))])


def _byte1(layer: int, frame_type: int) -> int:
    if not 1 <= layer <= 15:
        raise ValueError(f"layer must be 1..15, got {layer}")
    return (layer << 4) | (frame_type & 0x0F)


def switch_layer(layer: int) -> bytes:
    """Select the layer subsequent assignments apply to (1-based)."""
    if not 1 <= layer <= 15:
        raise ValueError(f"layer must be 1..15, got {layer}")
    return report([OP_SWITCH_LAYER, layer, 0, 0, 0, 0, 0, 0])


def save() -> bytes:
    """Commit the pending assignment to flash."""
    return report([OP_SAVE, 0xAA, 0, 0, 0, 0, 0, 0])


def save_led() -> bytes:
    """Commit a backlight mode (note the second byte is 0xA1, not 0xAA)."""
    return report([OP_SAVE, OP_SWITCH_LAYER, 0, 0, 0, 0, 0, 0])


def keyboard(key: int, layer: int, strokes: Sequence[Stroke]) -> list[bytes]:
    """Assign a 1..5 keystroke macro to a physical key."""
    if not strokes:
        raise ValueError("a key assignment needs at least one stroke")
    if len(strokes) > MAX_MACRO_STROKES:
        raise ValueError(
            f"firmware stores at most {MAX_MACRO_STROKES} keystrokes, got {len(strokes)}"
        )
    count = len(strokes)
    head = _byte1(layer, TYPE_KEYBOARD)
    frames = [report([key, head, count, 0, strokes[0].modifier, 0, 0, 0])]
    for index, stroke in enumerate(strokes, start=1):
        frames.append(
            report([key, head, count, index, stroke.modifier, stroke.usage, 0, 0])
        )
    frames.append(save())
    return frames


def media(key: int, layer: int, code: int) -> list[bytes]:
    """Assign a consumer-control code (button or knob action)."""
    return [report([key, _byte1(layer, TYPE_MEDIA), code, 0, 0, 0, 0, 0]), save()]


def mouse(key: int, layer: int, buttons: int = 0, wheel: int = 0,
          modifier: int = 0) -> list[bytes]:
    """Assign a mouse button / wheel action, optionally with a modifier held."""
    return [
        report([key, _byte1(layer, TYPE_MOUSE), buttons, 0, 0, wheel, modifier, 0]),
        save(),
    ]


def led(mode: int) -> list[bytes]:
    """Select a firmware backlight effect preset (0=off, 1=steady, 2=cycle, 3=pulse)."""
    if not 0 <= mode <= 0xFF:
        raise ValueError(f"led mode must be 0..255, got {mode}")
    return [report([OP_LED, TYPE_LED, mode, 0, 0, 0, 0, 0]), save_led()]


def with_layer(layer: int, frames: Iterable[bytes]) -> list[bytes]:
    """Prefix a frame sequence with its layer switch."""
    return [switch_layer(layer), *frames]


def parse_stroke(spec: str) -> Stroke:
    """Parse a single keystroke such as ``ctrl+shift+s`` or ``f5``."""
    text = spec.strip()
    if not text:
        raise kc.UnknownKeyError("empty keystroke")
    modifier = 0
    # Split on '+' but keep a literal '+' when it is the key itself (e.g. "ctrl++").
    parts = text.split("+")
    if text.endswith("+") and len(parts) >= 2:
        parts = parts[:-2] + ["+"]
    *mod_parts, key_part = parts
    if not key_part:
        raise kc.UnknownKeyError(f"missing key in {spec!r}")
    for part in mod_parts:
        token = part.strip().lower()
        if not token:
            continue
        try:
            modifier |= kc.MODIFIERS[token]
        except KeyError:
            raise kc.UnknownKeyError(f"unknown modifier {part!r} in {spec!r}") from None
    return Stroke(modifier, kc.keycode(key_part))


def parse_macro(specs: Sequence[str]) -> list[Stroke]:
    """Parse a macro: one argument per keystroke, each optionally modified."""
    return [parse_stroke(spec) for spec in specs]
