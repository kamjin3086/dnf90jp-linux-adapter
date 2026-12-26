import sys, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.config import VibrationConfig
from vibration.mapping import HapticEngine
from vibration.protocol import (
    VibPacket, VEV_FONT, FONT_FLAG_PLAYER_ATTACK, FONT_FLAG_PLAYER_HIT,
    VEV_TARGET_DIE, VEV_KILL,
)

def cfg(**kw):
    base = dict(hit_gain=1.0, hurt_gain=1.0, death_gain=1.0, skill_gain=1.0,
                hit_duration_ms=100, hurt_duration_ms=100,
                death_duration_ms=100, skill_duration_ms=100,
                hit_throttle_ms=0, hurt_throttle_ms=0,
                death_throttle_ms=0, skill_throttle_ms=0)
    base.update(kw)
    return VibrationConfig(**base)

class MappingTests(unittest.TestCase):
    def test_hit_pulse_and_linear_decay(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (55, 100))
        self.assertEqual(e.render(50.0), (28, 50))
        self.assertEqual(e.render(100.0), (0, 0))
        self.assertEqual(e.accepted_count, 1)

    def test_hurt_pulse_is_stronger_on_strong_motor(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_HIT, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (100, 55))

    def test_death_and_skill_events(self):
        e = HapticEngine(cfg())
        e.on_packet(VibPacket(VEV_TARGET_DIE, 100, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (85, 50))
        e2 = HapticEngine(cfg())
        e2.on_packet(VibPacket(VEV_KILL, 1, 1, 0, 1), 0.0)
        self.assertEqual(e2.render(0.0), (60, 90))

    def test_throttle_and_max_not_sum(self):
        c = cfg(hit_throttle_ms=50, hit_duration_ms=100)
        e = HapticEngine(c)
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 1), 0.0)
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 30.0)
        self.assertEqual(e.throttled_count, 1)
        self.assertEqual(e.render(60.0), (22, 40))
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 3), 60.0)
        self.assertEqual(e.render(60.0), (55, 100))
        e2 = HapticEngine(cfg())
        e2.on_packet(VibPacket(VEV_TARGET_DIE, 100, 1, 0, 1), 0.0)
        e2.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 0.0)
        self.assertEqual(e2.render(0.0), (85, 100))  # max, not sum
    def test_unknown_ignored_and_max_strength_clamp(self):
        e = HapticEngine(cfg(max_strength=50))
        e.on_packet(VibPacket(999, 0, 1, 0, 1), 0.0)
        self.assertEqual(e.render(0.0), (0, 0))
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 0.0)
        self.assertEqual(e.render(0.0), (28, 50))

    def test_dual_font_flags_handled_independently(self):
        e = HapticEngine(cfg(hit_throttle_ms=50, hurt_throttle_ms=50))
        flags = FONT_FLAG_PLAYER_ATTACK | FONT_FLAG_PLAYER_HIT
        e.on_packet(VibPacket(VEV_FONT, flags, 1, 0, 1), 0.0)
        self.assertEqual(e.accepted_count, 2)
        e.on_packet(VibPacket(VEV_FONT, FONT_FLAG_PLAYER_ATTACK, 1, 0, 2), 10.0)
        self.assertEqual(e.accepted_count, 2)
        self.assertEqual(e.throttled_count, 1)
        self.assertEqual(e.render(0.0), (100, 100))

if __name__ == "__main__":
    unittest.main()
