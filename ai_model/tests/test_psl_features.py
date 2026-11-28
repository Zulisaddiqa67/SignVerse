import unittest

import numpy as np

from ai_model.preprocessing.psl_features import (
    ALPHABET_FEATURE_COUNT,
    WORD_FRAME_FEATURE_COUNT,
    WORD_SEQUENCE_LENGTH,
    alphabet_features,
    corrected_handedness,
    prepare_mediapipe_hand,
    prepare_openpose_hand,
    resample_sequence,
    word_frame_features,
)


def sample_points() -> np.ndarray:
    points = np.zeros((21, 2), dtype=np.float64)
    points[0] = (0.4, 0.6)
    for finger, base in enumerate((5, 9, 13, 17)):
        for offset in range(4):
            points[base + offset] = (
                0.35 + finger * 0.04 + offset * 0.01,
                0.55 - offset * 0.08,
            )
    for index in range(1, 5):
        points[index] = (0.45 + index * 0.02, 0.58 - index * 0.04)
    return points


def openpose_values(points: np.ndarray) -> list[float]:
    return np.column_stack((points, np.ones(21))).reshape(-1).tolist()


class PslFeatureTests(unittest.TestCase):
    def test_openpose_and_mediapipe_xy_normalize_to_same_hand_shape(self) -> None:
        points = sample_points()
        openpose = prepare_openpose_hand(openpose_values(points))
        mirrored_mediapipe_points = points.copy()
        mirrored_mediapipe_points[:, 0] = 1.0 - mirrored_mediapipe_points[:, 0]
        mediapipe = prepare_mediapipe_hand(
            [
                {"x": float(x), "y": float(y), "z": 0.0}
                for x, y in mirrored_mediapipe_points
            ],
            mirrored=True,
        )

        self.assertIsNotNone(openpose)
        self.assertIsNotNone(mediapipe)
        np.testing.assert_allclose(
            alphabet_features(openpose),
            alphabet_features(mediapipe),
            atol=1e-6,
        )

    def test_low_confidence_points_are_interpolated(self) -> None:
        points = sample_points()
        triples = np.column_stack((points, np.ones(21)))
        triples[7, 2] = 0.0
        prepared = prepare_openpose_hand(triples.reshape(-1).tolist())

        self.assertIsNotNone(prepared)
        self.assertTrue(np.isfinite(alphabet_features(prepared)).all())

    def test_handedness_is_corrected_for_unmirrored_input(self) -> None:
        self.assertEqual(corrected_handedness("Right", mirrored=True), "right")
        self.assertEqual(corrected_handedness("Right", mirrored=False), "left")
        self.assertIsNone(corrected_handedness("Hand", mirrored=True))

    def test_word_sequence_has_fixed_feature_shape(self) -> None:
        right = prepare_openpose_hand(openpose_values(sample_points()))
        left = prepare_openpose_hand(openpose_values(sample_points() * 0.8))
        frames = [(right, left) for _ in range(7)]
        encoded = word_frame_features(frames)
        resampled = resample_sequence(encoded)

        self.assertEqual(encoded.shape, (7, WORD_FRAME_FEATURE_COUNT))
        self.assertEqual(
            resampled.shape,
            (WORD_SEQUENCE_LENGTH, WORD_FRAME_FEATURE_COUNT),
        )
        self.assertEqual(alphabet_features(right).shape, (ALPHABET_FEATURE_COUNT,))
        self.assertTrue(np.isfinite(resampled).all())


if __name__ == "__main__":
    unittest.main()
