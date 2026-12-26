"""Steam Deck built-in controller rumble via hidraw feature reports.

Steam Input's virtual Xbox pad does not always exist (for example when the
controller layout only emits keyboard/mouse input), and the kernel hid-steam
force-feedback node may not expose FF_RUMBLE on every SteamOS build. The Deck
firmware accepts the same HID feature report used by SDL and hid-steam:

  report id 0, then ID_TRIGGER_RUMBLE_CMD (0xEB), length 9,
  rumble type 0, intensity 0 (system), left/right motor speeds (u16),
  left gain 2, right gain 0.
"""

import fcntl
import os
import struct
from pathlib import Path

from vibration.evdev_ff import RumbleDeviceError

_HIDIOCSFEATURE = 0x06
_IOC_READ_WRITE = 0xC0000000
_HID_FEATURE_REPORT_BYTES = 64
_REPORT_LENGTH = _HID_FEATURE_REPORT_BYTES + 1
HIDIOCSFEATURE_65 = (
    _IOC_READ_WRITE | (_REPORT_LENGTH << 16) | (ord("H") << 8) | _HIDIOCSFEATURE
)

_ID_TRIGGER_RUMBLE_CMD = 0xEB
_RUMBLE_CMD_LENGTH = 9
_STEAM_DECK_HID_ID = "HID_ID=0003:000028DE:00001205"


class SteamDeckHidrawDevice:
    """Drive Steam Deck built-in haptics through a hidraw feature report."""

    refresh_interval_ms = 40

    def __init__(self, path: str):
        self.path = path
        self._fd: int | None = None
        try:
            self._fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
        except OSError as exc:
            raise RumbleDeviceError(f"open {path}: {exc}") from exc

    def _send(self, strong_pct: int, weak_pct: int) -> None:
        fd = self._fd
        if fd is None:
            raise RumbleDeviceError("SteamDeckHidrawDevice is closed")
        buf = build_rumble_report(strong_pct, weak_pct)
        fcntl.ioctl(fd, HIDIOCSFEATURE_65, buf, True)

    def set_rumble(self, strong_pct: int, weak_pct: int) -> None:
        try:
            self._send(strong_pct, weak_pct)
        except OSError as exc:
            self._best_effort_stop()
            self._close_fd()
            raise RumbleDeviceError(
                f"Steam Deck hidraw rumble failed for {self.path}: {exc}"
            ) from exc

    def _best_effort_stop(self) -> None:
        if self._fd is None:
            return
        try:
            self._send(0, 0)
        except (OSError, RumbleDeviceError):
            pass

    def _close_fd(self) -> None:
        fd = self._fd
        self._fd = None
        if fd is not None:
            try:
                os.close(fd)
            except OSError:
                pass

    def close(self) -> None:
        if self._fd is None:
            return
        self._best_effort_stop()
        self._close_fd()


def _clamp_pct(value: int) -> int:
    return max(0, min(100, int(value)))


def build_rumble_report(strong_pct: int, weak_pct: int) -> bytearray:
    """Return the 65-byte hidraw feature report for a rumble command."""
    strong_pct = _clamp_pct(strong_pct)
    weak_pct = _clamp_pct(weak_pct)
    buf = bytearray(_REPORT_LENGTH)
    buf[0] = 0x00  # report ID
    buf[1] = _ID_TRIGGER_RUMBLE_CMD
    buf[2] = _RUMBLE_CMD_LENGTH
    buf[3] = 0  # rumble type
    struct.pack_into("<H", buf, 4, 0)  # intensity: HAPTIC_INTENSITY_SYSTEM
    struct.pack_into("<H", buf, 6, int(round(strong_pct * 65535 / 100)))
    struct.pack_into("<H", buf, 8, int(round(weak_pct * 65535 / 100)))
    buf[10] = 2  # left gain
    buf[11] = 0  # right gain
    return buf


def find_steamdeck_hidraw_device(
    sys_root: Path = Path("/sys/class/hidraw"),
    dev_root: Path = Path("/dev"),
) -> str | None:
    """Find the writable Steam Deck vendor-interface hidraw node (input2)."""
    for hid_dir in sorted(Path(sys_root).glob("hidraw*")):
        try:
            uevent = (hid_dir / "device" / "uevent").read_text()
        except OSError:
            continue
        if _STEAM_DECK_HID_ID not in uevent.splitlines():
            continue
        phys = ""
        for line in uevent.splitlines():
            if line.startswith("HID_PHYS="):
                phys = line
                break
        if not phys.endswith("/input2"):
            continue
        dev_path = Path(dev_root) / hid_dir.name
        if dev_path.exists() and os.access(dev_path, os.W_OK):
            return str(dev_path)
    return None
