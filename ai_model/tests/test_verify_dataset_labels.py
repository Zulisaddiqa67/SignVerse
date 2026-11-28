import tempfile
import unittest
import zipfile
from pathlib import Path

from ai_model.preprocessing.verify_dataset_labels import (
    clean_label,
    read_archive_recordings,
)


class DatasetLabelVerificationTests(unittest.TestCase):
    def test_clean_label_removes_only_format_controls(self) -> None:
        self.assertEqual(clean_label("ا\u202c"), "ا")
        self.assertEqual(clean_label("کيا"), "کيا")

    def test_archive_recordings_keep_urdu_labels_and_frame_names(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_directory:
            archive_path = Path(temporary_directory) / "dataset.zip"
            with zipfile.ZipFile(archive_path, "w") as archive:
                archive.writestr(
                    (
                        "PSL_dataset/datasets/words_dataset/شکریہ/123.0/"
                        "000_keypoints.json"
                    ),
                    "{}",
                )
                archive.writestr(
                    (
                        "PSL_dataset/datasets/words_dataset/شکریہ/123.0/"
                        "001_keypoints.json"
                    ),
                    "{}",
                )

            with zipfile.ZipFile(archive_path) as archive:
                records = read_archive_recordings(archive)

            self.assertEqual(
                records[("words_dataset", "123.0")]["labels"],
                {"شکریہ"},
            )
            self.assertEqual(
                records[("words_dataset", "123.0")]["frames"],
                {"000_keypoints.json", "001_keypoints.json"},
            )


if __name__ == "__main__":
    unittest.main()
