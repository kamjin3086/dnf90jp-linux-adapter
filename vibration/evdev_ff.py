"""Linux evdev force-feedback backend for dual-motor rumble pulses."""

import ctypes
import fcntl
import os
import struct
from pathlib import Path

EV_FF = 0x15
FF_RUMBLE = 0x50
EVIOCSFF = 0x40304580
EVIOCRMFF = 0x40044581

_XBOX_NAME_FRAGMENT = "X-Box 360 pad"
_INPUT_EVENT = struct.Struct("<qqHHi")
_RUMBLE_WORD = FF_RUMBLE // 64


class RumbleDeviceError(RuntimeError):
    """Raised when an evdev rumble device cannot be opened or driven."""


class _FFTrigger(ctypes.Structure):
    _fields_ = [
        ("button", ctypes.c_uint16),
        ("interval", ctypes.c_uint16),
    ]


class _FFReplay(ctypes.Structure):
    _fields_ = [
        ("length", ctypes.c_uint16),
        ("delay", ctypes.c_uint16),
    ]


class _FFRumble(ctypes.Structure):
    _fields_ = [
        ("strong_magnitude", ctypes.c_uint16),
        ("weak_magnitude", ctypes.c_uint16),
    ]


class _FFEffectUnion(ctypes.Union):
    # The kernel struct's largest member is pointer-aligned, leaving two bytes
    # of padding between replay (ends at 14) and the union (starts at 16).
    _fields_ = [
        ("rumble", _FFRumble),
        ("raw", ctypes.c_ubyte * 32),
    ]


class FFEffect(ctypes.Structure):
    """Layout-compatible Linux ``struct ff_effect`` (48 bytes on x86-64)."""

    _fields_ = [
        ("type", ctypes.c_uint16),
        ("id", ctypes.c_int16),
        ("direction", ctypes.c_uint16),
        ("trigger", _FFTrigger),
        ("replay", _FFReplay),
        ("_pad", ctypes.c_uint16),
        ("u", _FFEffectUnion),
    ]


def parse_ff_capability(text: str) -> bool:
    """Return whether sysfs ``capabilities/ff`` contains the FF_RUMBLE bit (80)."""
    for word_index, word in enumerate(reversed(text.split())):
        try:
            bits = int(word, 16)
        except ValueError:
            return False
        low_bit = word_index * 64
        if low_bit <= FF_RUMBLE < low_bit + 64:
            return bool(bits & (1 << (FF_RUMBLE - low_bit)))
    return False


def _event_dirs(sys_root: Path) -> list[Path]:
    # Callers normally pass /sys/class/input; also accept a sysfs root whose
    # input/ subdirectory holds the event links.
    candidates = [p for p in sys_root.glob("event*") if p.is_dir()]
    input_dir = sys_root / "input"
    if input_dir.is_dir():
        candidates.extend(p for p in input_dir.glob("event*") if p.is_dir())

    def _number(path: Path) -> int:
        try:
            return int(path.name[5:])
        except ValueError:
            return 10**9

    return sorted(candidates, key=_number)


def find_rumble_device(
    sys_root: Path = Path("/sys/class/input"),
    dev_root: Path = Path("/dev/input"),
) -> str | None:
    """Find a writable evdev node supporting FF_RUMBLE.

    Prefers a device whose name contains ``X-Box 360 pad``; otherwise returns
    the first writable FF_RUMBLE device. Returns ``None`` when none qualifies.
    """
    first_writable: str | None = None
    for event_dir in _event_dirs(Path(sys_root)):
        device_dir = event_dir / "device"
        try:
            ff_text = (device_dir / "capabilities" / "ff").read_text()
        except OSError:
            continue
        if not parse_ff_capability(ff_text):
            continue
        dev_path = Path(dev_root) / event_dir.name
        if not dev_path.exists() or not os.access(dev_path, os.W_OK):
            continue
        try:
            name = (device_dir / "name").read_text().strip()
        except OSError:
            name = ""
        if _XBOX_NAME_FRAGMENT in name:
            return str(dev_path)
        if first_writable is None:
            first_writable = str(dev_path)
    return first_writable


def _clamp_pct(value: int) -> int:
    return max(0, min(100, int(value)))


class FFDevice:
    """Drive one evdev device through FF_RUMBLE force-feedback effects."""

    def __init__(self, path: str):
        self.path = path
        self._fd: int | None = None
        self._effect_id: int | None = None
        try:
            self._fd = os.open(path, os.O_RDWR | os.O_NONBLOCK)
        except OSError as exc:
            raise RumbleDeviceError(f"open {path}: {exc}") from exc

    def _write_event(self, value: int) -> None:
        effect_id = 0 if self._effect_id is None else self._effect_id
        event = _INPUT_EVENT.pack(0, 0, EV_FF, effect_id, value)
        os.write(self._fd, event)

    def _stop_playback(self) -> None:
        if self._fd is None or self._effect_id is None:
            return
        try:
            self._write_event(0)
        except OSError:
            pass

    def _close_fd(self) -> None:
        fd = self._fd
        self._fd = None
        self._effect_id = None
        if fd is None:
            return
        try:
            os.close(fd)
        except OSError:
            pass

    def set_rumble(
        self, strong_pct: int, weak_pct: int, duration_ms: int = 120
    ) -> None:
        """Upload/update and play an FF_RUMBLE effect; ``(0, 0)`` stops it."""
        if self._fd is None:
            raise RumbleDeviceError("FFDevice is closed")
        strong_pct = _clamp_pct(strong_pct)
        weak_pct = _clamp_pct(weak_pct)
        try:
            if strong_pct == 0 and weak_pct == 0:
                if self._effect_id is not None:
                    self._write_event(0)
                return
            effect = FFEffect()
            effect.type = FF_RUMBLE
            effect.id = -1 if self._effect_id is None else self._effect_id
            effect.direction = 0
            effect.trigger.button = 0
            effect.trigger.interval = 0
            effect.replay.length = int(duration_ms)
            effect.replay.delay = 0
            effect.u.rumble.strong_magnitude = int(
                round(strong_pct * 65535 / 100)
            )
            effect.u.rumble.weak_magnitude = int(round(weak_pct * 65535 / 100))
            buf = bytearray(effect)
            fcntl.ioctl(self._fd, EVIOCSFF, buf, True)
            self._effect_id = struct.unpack_from("<h", buf, 2)[0]
            self._write_event(1)
        except OSError as exc:
            self._stop_playback()
            self._close_fd()
            raise RumbleDeviceError(
                f"evdev FF_RUMBLE failed for {self.path}: {exc}"
            ) from exc

    def close(self) -> None:
        """Stop playback and close the device; safe to call repeatedly."""
        if self._fd is None:
            return
        self._stop_playback()
        self._close_fd()
