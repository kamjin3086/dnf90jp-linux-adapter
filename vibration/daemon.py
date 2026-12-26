"""Host-side UDP vibration daemon for 90JP on Steam Deck.

Runs on the host (as the ``deck`` user), receives 16-byte event datagrams
from the in-game DLL on 127.0.0.1:47990, maps them to dual-motor pulses and
drives a Linux evdev FF_RUMBLE device. Any device/IO failure stops the motors
and disables output quietly so the game is never affected.
"""

import argparse
import dataclasses
import logging
import math
import signal
import socket
import sys
import threading
import time
from collections.abc import Callable
from pathlib import Path

if __package__ in (None, ""):
    _REPO_ROOT = Path(__file__).resolve().parents[1]
    if str(_REPO_ROOT) not in sys.path:
        sys.path.insert(0, str(_REPO_ROOT))

from vibration.config import VibrationConfig, load_config
from vibration.evdev_ff import FFDevice, RumbleDeviceError, find_rumble_device
from vibration.mapping import HapticEngine
from vibration.steamdeck_hidraw import (
    SteamDeckHidrawDevice,
    find_steamdeck_hidraw_device,
)
from vibration.protocol import decode_packet

_MAX_DATAGRAMS_PER_STEP = 64
_MAX_DATAGRAM_BYTES = 64
_STATS_INTERVAL_MS = 5000.0

logger = logging.getLogger(__name__)
logger.addHandler(logging.NullHandler())


class NullBackend:
    """No-op backend used by ``--dry-run`` and tests."""

    def __init__(self) -> None:
        self.last: tuple[int, int] = (0, 0)

    def set_rumble(self, strong: int, weak: int) -> None:
        self.last = (int(strong), int(weak))

    def close(self) -> None:
        pass


def _safe_stop_close(backend: object) -> None:
    """Best-effort stop and close; never let a failing backend propagate."""
    try:
        backend.set_rumble(0, 0)
    except Exception:
        pass
    close = getattr(backend, "close", None)
    if close is not None:
        try:
            close()
        except Exception:
            pass


class VibrationDaemon:
    """Receive events, render haptics and push changes to a backend."""

    def __init__(
        self,
        config: VibrationConfig,
        backend: object,
        sock: socket.socket | None = None,
    ) -> None:
        self.config = config
        self.engine = HapticEngine(config)
        self._backend = backend
        self.received_packets = 0
        self.bad_packets = 0
        self.backend_errors = 0
        self._last_output: tuple[int, int] = (0, 0)
        self._last_send_ms: float | None = None
        self._last_event: tuple[int, int] | None = None
        if sock is None:
            sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            try:
                sock.bind(("127.0.0.1", config.port))
            except OSError:
                sock.close()
                raise
        self.sock = sock
        self.sock.setblocking(False)

    @property
    def backend(self) -> object:
        return self._backend

    @backend.setter
    def backend(self, value: object) -> None:
        self._backend = value

    def step(self, now_ms: float) -> tuple[int, int]:
        """Drain up to 64 pending datagrams and return the current output."""
        for _ in range(_MAX_DATAGRAMS_PER_STEP):
            try:
                data, _addr = self.sock.recvfrom(_MAX_DATAGRAM_BYTES)
            except (BlockingIOError, socket.timeout):
                break
            packet = decode_packet(data)
            if packet is None:
                self.bad_packets += 1
                continue
            self.received_packets += 1
            self._last_event = (packet.kind, packet.count)
            accepted_before = self.engine.accepted_count
            self.engine.on_packet(packet, now_ms)
            if self.engine.accepted_count > accepted_before:
                logger.debug(
                    "event kind=%d count=%d accepted=%d",
                    packet.kind,
                    packet.count,
                    self.engine.accepted_count,
                )

        strong, weak = self.engine.render(now_ms)
        output = (strong, weak)
        backend = self._backend
        refresh_ms = int(getattr(backend, "refresh_interval_ms", 0) or 0)
        changed = output != self._last_output
        refresh_due = (
            output != (0, 0)
            and refresh_ms > 0
            and (
                self._last_send_ms is None
                or now_ms - self._last_send_ms >= refresh_ms
            )
        )
        if changed or refresh_due:
            if backend is not None:
                try:
                    backend.set_rumble(strong, weak)
                    self._last_send_ms = now_ms
                except (RumbleDeviceError, OSError) as exc:
                    self.backend_errors += 1
                    self._backend = None
                    logger.warning(
                        "backend error; vibration disabled: %s", exc
                    )
            if changed:
                self._last_output = output
        return output

    def shutdown(self) -> None:
        """Stop the motors, close the backend and close the socket."""
        backend = self._backend
        self._backend = None
        if backend is not None:
            _safe_stop_close(backend)
        try:
            self.sock.close()
        except OSError:
            pass

    def _log_stats(self, label: str) -> None:
        last_event = self._last_event
        event_text = "-" if last_event is None else f"{last_event[0]}/{last_event[1]}"
        logger.info(
            "%s received=%d bad=%d accepted=%d throttled=%d output=%d/%d last_event=%s",
            label,
            self.received_packets,
            self.bad_packets,
            self.engine.accepted_count,
            self.engine.throttled_count,
            self._last_output[0],
            self._last_output[1],
            event_text,
        )

    def run_forever(self, stop_requested: Callable[[], bool] | None = None) -> None:
        """Poll according to ``pulse_refresh_ms`` until stopped or terminated."""
        self.sock.settimeout(self.config.pulse_refresh_ms / 1000.0)
        previous_sigterm = None
        sigterm_installed = False
        signal_stop = False

        if threading.current_thread() is threading.main_thread():
            def _handle_sigterm(signum, frame):
                nonlocal signal_stop
                signal_stop = True

            try:
                previous_sigterm = signal.signal(signal.SIGTERM, _handle_sigterm)
                sigterm_installed = True
            except (ValueError, OSError):
                sigterm_installed = False

        last_stats_ms = time.monotonic() * 1000.0
        try:
            while True:
                if signal_stop:
                    break
                if stop_requested is not None and stop_requested():
                    break
                now_ms = time.monotonic() * 1000.0
                self.step(now_ms)
                if now_ms - last_stats_ms >= _STATS_INTERVAL_MS:
                    self._log_stats("stats")
                    last_stats_ms = now_ms
        except KeyboardInterrupt:
            pass
        except OSError as exc:
            logger.warning("daemon I/O error: %s", exc)
        finally:
            self._log_stats("final stats")
            logger.info(
                "stopped received=%d bad=%d backend_errors=%d",
                self.received_packets,
                self.bad_packets,
                self.backend_errors,
            )
            self.shutdown()
            if sigterm_installed and previous_sigterm is not None:
                try:
                    signal.signal(signal.SIGTERM, previous_sigterm)
                except (ValueError, OSError):
                    pass


