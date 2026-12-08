import json
import tempfile
import unittest
from pathlib import Path

import numpy as np

from ai_model.preprocessing.import_app_recordings import import_recordings, read_recording, RecordingError
from ai_model.preprocessing.psl_features_v2 import FEATURE_SCHEMA_VERSION, mediapipe_hand_points


def landmarks(cx=0.5, cy=0.6, size=0.1):
    return [[cx + (i % 5) * size / 4, cy - (i // 5) * size / 4, 0.0] for i in range(21)]


def recording(kind, urdu, frames, mirrored=True, schema=FEATURE_SCHEMA_VERSION):
    # Same layout as LandmarkRecorder.toJson() on the phone.
    return {
        "format": "signverse-landmark-recording",
        "format_version": 1,
        "feature_schema": schema,
        "label": {"kind": kind, "class_index": 0, "urdu_label": urdu, "english_label": "x"},
        "recorded_at_utc": "2026-12-02T10:00:00.000Z",
        "device": "test",
        "image_width": 480,
        "image_height": 640,
        "mirrored": mirrored,
        "truncated": False,
        "frames": frames,
    }


def hand_frame(t, *hands):
    return {"t_ms": t, "hands": [{"handedness": h, "score": 0.9, "landmarks": landmarks(cx)} for h, cx in hands]}


class ImportAppRecordingsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.input = self.root / "psl_recordings"

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, rel, data):
        path = self.input / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        return path

    def run_import(self):
        return import_recordings(
            self.input,
            self.root / "out.npz",
            self.root / "report.json",
            alphabet_labels=["ا", "ب"],
            word_labels=["نام", "فون"],
        )

    def test_imports_letters_and_words_with_app_geometry(self):
        self.write("letter/01_alif/a.json", recording("letter", "ا", [
            hand_frame(0, ("Right", 0.5)),
            hand_frame(33),
            hand_frame(66, ("Left", 0.3)),
        ]))
        word_frames = [hand_frame(t * 33, ("Right", 0.4 + t * 0.01)) for t in range(8)]
        self.write("word/00_name/w.json", recording("word", "نام", word_frames))
        report = self.run_import()

        self.assertEqual(report["imported_recordings"], 2)
        self.assertEqual(report["alphabet_frames"], 2)
        self.assertEqual(report["word_recordings"], 1)
        self.assertEqual(report["rejected"], {})
        data = np.load(self.root / "out.npz")
        # Front camera: MediaPipe "Right" on the mirrored image is the anatomical right hand,
        # and the flip is undone exactly as in the app.
        expected = mediapipe_hand_points(np.asarray(landmarks(0.5))[:, :2], 480, 640, True)
        np.testing.assert_allclose(data["alphabet_points"][0], expected, atol=1e-3)
        self.assertEqual(list(data["alphabet_mirror"]), [False, True])
        self.assertEqual(list(data["alphabet_urdu_labels"]), ["ا", "ا"])
        self.assertEqual(list(data["word_offsets"]), [0, 8])
        self.assertTrue(data["word_right_present"].all())
        self.assertFalse(data["word_left_present"].any())
        self.assertEqual(data["word_frame_times_ms"][-1], 7 * 33)
        self.assertEqual(list(data["word_recording_ids"]), ["app:word/00_name/w.json"])

    def test_back_camera_handedness_is_swapped(self):
        path = self.write("letter/a.json", recording("letter", "ب", [hand_frame(0, ("Right", 0.5))], mirrored=False))
        rec = read_recording(path)
        self.assertIsNone(rec["right"][0])
        self.assertIsNotNone(rec["left"][0])

    def test_rejections_are_reported_not_imported(self):
        self.write("a/unknown_label.json", recording("letter", "ز", [hand_frame(0, ("Right", 0.5))]))
        self.write("a/old_schema.json", recording("letter", "ا", [hand_frame(0, ("Right", 0.5))], schema="v1"))
        self.write("a/short_word.json", recording("word", "فون", [hand_frame(0, ("Right", 0.5))]))
        self.write("a/bad_order.json", recording("word", "فون", [hand_frame(10), hand_frame(5)]))
        (self.input / "a" / "broken.json").write_text("{", encoding="utf-8")
        self.write("a/other.json", {"format": "something-else"})
        report = self.run_import()
        self.assertEqual(report["imported_recordings"], 0)
        self.assertEqual(len(report["rejected"]), 6)
        reasons = " ".join(report["rejected"].values())
        for fragment in ("not a deployed", "feature schema", "usable hand", "increase", "valid JSON", "not a SignVerse"):
            self.assertIn(fragment, reasons)
        data = np.load(self.root / "out.npz")
        self.assertEqual(data["alphabet_points"].shape, (0, 21, 2))

    def test_invalid_kind(self):
        path = self.write("x.json", recording("sentence", "ا", [hand_frame(0, ("Right", 0.5))]))
        with self.assertRaises(RecordingError):
            read_recording(path)


if __name__ == "__main__":
    unittest.main()
