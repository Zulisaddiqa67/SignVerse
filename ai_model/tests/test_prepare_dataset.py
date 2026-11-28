import unittest

from ai_model.preprocessing.prepare_dataset import _split_recordings


class RecordingSplitTests(unittest.TestCase):
    def test_splits_are_disjoint_and_singleton_classes_stay_in_training(self) -> None:
        labels = {
            "a-1": "a",
            "a-2": "a",
            "a-3": "a",
            "b-1": "b",
            "c-1": "c",
            "c-2": "c",
        }
        split = _split_recordings(labels, seed=7)
        partitions = [set(split[name]) for name in ("train", "validation", "test")]

        self.assertFalse(partitions[0] & partitions[1])
        self.assertFalse(partitions[0] & partitions[2])
        self.assertFalse(partitions[1] & partitions[2])
        self.assertEqual(set.union(*partitions), set(labels))
        self.assertIn("b-1", split["train"])
        self.assertTrue(split["validation"])
        self.assertTrue(split["test"])


if __name__ == "__main__":
    unittest.main()
