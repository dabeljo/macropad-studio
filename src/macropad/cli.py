"""Command line entry point.

Safety default: every command previews the exact HID frames it would send.
Nothing reaches the device until ``--apply`` is passed.
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
from collections.abc import Sequence
from pathlib import Path

import usb.core

from . import frames
from . import keycodes as kc
from .device import Macropad, MacropadError, describe

logger = logging.getLogger("macropad")

LAYOUT_PATH = Path.home() / "Library" / "Application Support" / "macropad" / "layout.json"


def _layout_dir() -> Path:
    LAYOUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    return LAYOUT_PATH.parent


def _load_layout() -> dict[str, str]:
    if not LAYOUT_PATH.exists():
        return {}
    try:
        data = json.loads(LAYOUT_PATH.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        logger.warning("ignoring unreadable layout file %s: %s", LAYOUT_PATH, exc)
        return {}
    return {str(k): str(v) for k, v in data.items()} if isinstance(data, dict) else {}


def _remember(slot: str, description: str) -> None:
    layout = _load_layout()
    layout[slot] = description
    _layout_dir()
    LAYOUT_PATH.write_text(json.dumps(layout, indent=2, sort_keys=True) + "\n",
                           encoding="utf-8")
    print(f"  layout file updated: {LAYOUT_PATH}")


def _preview(reports: Sequence[bytes], live: bool) -> None:
    suffix = "" if live else " (dry run)"
    print(f"  {len(reports)} report(s), 65 bytes each{suffix}:")
    for index, payload in enumerate(reports, start=1):
        print(f"    {index:2d}. id={payload[0]} payload={' '.join(f'{b:02X}' for b in payload[1:9])}")


def _send(reports: Sequence[bytes]) -> None:
    with Macropad() as pad:
        count = pad.write(reports)
    print(f"  sent {count} report(s) to the device")


def _finish(args: argparse.Namespace, reports: Sequence[bytes], slot: str, label: str) -> int:
    _preview(reports, live=bool(args.apply))
    if not args.apply:
        print("  dry run only - re-run with --apply to write to the pad")
        return 0
    _send(reports)
    _remember(slot, label)
    return 0


def _slot_order(slot: str) -> tuple[int, int, str]:
    """Numeric slots first (1/1, 14/1), then non-numeric ones such as led/2."""
    layer, _, control = slot.partition("/")
    if layer.isdigit() and control.isdigit():
        return (0, int(layer) * 100 + int(control), "")
    return (1, 0, slot)


def _cmd_list(_args: argparse.Namespace) -> int:
    try:
        interfaces = describe()
    except MacropadError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    print("macropad 1189:8890")
    for info in interfaces:
        role = "config channel" if info.number == 1 else ""
        endpoints = ", ".join(f"0x{addr:02X} maxpkt={size}" for addr, size in info.endpoints)
        print(f"  MI_{info.number:02d} class={info.interface_class}/{info.subclass}/"
              f"{info.protocol} {endpoints} {role}".rstrip())
    layout = _load_layout()
    if layout:
        print(f"\nrecorded assignments ({LAYOUT_PATH}):")
        for slot in sorted(layout, key=_slot_order):
            print(f"  {slot}: {layout[slot]}")
    return 0


def _cmd_keys(_args: argparse.Namespace) -> int:
    print("keyboard:", " ".join(sorted(kc.KEYCODES)))
    print("\nmodifiers:", " ".join(sorted(kc.MODIFIERS)))
    print("\nmedia:", " ".join(sorted(kc.MEDIA_CODES)))
    print("\nmouse buttons:", " ".join(sorted(kc.MOUSE_BUTTONS)))
    return 0


def _cmd_key(args: argparse.Namespace) -> int:
    strokes = frames.parse_macro(args.strokes)
    reports = frames.with_layer(args.layer, frames.keyboard(args.key, args.layer, strokes))
    label = " ".join(args.strokes)
    return _finish(args, reports, f"{args.layer}/{args.key}", f"keyboard: {label}")


def _cmd_media(args: argparse.Namespace) -> int:
    code = kc.media_code(args.name)
    reports = frames.with_layer(args.layer, frames.media(args.key, args.layer, code))
    return _finish(args, reports, f"{args.layer}/{args.key}", f"media: {args.name}")


def _cmd_mouse(args: argparse.Namespace) -> int:
    buttons = kc.MOUSE_BUTTONS[args.button] if args.button else 0
    wheel = kc.WHEEL[args.wheel] if args.wheel else 0
    modifier = kc.MODIFIERS[args.mod] if args.mod else 0
    reports = frames.with_layer(
        args.layer, frames.mouse(args.key, args.layer, buttons, wheel, modifier)
    )
    label = f"mouse: button={args.button} wheel={args.wheel} mod={args.mod}"
    return _finish(args, reports, f"{args.layer}/{args.key}", label)


def _cmd_led(args: argparse.Namespace) -> int:
    reports = frames.led(args.mode)
    return _finish(args, reports, f"led/{args.mode}", f"led mode {args.mode}")


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="macropad", description=__doc__)
    parser.add_argument("-v", "--verbose", action="store_true", help="log USB traffic")
    parser.add_argument("--apply", action="store_true",
                        help="actually write to the device (default: preview only)")
    parser.add_argument("--layer", type=int, default=1, help="layer 1..15 (default 1)")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("list", help="show interfaces and recorded assignments").set_defaults(
        func=_cmd_list)
    sub.add_parser("keys", help="list key, modifier and media names").set_defaults(
        func=_cmd_keys)

    key = sub.add_parser("key", help="assign a keystroke macro to a key")
    key.add_argument("key", type=int, help="physical key number (1-6 on this unit)")
    key.add_argument("strokes", nargs="+",
                     help="one argument per keystroke, e.g. ctrl+c, or f5 g f5")
    key.set_defaults(func=_cmd_key)

    media = sub.add_parser("media", help="assign a consumer-control action")
    media.add_argument("key", type=int, help="key 1-6, or 13/14/15 for the knob")
    media.add_argument("name", help="play mute volup voldown next prev stop")
    media.set_defaults(func=_cmd_media)

    mouse = sub.add_parser("mouse", help="assign a mouse button or wheel action")
    mouse.add_argument("key", type=int)
    mouse.add_argument("--button", choices=sorted(kc.MOUSE_BUTTONS))
    mouse.add_argument("--wheel", choices=sorted(kc.WHEEL))
    mouse.add_argument("--mod", choices=sorted(set(kc.MODIFIERS)))
    mouse.set_defaults(func=_cmd_mouse)

    led = sub.add_parser("led", help="set the backlight effect preset")
    led.add_argument("mode", type=int, help="0 off, 1 steady, 2 cycle, 3 pulse")
    led.set_defaults(func=_cmd_led)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.WARNING,
                        format="%(levelname)s %(name)s: %(message)s")
    try:
        return int(args.func(args))
    except MacropadError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2
    except usb.core.USBError as exc:
        print(f"error: cannot talk to the pad ({exc.strerror or exc}). "
              "Close anything else using it, then unplug and replug.", file=sys.stderr)
        return 3


if __name__ == "__main__":
    raise SystemExit(main())
