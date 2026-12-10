"""Rules the CLI has to keep. A broken sort once made `macropad list` unusable."""

from __future__ import annotations

import json
from pathlib import Path

from macropad import cli, keycodes


def test_slots_sort_numerically_then_by_name() -> None:
    layout = {"led/2": "x", "10/1": "y", "2/1": "z", "1/1": "w"}
    assert sorted(layout, key=cli._slot_order) == ["1/1", "2/1", "10/1", "led/2"]


def test_list_survives_an_led_slot(tmp_path: Path, capsys, monkeypatch) -> None:  # noqa: ANN001
    """`--apply led` writes a `led/N` key; list used to raise ValueError on it."""
    layout_file = tmp_path / "layout.json"
    layout_file.write_text(json.dumps({"1/1": "keyboard: ctrl+c", "led/1": "led mode 1"}),
                           encoding="utf-8")
    monkeypatch.setattr(cli, "LAYOUT_PATH", layout_file)
    monkeypatch.setattr(cli, "describe", lambda: [])

    assert cli.main(["list"]) == 0
    out = capsys.readouterr().out
    assert "1/1" in out and "led/1" in out


def test_delete_means_the_mac_delete_key() -> None:
    # The app's "Delete" chip is 0x2A, so the CLI must not call 0x4C "delete".
    assert keycodes.KEYCODES["delete"] == 0x2A
    assert keycodes.KEYCODES["backspace"] == 0x2A
    assert keycodes.KEYCODES["fwddelete"] == 0x4C
