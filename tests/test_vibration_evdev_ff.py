import ctypes, struct, sys, tempfile, unittest
from pathlib import Path
from unittest import mock
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import vibration.evdev_ff as ff

class EvdevTests(unittest.TestCase):
    def test_parse_ff_capability(self):
        self.assertTrue(ff.parse_ff_capability("10000 0"))
        self.assertFalse(ff.parse_ff_capability("0 0"))
        self.assertFalse(ff.parse_ff_capability(""))

    def test_find_device_prefers_xbox_and_requires_ff(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); sysr = root/"sys"; devr = root/"dev"
            (devr).mkdir(parents=True)
            def mk(n, name, ffcap, writable=True):
                base = sysr/"input"/f"event{n}"/"device"
                (base/"capabilities").mkdir(parents=True)
                (base/"name").write_text(name)
                (base/"capabilities"/"ff").write_text(ffcap)
                p = devr/f"event{n}"
                p.write_text("")
                return p
            mk(4, "Valve Software Steam Controller", "0 0")
            mk(10, "Microsoft X-Box 360 pad 0", "10000 0")
            self.assertEqual(ff.find_rumble_device(sysr, devr), str(devr/"event10"))
            (sysr/"input"/"event10"/"device"/"capabilities"/"ff").write_text("0 0")
            self.assertIsNone(ff.find_rumble_device(sysr, devr))

    def test_effect_layout_and_upload_play(self):
        self.assertEqual(ctypes.sizeof(ff.FFEffect), 48)
        self.assertEqual(ff.EVIOCSFF, 0x40304580)
        effects = []
        events = []
        def fake_ioctl(fd, req, buf, mutate=False):
            if req == ff.EVIOCSFF:
                data = bytes(buf)
                eff_id = struct.unpack_from("<h", data, 2)[0]
                if eff_id == -1:
                    eff_id = 7
                    if mutate:
                        struct.pack_into("<h", buf, 2, eff_id)
                length = struct.unpack_from("<H", data, 10)[0]
                strong, weak = struct.unpack_from("<HH", data, 16)
                effects.append((eff_id, length, strong, weak))
            return 0
        def fake_write(fd, data):
            events.append(data); return len(data)
        with mock.patch.object(ff.os, "open", return_value=12), \
             mock.patch.object(ff.fcntl, "ioctl", side_effect=fake_ioctl), \
             mock.patch.object(ff.os, "write", side_effect=fake_write), \
             mock.patch.object(ff.os, "close"):
            dev = ff.FFDevice("/dev/input/event10")
            dev.set_rumble(50, 25)
            self.assertEqual(effects[0], (7, 120, 32768, 16384))
            self.assertEqual(len(events[0]), 24)
            self.assertEqual(struct_unpack_ff(events[0]), (ff.EV_FF, 7, 1))
            dev.set_rumble(0, 0)
            self.assertEqual(struct_unpack_ff(events[-1]), (ff.EV_FF, 7, 0))
            dev.close()