def _port_type(value: str) -> int:
    try:
        port = int(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid port: {value!r}") from exc
    if not 1 <= port <= 65535:
        raise argparse.ArgumentTypeError(f"port out of range 1..65535: {port}")
    return port


def _idle_type(value: str) -> float:
    try:
        seconds = float(value)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid seconds: {value!r}") from exc
    if not math.isfinite(seconds) or seconds < 0:
        raise argparse.ArgumentTypeError(
            f"idle seconds must be >= 0: {value!r}"
        )
    return seconds


def _non_empty(value: str) -> str:
    if not value.strip():
        raise argparse.ArgumentTypeError("device must not be empty")
    return value


def _build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Host UDP vibration daemon for 90JP on Steam Deck",
    )
    parser.add_argument("--config", metavar="PATH", help="TOML config path")
    parser.add_argument("--port", type=_port_type, metavar="N", help="UDP port override")
    parser.add_argument(
        "--device",
        type=_non_empty,
        metavar="PATH|auto",
        help="evdev FF_RUMBLE device path or 'auto'",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="do not open an evdev device; log and render only",
    )
    parser.add_argument("--log-file", metavar="PATH", help="append log lines to PATH")
    parser.add_argument(
        "--idle-exit",
        type=_idle_type,
        metavar="SEC",
        help="exit after SEC without UDP packets",
    )
    return parser


def _configure_logging(
    log_file: str | None,
) -> tuple[logging.Handler, bool, int, OSError | None]:
    open_error: OSError | None = None
    if log_file:
        try:
            path = Path(log_file)
            path.parent.mkdir(parents=True, exist_ok=True)
            handler: logging.Handler = logging.FileHandler(
                path, mode="a", encoding="utf-8"
            )
        except OSError as exc:
            open_error = exc
            handler = logging.StreamHandler(sys.stderr)
    else:
        handler = logging.StreamHandler(sys.stderr)

    handler.setFormatter(
        logging.Formatter(
            "%(asctime)s %(levelname)s %(message)s",
            datefmt="%Y-%m-%d %H:%M:%S",
        )
    )
    old_level = logger.level
    old_propagate = logger.propagate
    logger.addHandler(handler)
    logger.setLevel(logging.INFO)
    logger.propagate = False
    return handler, old_propagate, old_level, open_error


