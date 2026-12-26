import json
import struct
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from vibration.protocol import (
    DEFAULT_PORT,
    PACKET_SIZE,
    VibPacket,
    decode_packet,
    encode_packet,
)


class DLLContractTests(unittest.TestCase):
    def test_header_constants_match_python_protocol(self):
        h = (ROOT / "vibration/dll/src/transport_udp.h").read_text(encoding="utf-8")
        self.assertIn(f"#define VIB_UDP_PORT {DEFAULT_PORT}", h)
        self.assertIn(f"#define VIB_PACKET_SIZE {PACKET_SIZE}", h)
        self.assertIn("#define VIB_PACKET_MAGIC { 'V', '1', 'B', 0 }", h)

    def test_packet_layout_matches_dll_transport(self):
        # Python layout: <4sBBHII = magic, kind, strength, count, tick, seq.
        self.assertEqual(struct.calcsize("<4sBBHII"), PACKET_SIZE)
        raw = encode_packet(
            VibPacket(
                kind=0x12,
                strength=0x34,
                count=0x5678,
                tick=0x9ABCDEF0,
                seq=0x0F1E2D3C,
            )
        )
        expected = (
            b"V1B\x00"
            + bytes([0x12, 0x34, 0x78, 0x56])
            + bytes([0xF0, 0xDE, 0xBC, 0x9A])
            + bytes([0x3C, 0x2D, 0x1E, 0x0F])
        )
        self.assertEqual(raw, expected)
        self.assertEqual(decode_packet(expected), VibPacket(0x12, 0x34, 0x5678, 0x9ABCDEF0, 0x0F1E2D3C))

        # C transport must write the same little-endian field offsets.
        c = (ROOT / "vibration/dll/src/transport_udp.c").read_text(encoding="utf-8")
        self.assertIn("static const unsigned char magic[4] = VIB_PACKET_MAGIC;", c)
        self.assertIn("pkt[4] = (unsigned char)(type & 0xFFu);", c)
        self.assertIn("pkt[5] = (unsigned char)(strength & 0xFFu);", c)
        self.assertIn("pkt[6] = (unsigned char)(count16 & 0xFFu);", c)
        self.assertIn("pkt[7] = (unsigned char)((count16 >> 8) & 0xFFu);", c)
        self.assertIn("pkt[8 + i] = (unsigned char)((tick >> (8 * i)) & 0xFFu);", c)
        self.assertIn("pkt[12 + i] = (unsigned char)((g_seq >> (8 * i)) & 0xFFu);", c)

    def test_mod_metadata(self):
        root = json.loads((ROOT / "vibration/mod/version.json").read_text(encoding="utf-8"))
        sub = json.loads(
            (ROOT / "vibration/mod/collector/version.json").read_text(encoding="utf-8")
        )
        self.assertEqual(root["kind"], "collection")
        self.assertEqual(root["id"], "arad.deck-vibration")
        self.assertEqual(root["moduleOrder"], ["arad.deck-vibration.collector"])
        self.assertEqual(sub["kind"], "mod")
        self.assertEqual(sub["id"], "arad.deck-vibration.collector")
        self.assertEqual(sub["dll"]["entry"], "DfoVibrationDeck.dll")
        self.assertEqual(list((ROOT / "vibration" / "mod").rglob("*.arad.json")), [])

    def test_pack_mod_stages_only_the_three_expected_paths(self):
        script = (ROOT / "vibration/dll/pack-mod.sh").read_text(encoding="utf-8")
        self.assertIn(
            'zip -qr "$ZIP" version.json collector/version.json collector/DLL/DfoVibrationDeck.dll',
            script,
        )
        self.assertNotIn(".arad.json", script)
        staged_sources = sorted(
            p.relative_to(ROOT / "vibration/mod").as_posix()
            for p in (ROOT / "vibration/mod").rglob("*")
            if p.is_file()
        )
        self.assertEqual(staged_sources, ["collector/version.json", "version.json"])

    def test_scripts_syntax(self):
        for rel in ["vibration/dll/build.sh", "vibration/dll/pack-mod.sh"]:
            subprocess.run(["bash", "-n", str(ROOT / rel)], check=True)


if __name__ == "__main__":
    unittest.main()
