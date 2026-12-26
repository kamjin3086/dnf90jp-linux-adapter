import socket, subprocess, sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import vibration.daemon as daemon_mod
from vibration.config import VibrationConfig
from vibration.daemon import NullBackend, VibrationDaemon
from vibration.evdev_ff import RumbleDeviceError
from vibration.protocol import encode_packet, VibPacket, VEV_FONT, FONT_FLAG_PLAYER_ATTACK

REPO_ROOT = Path(__file__).resolve().parents[1]


def free_udp_port():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


class FakeBackend:
    def __init__(self): self.calls = []
    def set_rumble(self, strong, weak): self.calls.append((strong, weak))
    def close(self): pass


class DaemonTests(unittest.TestCase):
    def setUp(self):
        self.srv = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.srv.bind(("127.0.0.1", 0)); self.srv.setblocking(False)
        self.port = self.srv.getsockname()[1]
        self.cli = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        cfg = VibrationConfig(hit_gain=1.0, hit_duration_ms=100, hit_throttle_ms=0,
                              pulse_refresh_ms=15)
        self.backend = FakeBackend()
        self.daemon = VibrationDaemon(cfg, self.backend, sock=self.srv)
        self.daemon.sock = self.srv
    def tearDown(self):
        self.srv.close(); self.cli.close()
    def test_udp_packet_drives_backend_and_decays(self):
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(self.backend.calls[-1], (55, 100))
        self.assertEqual(self.daemon.step(50.0), (28, 50))
        self.assertEqual(self.daemon.step(100.0), (0, 0))
        self.assertEqual(self.backend.calls[-1], (0, 0))
        self.assertEqual(self.daemon.received_packets, 1)
    def test_bad_packet_ignored_and_no_backend_error(self):
        self.cli.sendto(b"bad", ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (0, 0))
        self.assertEqual(self.daemon.bad_packets, 1)
    def test_backend_error_disables_backend(self):
        class Bad:
            def set_rumble(self, s, w): raise OSError("ioctl failed")
        self.daemon.backend = Bad()
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(self.daemon.backend_errors, 1)
        self.assertEqual(self.daemon.step(20.0), (44, 80))  # 无 backend 也不崩溃

    def test_null_backend_records_last_output(self):
        backend = NullBackend()
        backend.set_rumble(12, 34)
        self.assertEqual(backend.last, (12, 34))
        backend.close()

    def test_unchanged_output_does_not_rewrite_backend(self):
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(len(self.backend.calls), 1)
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(len(self.backend.calls), 1)

    def test_step_processes_at_most_64_datagrams(self):
        for seq in range(70):
            self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, seq)),
                            ("127.0.0.1", self.port))
        self.daemon.step(0.0)
        self.assertEqual(self.daemon.received_packets, 64)
        self.daemon.step(0.0)
        self.assertEqual(self.daemon.received_packets, 70)

    def test_oversized_datagram_is_rejected(self):
        self.cli.sendto(b"V1B\x00" + b"x" * 100, ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (0, 0))
        self.assertEqual(self.daemon.bad_packets, 1)
        self.assertEqual(self.daemon.received_packets, 0)

    def test_backend_error_disables_without_further_backend_calls(self):
        class Bad:
            def __init__(self):
                self.calls = []
            def set_rumble(self, s, w):
                self.calls.append((s, w))
                raise RumbleDeviceError("ioctl failed")
        bad = Bad()
        self.daemon.backend = bad
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        self.assertEqual(self.daemon.step(0.0), (55, 100))
        self.assertEqual(self.daemon.backend_errors, 1)
        self.assertIsNone(self.daemon.backend)
        self.assertEqual(bad.calls, [(55, 100)])
        self.assertEqual(self.daemon.step(20.0), (44, 80))
        self.assertEqual(bad.calls, [(55, 100)])
        self.assertEqual(self.daemon.backend_errors, 1)


    def test_refresh_backend_resends_while_nonzero_at_refresh_interval(self):
        class RefreshBackend(FakeBackend):
            refresh_interval_ms = 40
        backend = RefreshBackend()
        self.daemon.backend = backend
        with mock.patch.object(self.daemon.engine, "render", return_value=(30, 40)):
            self.assertEqual(self.daemon.step(0.0), (30, 40))
            self.daemon.step(15.0)
            self.daemon.step(39.0)
            self.daemon.step(40.0)
        self.assertEqual(backend.calls, [(30, 40), (30, 40)])
        with mock.patch.object(self.daemon.engine, "render", return_value=(0, 0)):
            self.daemon.step(50.0)
        self.assertEqual(backend.calls[-1], (0, 0))

    def test_open_backend_prefers_steamdeck_hidraw(self):
        fake = object()
        with mock.patch.object(
            daemon_mod, "find_steamdeck_hidraw_device", return_value="/dev/hidraw3"
        ), mock.patch.object(
            daemon_mod, "SteamDeckHidrawDevice", return_value=fake
        ) as hid_cls, mock.patch.object(
            daemon_mod, "find_rumble_device"
        ) as ev_find:
            self.assertIs(daemon_mod._open_backend("auto"), fake)
        hid_cls.assert_called_once_with("/dev/hidraw3")
        ev_find.assert_not_called()

    def test_open_backend_falls_back_to_evdev_ff(self):
        fake = object()
        with mock.patch.object(
            daemon_mod, "find_steamdeck_hidraw_device", return_value=None
        ), mock.patch.object(
            daemon_mod, "find_rumble_device", return_value="/dev/input/event10"
        ), mock.patch.object(
            daemon_mod, "FFDevice", return_value=fake
        ) as ff_cls:
            self.assertIs(daemon_mod._open_backend("auto"), fake)
        ff_cls.assert_called_once_with("/dev/input/event10")

    def test_open_backend_hidraw_explicit_path(self):
        fake = object()
        with mock.patch.object(
            daemon_mod, "SteamDeckHidrawDevice", return_value=fake
        ) as hid_cls:
            self.assertIs(daemon_mod._open_backend("/dev/hidraw3"), fake)
        hid_cls.assert_called_once_with("/dev/hidraw3")

    def test_second_daemon_cannot_bind_same_port(self):
        port = free_udp_port()
        cfg = VibrationConfig(port=port)
        first = VibrationDaemon(cfg, NullBackend())
        try:
            with self.assertRaises(OSError):
                VibrationDaemon(cfg, NullBackend())
        finally:
            first.shutdown()

    def test_run_forever_stops_and_closes_on_stop_requested(self):
        recorder = FakeBackend()
        daemon = VibrationDaemon(self.daemon.config, recorder, sock=self.srv)
        self.cli.sendto(encode_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1)),
                        ("127.0.0.1", self.port))
        daemon.run_forever(stop_requested=lambda: len(recorder.calls) >= 1)
        self.assertEqual(daemon.received_packets, 1)
        self.assertEqual(recorder.calls[0], (55, 100))
        self.assertEqual(recorder.calls[-1], (0, 0))
        self.assertEqual(self.srv.fileno(), -1)