def _restore_logging(
    handler: logging.Handler, old_propagate: bool, old_level: int
) -> None:
    logger.removeHandler(handler)
    handler.close()
    logger.setLevel(old_level)
    logger.propagate = old_propagate


def _open_backend(device: str) -> object | None:
    if device == "auto":
        try:
            hidraw_path = find_steamdeck_hidraw_device()
        except OSError as exc:
            logger.warning("Steam Deck hidraw discovery failed: %s", exc)
            hidraw_path = None
        if hidraw_path is not None:
            try:
                backend = SteamDeckHidrawDevice(hidraw_path)
            except (RumbleDeviceError, OSError) as exc:
                logger.warning(
                    "cannot open Steam Deck hidraw %s: %s; trying evdev FF",
                    hidraw_path,
                    exc,
                )
            else:
                logger.info("using Steam Deck hidraw device %s", hidraw_path)
                return backend
        try:
            path = find_rumble_device()
        except OSError as exc:
            logger.warning("rumble device discovery failed: %s", exc)
            return None
        if path is None:
            logger.warning(
                "no Steam Deck hidraw or FF_RUMBLE device found; exiting without vibration"
            )
            return None
        try:
            backend = FFDevice(path)
        except (RumbleDeviceError, OSError) as exc:
            logger.warning(
                "cannot open rumble device %s: %s; exiting without vibration",
                path,
                exc,
            )
            return None
        logger.info("using rumble device %s", path)
        return backend
    try:
        if str(device).startswith("/dev/hidraw"):
            backend = SteamDeckHidrawDevice(device)
        else:
            backend = FFDevice(device)
    except (RumbleDeviceError, OSError) as exc:
        logger.warning(
            "cannot open rumble device %s: %s; exiting without vibration",
            device,
            exc,
        )
        return None
    logger.info("using rumble device %s", device)
    return backend


def main(argv: list[str] | None = None) -> int:
    parser = _build_parser()
    args = parser.parse_args(argv)
    handler, old_propagate, old_level, open_error = _configure_logging(args.log_file)
    try:
        if open_error is not None:
            logger.warning(
                "cannot open log file %s: %s; logging to stderr",
                args.log_file,
                open_error,
            )

        try:
            config = load_config(args.config)
        except (OSError, ValueError) as exc:
            logger.error("invalid config %s: %s", args.config, exc)
            return 2

        overrides: dict[str, object] = {}
        if args.port is not None:
            overrides["port"] = args.port
        if args.device is not None:
            overrides["device"] = args.device
        if overrides:
            config = dataclasses.replace(config, **overrides)

        if not config.enabled:
            logger.info("vibration disabled in config; exiting")
            return 0

        if args.dry_run:
            backend: object | None = NullBackend()
            logger.info("starting dry-run mode on 127.0.0.1:%d", config.port)
        else:
            backend = _open_backend(config.device)
            if backend is None:
                return 0
            logger.info("starting on 127.0.0.1:%d", config.port)

        try:
            daemon = VibrationDaemon(config, backend)
        except OSError as exc:
            logger.warning(
                "cannot bind UDP 127.0.0.1:%d: %s; exiting",
                config.port,
                exc,
            )
            _safe_stop_close(backend)
            return 1

        stop_state = {"requested": False}
        previous_sigterm = signal.getsignal(signal.SIGTERM)
        sigterm_installed = False
        if threading.current_thread() is threading.main_thread():
            def _handle_sigterm(signum, frame):
                stop_state["requested"] = True

            try:
                signal.signal(signal.SIGTERM, _handle_sigterm)
                sigterm_installed = True
            except (ValueError, OSError):
                sigterm_installed = False

        idle_exit = args.idle_exit
        idle_state = {"seen": 0, "last": time.monotonic()}

        def stop_requested() -> bool:
            if stop_state["requested"]:
                return True
            if idle_exit is None:
                return False
            total = daemon.received_packets + daemon.bad_packets
            now = time.monotonic()
            if total != idle_state["seen"] or daemon._last_output != (0, 0):
                idle_state["seen"] = total
                idle_state["last"] = now
            return now - idle_state["last"] >= idle_exit

        try:
            daemon.run_forever(stop_requested=stop_requested)
        except Exception as exc:
            logger.error("daemon failed: %s", exc)
            daemon.shutdown()
            return 1
        finally:
            if sigterm_installed:
                try:
                    signal.signal(signal.SIGTERM, previous_sigterm)
                except (ValueError, OSError):
                    pass
        return 0
    finally:
        _restore_logging(handler, old_propagate, old_level)


if __name__ == "__main__":
    raise SystemExit(main())
