import sys, tempfile, unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from vibration.config import VibrationConfig, load_config

class ConfigTests(unittest.TestCase):
    def test_missing_file_returns_defaults(self):
        cfg = load_config(Path("/tmp/definitely-not-there-vib.toml"))
        self.assertEqual(cfg, VibrationConfig())
        self.assertEqual(cfg.port, 47990)

    def test_reads_vibration_table_overrides(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "vib.toml"
            p.write_text("[vibration]\nenabled = false\nport = 48000\nhit_gain = 0.8\n", encoding="utf-8")
            cfg = load_config(p)
            self.assertFalse(cfg.enabled)
            self.assertEqual(cfg.port, 48000)
            self.assertEqual(cfg.hit_gain, 0.8)
            self.assertEqual(cfg.hurt_gain, 0.70)

    def test_rejects_unknown_key_and_bad_types(self):
        with tempfile.TemporaryDirectory() as d:
            p = Path(d) / "vib.toml"
            p.write_text("[vibration]\nno_such_key = 1\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nhit_gain = \"loud\"\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nport = 70000\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)
            p.write_text("[vibration]\nenabled = 1\n", encoding="utf-8")
            with self.assertRaises(ValueError):
                load_config(p)

if __name__ == "__main__":
    unittest.main()
