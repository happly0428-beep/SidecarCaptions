import sys
from pathlib import Path
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import listen


class Captions(unittest.TestCase):
    def test_channels(self):
        sent = []
        with patch.object(listen, "notify", side_effect=lambda **kw: sent.append(kw)):
            listen.route_captions({"channels": [
                {"channel": k, "source_text": k}
                for k in ("npc", "radio", "police_unified", "music")
            ]})
        self.assertEqual(sent[0]["kind"], "police")
        self.assertEqual([x["en"] for x in sent[1]["npc"]], ["npc"])
        self.assertEqual([x["en"] for x in sent[1]["radio"]], ["radio"])

    def test_only_unambiguous_preview(self):
        a = (0, 1, "Hello", "你好")
        b = (1, 2, "Good morning", "早上好")
        for lines, expected in [([a,b], True), ([a,b,a], False), ([a,(5,6,"Late","晚")], False)]:
            item = {"en": a[2], "zh": a[3]}
            with patch.object(listen, "clip_lines", return_value=lines):
                listen.add_context(item, {"audio_id": "example"})
            self.assertEqual("upcoming" in item, expected)

    def test_prediction_never_chains(self):
        item = {"en": "Hello", "zh": "你好"}
        with patch.object(listen, "clip_lines") as read:
            listen.add_context(item, {"audio_id": "npc-prediction:1:test"})
            read.assert_not_called()
        self.assertTrue(item["predicted"])


if __name__ == "__main__":
    unittest.main()
