import fcntl
import os
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import vibration.steamdeck_hidraw as sd


class SteamDeckHidrawTests(unittest.TestCase):
    def test_report_layout_and_clamping(self):
        raw = sd.build_rumble_report(50, 25)
        self.assertEqual(len(raw), 65)
        self.assertEqual(raw[0], 0x00)
        self.assertEqual(raw[1], 0xEB)
        self.assertEqual(raw[2], 9)
        self.assertEqual(raw[3], 0)
        self.assertEqual(struct.unpack_from("<H", raw, 4)[0], 0)
        self.assertEqual(struct.unpack_from("<H", raw, 6)[0], 32768)
        self.assertEqual(struct.unpack_from("<H", raw, 8)[0], 16384)
        self.assertEqual(raw[10], 2)
        self.assertEqual(raw[11], 0)
        hi = sd.build_rumble_report(150, -5)
        self.assertEqual(struct.unpack_from("<H", hi, 6)[0], 65535)
        self.assertEqual(struct.unpack_from("<H", hi, 8)[0], 0)

    def test_find_device_selects_input2_only(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            sysr = root / "sys"
            devr = root / "dev"
            devr.mkdir()
            def mk(name, uevent):
                base = sysr / name / "device"
                base.mkdir(parents=True)
                (base / "uevent").write_text(uevent + "\n")
                (devr / name).write_text("")
            mk("hidraw0", "DRIVER=hid-steam\nHID_ID=0003:000028DE:00001205\nHID_PHYS=usb-1/input0")
            mk("hidraw2", "DRIVER=hid-multitouch\nHID_ID=0018:00002808:00001015\nHID_PHYS=i2c/input0")
            mk("hidraw3", "DRIVER=hid-steam\nHID_ID=0003:000028DE:00001205\nHID_PHYS=usb-1/input2")
            self.assertEqual(
                sd.find_steamdeck_hidraw_device(sysr, devr),
                str(devr / "hidraw3"),
            )
            (sysr / "hidraw3" / "device" / "uevent").write_text(
                "HID_ID=0003:000028DE:00001205\nHID_PHYS=usb-1/input0\n"
            )
            self.assertIsNone(sd.find_steamdeck_hidraw_device(sysr, devr))

    def test_set_rumble_and_close_use_feature_report(self):
        calls = []
        closed = []
        def fake_ioctl(fd, req, buf, mutate=False):
            calls.append((fd, req, bytes(buf)))
            return 0
        with mock.patch.object(sd.os, "open", return_value=12), \
             mock.patch.object(sd.fcntl, "ioctl", side_effect=fake_ioctl), \
             mock.patch.object(sd.os, "close", side_effect=closed.append):
            dev = sd.SteamDeckHidrawDevice("/dev/hidraw3")
            dev.set_rumble(50, 25)
            self.assertEqual(len(calls), 1)
            self.assertEqual(calls[0][0], 12)
            self.assertEqual(calls[0][1], sd.HIDIOCSFEATURE_65)
            self.assertEqual(len(calls[0][2]), 65)
            self.assertEqual(struct.unpack_from("<H", calls[0][2], 6)[0], 32768)
            dev.close()
            self.assertEqual(len(calls), 2)
            self.assertEqual(struct.unpack_from("<H", calls[1][2], 6)[0], 0)
            self.assertEqual(struct.unpack_from("<H", calls[1][2], 8)[0], 0)
            self.assertEqual(closed, [12])
            dev.close()
            self.assertEqual(len(calls), 2)
            self.assertEqual(closed, [12])

    def test_ioctl_error_closes_and_raises(self):
        with mock.patch.object(sd.os, "open", return_value=12), \
             mock.patch.object(sd.fcntl, "ioctl", side_effect=OSError("boom")), \
             mock.patch.object(sd.os, "close") as close_mock:
            dev = sd.SteamDeckHidrawDevice("/dev/hidraw3")
            with self.assertRaises(sd.RumbleDeviceError):
                dev.set_rumble(50, 25)
            self.assertTrue(close_mock.called)


if __name__ == "__main__":
    unittest.main()
