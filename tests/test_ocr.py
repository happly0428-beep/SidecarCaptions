"""Offline fixture tests. No game data or window capture required."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "dual"))
from dialogue import norm
from story_reader import verified_source, Stabilizer


class VerifiedText(unittest.TestCase):
    def setUp(self):
        self.zh = "沿着小路走到海边。"
        self.en = "Follow the path to the sea."
        self.rows = {"z" + norm(self.zh): (self.en, 1.), "e" + norm(self.en): (self.zh, 1.)}

    def find(self, key):
        return self.rows.get(key)

    def test_noisy_read(self):
        noisy = "沿着小路足到海边"
        self.assertEqual(verified_source(self, noisy, self.en), self.zh)
        self.assertFalse(verified_source(self, "完全无关的一句话", self.en))
        self.rows.pop("z" + norm(self.zh))
        self.assertFalse(verified_source(self, noisy, self.en))

    def test_needs_confirmation(self):
        stable = Stabilizer()
        hit = (self.en, .82, "z", .88, .85, self.zh)
        self.assertIsNone(stable.feed(hit, 1., .12))
        self.assertEqual(stable.feed(hit, 1.12, .12)[4], self.zh)
        self.assertTrue(stable.feed(None, 1.24, .12, miss=True))
        self.assertIsNone(stable.feed(None, 2., .12, miss=True))


if __name__ == "__main__":
    unittest.main()
