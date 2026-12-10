"""USB transport for the macropad config channel (interface MI_01)."""

from __future__ import annotations

import logging
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Final, Self

import usb.core
import usb.util

logger = logging.getLogger(__name__)

VENDOR_ID: Final = 0x1189
PRODUCT_ID: Final = 0x8890
CONFIG_INTERFACE: Final = 1
OUT_ENDPOINT: Final = 0x02
WRITE_TIMEOUT_MS: Final = 1000


class MacropadError(RuntimeError):
    """Raised when the device is missing, busy, or the transfer fails."""


@dataclass(frozen=True, slots=True)
class InterfaceInfo:
    number: int
    interface_class: int
    subclass: int
    protocol: int
    endpoints: tuple[tuple[int, int], ...]


def _find() -> usb.core.Device:
    device = usb.core.find(idVendor=VENDOR_ID, idProduct=PRODUCT_ID)
    if device is None:
        raise MacropadError(
            f"macropad {VENDOR_ID:04x}:{PRODUCT_ID:04x} not found - is it plugged in?"
        )
    return device


def describe() -> list[InterfaceInfo]:
    """Enumerate the pad's interfaces without claiming anything."""
    device = _find()
    config = device.get_active_configuration()
    found: list[InterfaceInfo] = []
    for interface in config:
        endpoints = tuple(
            (ep.bEndpointAddress, ep.wMaxPacketSize) for ep in interface
        )
        found.append(
            InterfaceInfo(
                number=interface.bInterfaceNumber,
                interface_class=interface.bInterfaceClass,
                subclass=interface.bInterfaceSubClass,
                protocol=interface.bInterfaceProtocol,
                endpoints=endpoints,
            )
        )
    return found


class Macropad:
    """Writes configuration reports to the pad's vendor interface."""

    def __init__(self, timeout_ms: int = WRITE_TIMEOUT_MS) -> None:
        self._timeout_ms = timeout_ms
        self._device = _find()
        self._claimed = False

    def __enter__(self) -> Self:
        try:
            usb.util.claim_interface(self._device, CONFIG_INTERFACE)
        except usb.core.USBError as exc:
            raise MacropadError(
                f"cannot claim config interface MI_{CONFIG_INTERFACE:02d}: {exc}. "
                "Close any other tool using the pad and replug it."
            ) from exc
        self._claimed = True
        return self

    def __exit__(self, *exc_info: object) -> None:
        if self._claimed:
            try:
                usb.util.release_interface(self._device, CONFIG_INTERFACE)
            except usb.core.USBError:
                logger.warning("failed to release interface MI_%02d", CONFIG_INTERFACE,
                               exc_info=True)
            self._claimed = False
        usb.util.dispose_resources(self._device)

    def write(self, reports: Sequence[bytes]) -> int:
        """Send reports in order; stop and raise on the first failure."""
        for index, payload in enumerate(reports):
            assert isinstance(payload, (bytes, bytearray)), "expected report bytes"
            try:
                written = self._device.write(OUT_ENDPOINT, payload, self._timeout_ms)
            except usb.core.USBError as exc:
                raise MacropadError(
                    f"write failed on report {index + 1}/{len(reports)}: {exc}"
                ) from exc
            if written != len(payload):
                raise MacropadError(
                    f"short write on report {index + 1}/{len(reports)}: "
                    f"{written} of {len(payload)} bytes"
                )
            logger.debug("report %d/%d sent: %s", index + 1, len(reports),
                         payload[:9].hex(" "))
        return len(reports)