class CliTests(unittest.TestCase):
    def test_script_help_works_from_arbitrary_cwd(self):
        with tempfile.TemporaryDirectory() as d:
            proc = subprocess.run(
                [sys.executable, str(REPO_ROOT / "vibration" / "daemon.py"), "--help"],
                cwd=d, capture_output=True, text=True, timeout=10,
            )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("--dry-run", proc.stdout)
        self.assertIn("--idle-exit", proc.stdout)

    def test_module_invocation_help(self):
        proc = subprocess.run(
            [sys.executable, "-m", "vibration.daemon", "--help"],
            cwd=REPO_ROOT, capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("--log-file", proc.stdout)

    def test_dry_run_creates_log_and_idle_exits(self):
        port = free_udp_port()
        with tempfile.TemporaryDirectory() as d:
            log = Path(d) / "vib.log"
            proc = subprocess.run(
                [sys.executable, str(REPO_ROOT / "vibration" / "daemon.py"),
                 "--dry-run", "--port", str(port), "--log-file", str(log),
                 "--idle-exit", "0.1"],
                cwd=d, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertNotIn("Traceback", proc.stderr)
            self.assertTrue(log.exists())
            text = log.read_text(encoding="utf-8")
        self.assertIn("dry-run", text)
        self.assertIn("stopped", text)

    def test_missing_explicit_device_returns_zero_and_logs(self):
        port = free_udp_port()
        with tempfile.TemporaryDirectory() as d:
            log = Path(d) / "vib.log"
            proc = subprocess.run(
                [sys.executable, str(REPO_ROOT / "vibration" / "daemon.py"),
                 "--device", "/dev/input/definitely-missing-event",
                 "--port", str(port), "--log-file", str(log)],
                cwd=d, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertNotIn("Traceback", proc.stderr)
            text = log.read_text(encoding="utf-8")
        self.assertIn("device", text.lower())

    def test_malformed_config_exits_cleanly_without_traceback(self):
        port = free_udp_port()
        with tempfile.TemporaryDirectory() as d:
            bad = Path(d) / "bad.toml"
            bad.write_text('[vibration]\nport = "not-an-int"\n', encoding="utf-8")
            log = Path(d) / "vib.log"
            proc = subprocess.run(
                [sys.executable, str(REPO_ROOT / "vibration" / "daemon.py"),
                 "--config", str(bad), "--dry-run", "--port", str(port),
                 "--log-file", str(log)],
                cwd=d, capture_output=True, text=True, timeout=10,
            )
            self.assertNotEqual(proc.returncode, 0)
            self.assertNotIn("Traceback", proc.stderr)
            text = log.read_text(encoding="utf-8")
        self.assertNotIn("Traceback", text)
        self.assertIn("config", text.lower())


if __name__ == "__main__":
    unittest.main()