class EvdevExtraTests(unittest.TestCase):
    def test_ff_effect_offsets(self):
        eff = ff.FFEffect()
        self.assertEqual(ff.FFEffect.type.offset, 0)
        self.assertEqual(ff.FFEffect.id.offset, 2)
        self.assertEqual(ff.FFEffect.direction.offset, 4)
        self.assertEqual(ff.FFEffect.replay.offset, 10)
        self.assertEqual(ff.FFEffect.u.offset, 16)
        self.assertEqual(ff._FFRumble.strong_magnitude.offset, 0)
        self.assertEqual(ff._FFRumble.weak_magnitude.offset, 2)
        self.assertEqual(ff.FFEffect.u.offset + ff._FFRumble.strong_magnitude.offset, 16)
        self.assertEqual(ff.FFEffect.u.offset + ff._FFRumble.weak_magnitude.offset, 18)
        self.assertEqual(eff.replay.length, 0)
        self.assertEqual(ff.EVIOCRMFF, 0x40044581)

    def test_find_device_falls_back_to_first_writable_ff(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); sysr = root/"sys"; devr = root/"dev"
            devr.mkdir(parents=True)
            for n, name, cap in [
                (2, "Keyboard", "0 0"),
                (7, "Some Pad", "10000 0"),
                (11, "Another Pad", "10000 0"),
            ]:
                base = sysr/"input"/f"event{n}"/"device"
                (base/"capabilities").mkdir(parents=True)
                (base/"name").write_text(name)
                (base/"capabilities"/"ff").write_text(cap)
                (devr/f"event{n}").write_text("")
            self.assertEqual(ff.find_rumble_device(sysr, devr), str(devr/"event7"))
            # Missing dev node is skipped.
            (devr/"event7").unlink()
            self.assertEqual(ff.find_rumble_device(sysr, devr), str(devr/"event11"))

    def test_find_device_skips_unwritable_node(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); sysr = root/"sys"; devr = root/"dev"
            devr.mkdir(parents=True)
            base = sysr/"input"/"event10"/"device"
            (base/"capabilities").mkdir(parents=True)
            (base/"name").write_text("Microsoft X-Box 360 pad 0")
            (base/"capabilities"/"ff").write_text("10000 0")
            (devr/"event10").write_text("")
            with mock.patch.object(ff.os, "access", return_value=False):
                self.assertIsNone(ff.find_rumble_device(sysr, devr))

    def test_device_without_capability_file_is_skipped(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d); sysr = root/"sys"; devr = root/"dev"
            devr.mkdir(parents=True)
            base = sysr/"input"/"event3"/"device"
            base.mkdir(parents=True)
            (base/"name").write_text("Broken Pad")
            (devr/"event3").write_text("")
            self.assertIsNone(ff.find_rumble_device(sysr, devr))

    def _patched_device(self, ioctl_side_effect=None, write_side_effect=None):
        return (
            mock.patch.object(ff.os, "open", return_value=12),
            mock.patch.object(ff.fcntl, "ioctl", side_effect=ioctl_side_effect or (lambda *a: 0)),
            mock.patch.object(ff.os, "write", side_effect=write_side_effect or (lambda fd, data: len(data))),
            mock.patch.object(ff.os, "close"),
        )

    def test_update_reuses_effect_id_and_clamps(self):
        effects = []
        events = []
        def fake_ioctl(fd, req, buf, mutate=False):
            eff_id = struct.unpack_from("<h", bytes(buf), 2)[0]
            if eff_id == -1:
                eff_id = 9
                if mutate:
                    struct.pack_into("<h", buf, 2, eff_id)
            strong, weak = struct.unpack_from("<HH", bytes(buf), 16)
            effects.append((eff_id, strong, weak))
            return 0
        def fake_write(fd, data):
            events.append(data)
            return len(data)
        p_open, p_ioctl, p_write, p_close = self._patched_device(fake_ioctl, fake_write)
        with p_open, p_ioctl, p_write, p_close:
            dev = ff.FFDevice("/dev/input/event10")
            dev.set_rumble(150, -5, 80)
            self.assertEqual(effects[0], (9, 65535, 0))
            self.assertEqual(struct_unpack_ff(events[0]), (ff.EV_FF, 9, 1))
            dev.set_rumble(10, 20, 50)
            self.assertEqual(effects[1], (9, 6554, 13107))
            # effect id reused, no new -1 upload
            self.assertEqual(len(effects), 2)

    def test_close_is_idempotent_and_stops(self):
        events = []
        closed = []
        def fake_ioctl(fd, req, buf, mutate=False):
            if req == ff.EVIOCSFF and struct.unpack_from("<h", bytes(buf), 2)[0] == -1:
                struct.pack_into("<h", buf, 2, 3)
            return 0
        def fake_write(fd, data):
            events.append(data)
            return len(data)
        p_open, p_ioctl, p_write, p_close = self._patched_device(fake_ioctl, fake_write)
        with p_open, p_ioctl, p_write, p_close as mock_close:
            mock_close.side_effect = lambda fd: closed.append(fd)
            dev = ff.FFDevice("/dev/input/event10")
            dev.set_rumble(40, 20)
            dev.close()
            dev.close()
            self.assertEqual(closed, [12])
            self.assertEqual(struct_unpack_ff(events[-1]), (ff.EV_FF, 3, 0))

    def test_ioctl_failure_stops_closes_and_raises(self):
        events = []
        closed = []
        calls = {"n": 0}
        def fake_ioctl(fd, req, buf, mutate=False):
            calls["n"] += 1
            if calls["n"] == 1:
                struct.pack_into("<h", buf, 2, 5)
                return 0
            if calls["n"] == 2:
                # Second upload (update) fails after a successful first pulse.
                struct.pack_into("<h", buf, 2, 5)
                raise OSError(19, "No such device")
            return 0
        def fake_write(fd, data):
            events.append(data)
            return len(data)
        p_open, p_ioctl, p_write, p_close = self._patched_device(fake_ioctl, fake_write)
        with p_open, p_ioctl, p_write, p_close as mock_close:
            mock_close.side_effect = lambda fd: closed.append(fd)
            dev = ff.FFDevice("/dev/input/event10")
            dev.set_rumble(40, 20)
            with self.assertRaises(ff.RumbleDeviceError):
                dev.set_rumble(30, 10)
            self.assertEqual(struct_unpack_ff(events[-1]), (ff.EV_FF, 5, 0))
            self.assertEqual(closed, [12])
            with self.assertRaises(ff.RumbleDeviceError):
                dev.set_rumble(10, 10)

    def test_write_failure_still_attempts_stop_and_close(self):
        events = []
        closed = []
        writes = {"n": 0}
        def fake_ioctl(fd, req, buf, mutate=False):
            if struct.unpack_from("<h", bytes(buf), 2)[0] == -1:
                struct.pack_into("<h", buf, 2, 4)
            return 0
        def fake_write(fd, data):
            writes["n"] += 1
            if writes["n"] == 1:
                raise OSError(5, "I/O error")
            events.append(data)
            return len(data)
        p_open, p_ioctl, p_write, p_close = self._patched_device(fake_ioctl, fake_write)
        with p_open, p_ioctl, p_write, p_close as mock_close:
            mock_close.side_effect = lambda fd: closed.append(fd)
            dev = ff.FFDevice("/dev/input/event10")
            with self.assertRaises(ff.RumbleDeviceError):
                dev.set_rumble(40, 20)
            self.assertEqual(struct_unpack_ff(events[-1]), (ff.EV_FF, 4, 0))
            self.assertEqual(closed, [12])

    def test_open_failure_raises_rumble_device_error(self):
        with mock.patch.object(ff.os, "open", side_effect=PermissionError(13, "denied")):
            with self.assertRaises(ff.RumbleDeviceError):
                ff.FFDevice("/dev/input/event10")

def struct_unpack_ff(data):
    import struct
    _, _, typ, code, val = struct.unpack("<qqHHi", data)
    return typ, code, val

if __name__ == "__main__":
    unittest.main()
