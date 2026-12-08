import unittest

import numpy as np

from ai_model.preprocessing.psl_features_v2 import (
    HAND_SHAPE_FEATURES,
    WORD_FRAME_FEATURES,
    WORD_SEQUENCE_LENGTH,
    alphabet_features,
    corrected_side,
    hand_shape,
    mediapipe_hand_points,
    openpose_hand_points,
    resample_over_time,
    word_frame_features,
    word_input,
)


def pixel_hand(offset=(300.0, 200.0), size=80.0) -> np.ndarray:
    points = np.zeros((21, 2))
    for finger, base in enumerate((1, 5, 9, 13, 17)):
        for joint in range(4):
            points[base + joint] = (
                (finger - 2) * 0.18 * size + joint * 0.03 * size,
                -(0.25 + joint * 0.2) * size,
            )
    return points + np.asarray(offset)


def to_openpose(points: np.ndarray) -> list[float]:
    return np.column_stack((points, np.ones(21))).reshape(-1).tolist()


def mirror(points: np.ndarray) -> np.ndarray:
    flipped = points.copy()
    flipped[:, 0] = -flipped[:, 0]
    return flipped


class PslFeaturesV2Tests(unittest.TestCase):
    def test_openpose_and_mirrored_mediapipe_give_identical_shape(self) -> None:
        width, height = 640, 480
        hand = pixel_hand()
        openpose = openpose_hand_points(to_openpose(hand))
        # The app's front camera gives MediaPipe a horizontally flipped image.
        normalized = np.column_stack((1.0 - hand[:, 0] / width, hand[:, 1] / height))
        runtime = mediapipe_hand_points(normalized, width, height, mirrored=True)
        np.testing.assert_allclose(runtime, hand, atol=1e-9)
        np.testing.assert_allclose(hand_shape(runtime), hand_shape(openpose), atol=1e-6)

    def test_shape_is_uniformly_scaled_and_keeps_proportions(self) -> None:
        hand = pixel_hand()
        shape = hand_shape(hand).reshape(21, 2)
        self.assertAlmostEqual(float(np.max(np.linalg.norm(shape, axis=1))), 1.0, places=6)
        np.testing.assert_allclose(shape[0], [0.0, 0.0])
        # A hand twice as wide but same height must give a different shape.
        stretched = hand.copy()
        stretched[:, 0] = (stretched[:, 0] - hand[0, 0]) * 2 + hand[0, 0]
        self.assertGreater(np.abs(hand_shape(stretched) - hand_shape(hand)).max(), 0.05)
        # Size and position do not matter.
        moved = (hand - hand[0]) * 3.5 + np.asarray([10.0, 900.0])
        np.testing.assert_allclose(hand_shape(moved), hand_shape(hand), atol=1e-6)

    def test_left_hand_is_mirrored_to_canonical_right(self) -> None:
        right = pixel_hand()
        left = mirror(right)
        np.testing.assert_allclose(
            alphabet_features(None, left), alphabet_features(right, None), atol=1e-6
        )
        # The right hand wins when both are visible.
        np.testing.assert_allclose(alphabet_features(right, left), alphabet_features(right, None))
        self.assertIsNone(alphabet_features(None, None))
        self.assertEqual(alphabet_features(right, None).shape, (HAND_SHAPE_FEATURES,))

    def test_handedness_correction(self) -> None:
        self.assertEqual(corrected_side("Right", mirrored=True), "right")
        self.assertEqual(corrected_side("Right", mirrored=False), "left")
        self.assertEqual(corrected_side("Left", mirrored=False), "right")
        self.assertIsNone(corrected_side("Hand", mirrored=True))

    def test_openpose_low_confidence_points_are_interpolated(self) -> None:
        values = np.asarray(to_openpose(pixel_hand())).reshape(21, 3)
        values[6, 2] = 0.0
        points = openpose_hand_points(values.reshape(-1).tolist())
        np.testing.assert_allclose(points[6], (points[5] + points[7]) / 2)
        values[0, 2] = 0.0  # invalid wrist
        self.assertIsNone(openpose_hand_points(values.reshape(-1).tolist()))

    def test_word_features_layout_and_trajectory(self) -> None:
        frames = [(pixel_hand((300.0 + 8 * t, 200.0)), None) for t in range(5)]
        features = word_frame_features(frames)
        self.assertEqual(features.shape, (5, WORD_FRAME_FEATURES))
        np.testing.assert_allclose(features[:, 0], 1.0)
        np.testing.assert_allclose(features[:, 45], 0.0)  # left hand absent
        scale = float(np.max(np.linalg.norm(frames[0][0] - frames[0][0][0], axis=1)))
        np.testing.assert_allclose(features[:, 43], [8 * t / scale for t in range(5)], rtol=1e-5)

    def test_left_only_sign_matches_mirrored_right_sign(self) -> None:
        right_frames = [(pixel_hand((300.0 + 8 * t, 200.0 - 3 * t)), None) for t in range(6)]
        left_frames = [(None, mirror(right)) for right, _ in right_frames]
        times = list(range(6))
        np.testing.assert_allclose(
            word_input(left_frames, times), word_input(right_frames, times), atol=1e-6
        )

    def test_resampling_uses_real_frame_times(self) -> None:
        sequence = np.asarray([[0.0], [1.0], [10.0]])
        # Frames 0, 1 then a gap to frame 10: value grows linearly with time.
        resampled = resample_over_time(sequence, [0, 1, 10], target_length=11)
        np.testing.assert_allclose(resampled[:, 0], np.arange(11.0), atol=1e-6)
        self.assertEqual(
            word_input([(pixel_hand(), None)], [0]).shape, (WORD_SEQUENCE_LENGTH, WORD_FRAME_FEATURES)
        )
        with self.assertRaises(ValueError):
            resample_over_time(sequence, [0, 0, 1])


if __name__ == "__main__":
    unittest.main()
