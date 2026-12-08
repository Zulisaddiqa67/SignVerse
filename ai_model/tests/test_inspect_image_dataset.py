import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from ai_model.preprocessing.inspect_image_dataset import (
    close_hash_pairs,
    discover_images,
    inspect,
    near_duplicate_groups,
    overlap_candidates,
)


def _pattern(seed: int, size: int = 64) -> Image.Image:
    rng = np.random.default_rng(seed)
    pixels = rng.integers(0, 256, size=(size // 8, size // 8, 3), dtype=np.uint8)
    return Image.fromarray(pixels).resize((size, size), Image.Resampling.NEAREST)


class InspectImageDatasetTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp = tempfile.TemporaryDirectory()
        self.root = Path(self._temp.name)
        (self.root / "thanks").mkdir()
        (self.root / "train" / "water").mkdir(parents=True)
        _pattern(1).save(self.root / "thanks" / "a.png")
        _pattern(1).save(self.root / "thanks" / "a_copy.png")  # exact duplicate
        _pattern(2).save(self.root / "thanks" / "b.jpg", quality=95)
        _pattern(3).save(self.root / "train" / "water" / "c.png")
        _pattern(2).save(self.root / "train" / "water" / "d.png")  # cross-class near-dup
        (self.root / "thanks" / "broken.jpg").write_bytes(b"not an image")

    def tearDown(self) -> None:
        self._temp.cleanup()

    def test_discovers_class_and_split_folders(self) -> None:
        found = {(c, s, p.name) for c, s, p in discover_images(self.root)}
        self.assertIn(("water", "train", "c.png"), found)
        self.assertIn(("thanks", None, "a.png"), found)
        self.assertEqual(len(found), 6)

    def test_reports_duplicates_unreadable_and_counts(self) -> None:
        report = inspect(self.root)
        self.assertEqual(report["class_count"], 2)
        self.assertEqual(report["image_count"], 6)
        self.assertEqual(report["readable_image_count"], 5)
        self.assertEqual(len(report["unreadable_files"]), 1)
        self.assertEqual(report["exact_duplicate_extra_files"], 1)
        self.assertGreaterEqual(report["cross_class_near_duplicate_pairs"], 1)
        self.assertEqual(report["classes"]["thanks"]["images_in_near_duplicate_groups"], 2)

    def test_source_images_are_not_modified(self) -> None:
        before = {p: p.read_bytes() for p in self.root.rglob("*") if p.is_file()}
        inspect(self.root)
        after = {p: p.read_bytes() for p in self.root.rglob("*") if p.is_file()}
        self.assertEqual(before, after)

    def test_close_hash_pairs_matches_bruteforce(self) -> None:
        rng = np.random.default_rng(7)
        hashes = [int(v) for v in rng.integers(0, 2**63, size=40, dtype=np.int64)]
        hashes.append(hashes[0] ^ 0b101)  # distance 2 from hashes[0]
        expected = {
            (i, j)
            for i in range(len(hashes))
            for j in range(i + 1, len(hashes))
            if (hashes[i] ^ hashes[j]).bit_count() <= 4
        }
        self.assertEqual(set(close_hash_pairs(hashes, 4, chunk=7)), expected)
        self.assertIn((0, 40), expected)

    def test_near_duplicate_groups_are_transitive(self) -> None:
        far = 0xFFFF_FFFF_0000_0000  # 32 bits away from every other hash
        groups = near_duplicate_groups([("a", 0b0), ("b", 0b11), ("c", 0b1111), ("d", far)], 2)
        self.assertEqual(groups, [["a", "b", "c"]])

    def test_overlap_candidates_are_exact_text_matches_only(self) -> None:
        existing = [{"urdu_label": "شکریہ", "english_label": "thanks"}]
        self.assertEqual(overlap_candidates("Thanks", existing), ["شکریہ / thanks"])
        self.assertEqual(overlap_candidates("thank_you", existing), [])
        self.assertEqual(overlap_candidates("شکریہ", existing), ["شکریہ / thanks"])


if __name__ == "__main__":
    unittest.main()
