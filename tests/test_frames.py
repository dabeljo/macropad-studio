"""Golden-frame tests derived from the recovered protocol, not from the code.

Each expectation is written out by hand from PROTOCOL.md so a refactor cannot
silently change what gets written into the pad's flash.
"""

from __future__ import annotations

import pytest

from macropad import frames
from macropad.frames import Stroke


def payload(report: bytes) -> list[int]:
    assert report[0] == 3, "every report targets config report ID 3"
    return list(report[1:9])


def test_report_is_65_bytes_zero_padded():
    built = frames.report([1, 2, 3, 4, 5, 6, 7, 8])
    assert len(built) == 65
    assert built[0] == 3
    assert list(built[1:9]) == [1, 2, 3, 4, 5, 6, 7, 8]
    assert built[9:] == bytes(56)


def test_report_rejects_wrong_payload_length():
    with pytest.raises(ValueError, match="8 bytes"):
        frames.report([0] * 7)


def test_ctrl_c_on_key_1_layer_1():
    built = frames.with_layer(1, frames.keyboard(1, 1, [Stroke(0x01, 0x06)]))
    assert [payload(r) for r in built] == [
        [0xA1, 1, 0, 0, 0, 0, 0, 0],          # switch to layer 1
        [1, 0x11, 1, 0, 0x01, 0x00, 0, 0],    # header: 1 stroke, ctrl, key 0
        [1, 0x11, 1, 1, 0x01, 0x06, 0, 0],    # stroke 1: ctrl + c
        [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],       # save
    ]


def test_two_stroke_macro_on_layer_2():
    strokes = [Stroke(0x08, 0x04), Stroke(0x00, 0x05)]
    built = frames.keyboard(3, 2, strokes)
    assert [payload(r) for r in built] == [
        [3, 0x21, 2, 0, 0x08, 0x00, 0, 0],
        [3, 0x21, 2, 1, 0x08, 0x04, 0, 0],
        [3, 0x21, 2, 2, 0x00, 0x05, 0, 0],
        [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
    ]


def test_media_mute_on_knob_press():
    built = frames.with_layer(1, frames.media(14, 1, 0xE2))
    assert [payload(r) for r in built] == [
        [0xA1, 1, 0, 0, 0, 0, 0, 0],
        [14, 0x12, 0xE2, 0, 0, 0, 0, 0],
        [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
    ]


def test_mouse_middle_button_on_key_5():
    built = frames.mouse(5, 1, buttons=0x04)
    assert [payload(r) for r in built] == [
        [5, 0x13, 0x04, 0, 0, 0, 0, 0],
        [0xAA, 0xAA, 0, 0, 0, 0, 0, 0],
    ]


def test_mouse_ctrl_scroll_up():
    built = frames.mouse(13, 1, wheel=0x01, modifier=0x01)
    assert payload(built[0]) == [13, 0x13, 0x00, 0, 0, 0x01, 0x01, 0]


def test_led_mode_1_uses_dim_save_frame():
    built = frames.led(1)
    assert [payload(r) for r in built] == [
        [0xB0, 0x08, 0x01, 0, 0, 0, 0, 0],
        [0xAA, 0xA1, 0, 0, 0, 0, 0, 0],
    ]


def test_firmware_macro_limit_is_five():
    strokes = [Stroke(0, 0x04)] * 5
    assert len(frames.keyboard(1, 1, strokes)) == 7
    with pytest.raises(ValueError, match="at most 5"):
        frames.keyboard(1, 1, [Stroke(0, 0x04)] * 6)


def test_empty_macro_is_rejected():
    with pytest.raises(ValueError, match="at least one"):
        frames.keyboard(1, 1, [])


@pytest.mark.parametrize("layer", [0, 16])
def test_layer_must_be_in_range(layer: int):
    with pytest.raises(ValueError, match="layer must be 1..15"):
        frames.switch_layer(layer)


def test_parse_single_key_and_combo():
    assert frames.parse_stroke("f13") == Stroke(0, 0x68)
    assert frames.parse_stroke("ctrl+shift+s") == Stroke(0x03, 0x16)
    assert frames.parse_stroke("cmd+z") == Stroke(0x08, 0x1D)


def test_parse_unknown_names_fail_loudly():
    with pytest.raises(ValueError, match="unknown key"):
        frames.parse_stroke("nope")
    with pytest.raises(ValueError, match="unknown modifier"):
        frames.parse_stroke("hyper+a")


def test_right_command_is_a_modifier_bit_not_a_keycode():
    """0xE7 as a keycode does nothing on this firmware; the bit is what works."""
    stroke = frames.parse_stroke("rgui+c")
    assert stroke.modifier == 0x80, "R⌘ is bit 0x80"
    assert stroke.usage == 0x06
    with pytest.raises(frames.kc.UnknownKeyError):
        frames.parse_stroke("rgui")
