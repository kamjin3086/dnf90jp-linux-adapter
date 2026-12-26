import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from vibration.protocol import DEFAULT_PORT, PACKET_SIZE


class DLLContractTests(unittest.TestCase):
    def test_header_constants_match_python_protocol(self):
        h = (ROOT / "vibration/dll/src/transport_udp.h").read_text(encoding="utf-8")
        self.assertIn(f"#define VIB_UDP_PORT {DEFAULT_PORT}", h)
        self.assertIn(f"#define VIB_PACKET_SIZE {PACKET_SIZE}", h)
        self.assertIn("VIB_PACKET_MAGIC", h)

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
        self.assertFalse(
            (ROOT / "vibration/mod/collector/DLL/DfoVibrationDeck.dll.arad.json").exists()
        )

    def test_scripts_syntax(self):
        for rel in ["vibration/dll/build.sh", "vibration/dll/pack-mod.sh"]:
            subprocess.run(["bash", "-n", str(ROOT / rel)], check=True)


if __name__ == "__main__":
    unittest.main()
