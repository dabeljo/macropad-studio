"""The Python suite must reproduce the same corpus the Swift suite verifies."""

from __future__ import annotations

import json
from pathlib import Path

import pytest

from macropad import frames
from macropad.frames import Stroke

CORPUS = Path(__file__).parent.parent / "fixtures" / "frames.json"


def load_cases():
    return json.loads(CORPUS.read_text(encoding="utf-8"))["cases"]


def build(case):
    action = case["action"]
    if action["kind"] == "led":
        return frames.led(action["mode"])

    key = case["control"]
    if action["kind"] == "keyboard":
        strokes = [Stroke(sum(s["modifiers"]), s["usage"]) for s in action["strokes"]]
        return frames.with_layer(1, frames.keyboard(key, 1, strokes))
    if action["kind"] == "media":
        return frames.with_layer(1, frames.media(key, 1, action["code"]))
    if action["kind"] == "mouse":
        return frames.with_layer(
            1,
            frames.mouse(key, 1, buttons=action["buttons"],
                         wheel=action["wheel"], modifier=sum(action["modifiers"])),
        )
    raise AssertionError(f"unknown action kind {action['kind']}")


@pytest.mark.parametrize("case", load_cases(), ids=lambda c: c["name"])
def test_matches_shared_corpus(case):
    produced = [" ".join(f"{b:02X}" for b in report) for report in build(case)]
    assert produced == case["reports"]
