import struct
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.protocol import (
    DEFAULT_PORT,
    PACKET_SIZE,
    VEV_FONT,
    VEV_RANKING,
    VEV_RATING,
    FONT_FLAG_PLAYER_ATTACK,
    VibPacket,
    encode_packet,
    decode_packet,
)


class ProtocolTests(unittest.TestCase):
    def test_constants_match_dll_contract(self):
        self.assertEqual(DEFAULT_PORT, 47990)
        self.assertEqual(PACKET_SIZE, 16)
        self.assertEqual(VEV_FONT, 10)
        self.assertEqual(VEV_RATING, 8)
        self.assertEqual(VEV_RANKING, 11)
        self.assertEqual(FONT_FLAG_PLAYER_ATTACK, 0x01)

    def test_roundtrip(self):
        p = VibPacket(kind=VEV_FONT, strength=0x01, count=3, tick=1234, seq=7)
        raw = encode_packet(p)
        self.assertEqual(len(raw), PACKET_SIZE)
        self.assertEqual(raw[:4], b"V1B\x00")
        self.assertEqual(decode_packet(raw), p)

    def test_decode_rejects_bad_magic_or_length(self):
        good = encode_packet(VibPacket(10, 1, 1, 1, 1))
        self.assertIsNone(decode_packet(b"XXXX" + good[4:]))
        self.assertIsNone(decode_packet(good[:-1]))
        self.assertIsNone(decode_packet(good + b"\x00"))

    def test_decode_normalizes_zero_count_to_one(self):
        raw = struct.pack("<4sBBHII", b"V1B\x00", 10, 1, 0, 5, 6)
        self.assertEqual(decode_packet(raw).count, 1)

    def test_encode_validates_ranges(self):
        with self.assertRaises(ValueError):
            encode_packet(VibPacket(256, 0, 1, 0, 0))
        with self.assertRaises(ValueError):
            encode_packet(VibPacket(10, 0, 0, 0, 0))


if __name__ == "__main__":
    unittest.main()
