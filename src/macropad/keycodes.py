"""HID usage tables the macropad firmware understands.

Source of truth: the recovered vendor protocol (PROTOCOL.md, see PLAN.md).
The pad stores raw USB HID usages, so these are the values written into flash.
"""

from __future__ import annotations

from typing import Final

# Modifier bitmask (byte 4 of a keyboard frame).
MOD_CTRL: Final = 0x01
MOD_SHIFT: Final = 0x02
MOD_ALT: Final = 0x04
MOD_GUI: Final = 0x08

# Right-hand modifier bits, confirmed against the vendor protocol for this firmware
# (0x10 RCtrl, 0x20 RShift, 0x40 RAlt, 0x80 RWin/RGUI).
MOD_RCTRL: Final = 0x10
MOD_RSHIFT: Final = 0x20
MOD_RALT: Final = 0x40
MOD_RGUI: Final = 0x80

MODIFIERS: Final[dict[str, int]] = {
    "ctrl": MOD_CTRL,
    "control": MOD_CTRL,
    "shift": MOD_SHIFT,
    "alt": MOD_ALT,
    "option": MOD_ALT,
    "opt": MOD_ALT,
    "gui": MOD_GUI,
    "cmd": MOD_GUI,
    "command": MOD_GUI,
    "win": MOD_GUI,
    "super": MOD_GUI,
    "rctrl": MOD_RCTRL,
    "rshift": MOD_RSHIFT,
    "ralt": MOD_RALT,
    "rgui": MOD_RGUI,
}

_LETTERS: Final = {chr(ord("a") + i): 0x04 + i for i in range(26)}
_DIGITS: Final = {str(d): 0x1E + i for i, d in enumerate("123456789")} | {"0": 0x27}
# f1..f12 are contiguous at 0x3A..0x45; f13..f24 jump to 0x68..0x73.
_FN_KEYS: Final = {
    **{f"f{i}": 0x39 + i for i in range(1, 13)},
    **{f"f{i}": 0x5B + i for i in range(13, 25)},
}

_NAMED: Final[dict[str, int]] = {
    "enter": 0x28, "return": 0x28,
    "esc": 0x29, "escape": 0x29,
    # "delete" is the Mac Delete key (backspace); forward delete is fwddelete.
    "backspace": 0x2A, "bksp": 0x2A, "delete": 0x2A, "del": 0x2A,
    "tab": 0x2B,
    "space": 0x2C,
    "minus": 0x2D, "equal": 0x2E,
    "lbracket": 0x2F, "rbracket": 0x30, "backslash": 0x31,
    "semicolon": 0x33, "quote": 0x34, "grave": 0x35,
    "comma": 0x36, "period": 0x37, "slash": 0x38,
    "capslock": 0x39,
    "printscreen": 0x46, "scrolllock": 0x47, "pause": 0x48,
    "insert": 0x49, "home": 0x4A, "pgup": 0x4B, "pageup": 0x4B,
    "fwddelete": 0x4C, "forwarddelete": 0x4C, "end": 0x4D, "pgdn": 0x4E, "pagedown": 0x4E,
    "right": 0x4F, "left": 0x50, "down": 0x51, "up": 0x52,
    "numlock": 0x53, "kpenter": 0x58, "kp.": 0x63,
    "menu": 0x65, "app": 0x65,
}

# Modifier state is a byte, not a keycode: usages 0xE0-0xE7 are ignored by this firmware
# (tested on hardware). Modifiers live in MODIFIERS as bits instead.

KEYCODES: Final[dict[str, int]] = (
    _LETTERS | _DIGITS | _FN_KEYS | _NAMED
    | {"-": 0x2D, "=": 0x2E, "[": 0x2F, "]": 0x30, "\\": 0x31,
       ";": 0x33, "'": 0x34, "`": 0x35, ",": 0x36, ".": 0x37, "/": 0x38}
)

# Punctuation that is also a modifier separator cannot be typed via "+" syntax;
# see frames.parse_stroke for how those are handled.
MEDIA_CODES: Final[dict[str, int]] = {
    "play": 0xCD, "playpause": 0xCD,
    "prev": 0xB6, "previous": 0xB6,
    "next": 0xB5,
    "mute": 0xE2,
    "volup": 0xE9, "volumeup": 0xE9,
    "voldown": 0xEA, "volumedown": 0xEA,
    "stop": 0xB7,
}

MOUSE_BUTTONS: Final[dict[str, int]] = {"left": 0x01, "right": 0x02, "middle": 0x04}
WHEEL: Final[dict[str, int]] = {"up": 0x01, "down": 0xFF}


class UnknownKeyError(ValueError):
    """Raised for a key/media/mouse name the firmware has no usage for."""


def keycode(name: str) -> int:
    """Return the HID keyboard usage for `name`."""
    token = name.strip().lower()
    try:
        return KEYCODES[token]
    except KeyError:
        raise UnknownKeyError(f"unknown key {name!r}; try `macropad keys`") from None


def media_code(name: str) -> int:
    """Return the consumer-control code for `name`."""
    token = name.strip().lower()
    try:
        return MEDIA_CODES[token]
    except KeyError:
        raise UnknownKeyError(f"unknown media key {name!r}") from None
