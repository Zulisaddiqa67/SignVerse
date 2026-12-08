"""PSL landmark feature contract, version 2.

Shared by training (OpenPose recordings, MediaPipe images) and Android
(MediaPipe live camera). The Kotlin port lives in
android/app/src/main/kotlin/com/comsats/signverse/PslFeatures.kt and is
checked against fixtures produced by `export_feature_fixtures.py`.

Changes from v1 (`psl_features.py`):
- Points are in an isotropic (pixel-like) space. MediaPipe's normalized
  coordinates are multiplied by the image width/height first, so a hand's
  aspect ratio is preserved instead of being stretched per axis.
- A hand is scaled by its largest wrist-to-landmark distance (one scale for
  both axes), so the hand's shape is kept.
- Left hands can be mirrored into a canonical right hand, so left-handed
  signing works with models trained on right-hand data.
- Word sequences are resampled over each frame's real time (frame index or
  timestamp), not its list position.
"""

from dataclasses import dataclass
from typing import Sequence

import numpy as np


FEATURE_SCHEMA_VERSION = "psl-hand-isotropic-v2"
LANDMARK_COUNT = 21
HAND_SHAPE_FEATURES = LANDMARK_COUNT * 2  # 42
HAND_SLOT_FEATURES = 1 + HAND_SHAPE_FEATURES + 2  # presence + shape + wrist displacement = 45
WORD_FRAME_FEATURES = HAND_SLOT_FEATURES * 2 + 2  # 92
WORD_SEQUENCE_LENGTH = 32
MIN_VALID_LANDMARKS = 15
OPENPOSE_CONFIDENCE_THRESHOLD = 0.05
MIN_HAND_SCALE = 1e-6

_FINGER_CHAINS = (
    (0, 1, 2, 3, 4),
    (0, 5, 6, 7, 8),
    (0, 9, 10, 11, 12),
    (0, 13, 14, 15, 16),
    (0, 17, 18, 19, 20),
)


@dataclass(frozen=True)
class Hand:
    """21 landmarks in isotropic image space (x right, y down)."""

    points: np.ndarray  # shape [21, 2], float64

    @property
    def wrist(self) -> np.ndarray:
        return self.points[0]

    @property
    def scale(self) -> float:
        return float(np.max(np.linalg.norm(self.points - self.points[0], axis=1)))


# --------------------------------------------------------------------------
# Source adapters
# --------------------------------------------------------------------------

def openpose_hand_points(values: Sequence[float] | None) -> np.ndarray | None:
    """OpenPose 21 x/y/confidence triples -> [21, 2] pixels, or None if unusable.

    Low-confidence points are filled by linear interpolation along their
    finger chain; the wrist and at least 15 points must be valid.
    """
    if values is None or len(values) == 0:
        return None
    if len(values) != LANDMARK_COUNT * 3:
        raise ValueError("OpenPose hand arrays must contain 21 x/y/confidence triples.")
    triples = np.asarray(values, dtype=np.float64).reshape(LANDMARK_COUNT, 3)
    coordinates, confidence = triples[:, :2], triples[:, 2]
    valid = (
        np.isfinite(coordinates).all(axis=1)
        & np.isfinite(confidence)
        & (confidence >= OPENPOSE_CONFIDENCE_THRESHOLD)
    )
    if int(valid.sum()) < MIN_VALID_LANDMARKS or not valid[0]:
        return None
    points = coordinates.copy()
    for chain in _FINGER_CHAINS:
        indices = np.asarray(chain)
        available = indices[valid[indices]]
        for axis in range(2):
            points[indices, axis] = np.interp(indices, available, points[available, axis])
    return points if np.isfinite(points).all() else None


def mediapipe_hand_points(
    normalized_xy: np.ndarray,
    image_width: int,
    image_height: int,
    mirrored: bool,
) -> np.ndarray | None:
    """MediaPipe normalized landmarks -> [21, 2] isotropic pixels.

    `mirrored` is True when the image given to MediaPipe was horizontally
    flipped (the app's front camera). The flip is undone so geometry matches
    an unmirrored camera, which is the convention of the OpenPose dataset.
    """
    points = np.asarray(normalized_xy, dtype=np.float64)[:, :2].copy()
    if points.shape != (LANDMARK_COUNT, 2) or not np.isfinite(points).all():
        return None
    if mirrored:
        points[:, 0] = 1.0 - points[:, 0]
    points[:, 0] *= float(image_width)
    points[:, 1] *= float(image_height)
    return points


def corrected_side(mediapipe_category: str, mirrored: bool) -> str | None:
    """Anatomical hand side from MediaPipe's handedness label.

    MediaPipe assumes a mirrored (selfie) image. For unmirrored input its
    label is the opposite of the anatomical hand.
    """
    category = mediapipe_category.strip().lower()
    if category not in {"left", "right"}:
        return None
    if mirrored:
        return category
    return "left" if category == "right" else "right"


# --------------------------------------------------------------------------
# Static hand shape (alphabet model input)
# --------------------------------------------------------------------------

def hand_shape(points: np.ndarray, mirror_x: bool = False) -> np.ndarray | None:
    """Wrist-centred, uniformly scaled [42] hand shape: x0, y0, x1, y1, ...

    `mirror_x` maps a left hand onto the canonical right-hand geometry.
    """
    centred = np.asarray(points, dtype=np.float64) - points[0]
    scale = float(np.max(np.linalg.norm(centred, axis=1)))
    if not np.isfinite(scale) or scale < MIN_HAND_SCALE:
        return None
    shape = centred / scale
    if mirror_x:
        shape[:, 0] = -shape[:, 0]
    return shape.reshape(HAND_SHAPE_FEATURES).astype(np.float32)


def select_alphabet_hand(
    right: np.ndarray | None,
    left: np.ndarray | None,
) -> tuple[np.ndarray, bool] | None:
    """The signing hand for alphabet input: right if present, else mirrored left."""
    if right is not None:
        return right, False
    if left is not None:
        return left, True
    return None


def alphabet_features(right: np.ndarray | None, left: np.ndarray | None) -> np.ndarray | None:
    selected = select_alphabet_hand(right, left)
    if selected is None:
        return None
    return hand_shape(selected[0], mirror_x=selected[1])


# --------------------------------------------------------------------------
# Word sequences
# --------------------------------------------------------------------------

def word_frame_features(
    frames: Sequence[tuple[np.ndarray | None, np.ndarray | None]],
) -> np.ndarray:
    """[frames, 92] features for one isolated sign.

    Each frame is (right_points, left_points), either may be None. Layout per
    frame: right presence, right shape (42), right wrist displacement (2),
    left presence, left shape (42), left wrist displacement (2), right-minus-
    left wrist offset (2). Displacements are relative to the first frame where
    that hand appears and divided by the median hand scale of the sign.

    If the right hand never appears but the left does, the sign is mirrored so
    the left hand becomes the canonical right (left-handed signers).
    """
    if not frames:
        raise ValueError("A word sign must contain at least one frame.")

    if all(right is None for right, _ in frames) and any(left is not None for _, left in frames):
        frames = [(_mirror_points(left), None) for _, left in frames]

    scales = [
        float(np.max(np.linalg.norm(hand - hand[0], axis=1)))
        for frame in frames
        for hand in frame
        if hand is not None
    ]
    if not scales:
        raise ValueError("A word sign contains no detected hands.")
    sign_scale = float(np.median(scales))
    if sign_scale < MIN_HAND_SCALE:
        raise ValueError("A word sign has an invalid hand scale.")

    first_wrist: list[np.ndarray | None] = [None, None]
    for side in range(2):
        for frame in frames:
            if frame[side] is not None:
                first_wrist[side] = frame[side][0]
                break

    encoded = np.zeros((len(frames), WORD_FRAME_FEATURES), dtype=np.float32)
    for row, frame in enumerate(frames):
        for side, hand in enumerate(frame):
            if hand is None:
                continue
            shape = hand_shape(hand)
            if shape is None:
                continue
            offset = side * HAND_SLOT_FEATURES
            encoded[row, offset] = 1.0
            encoded[row, offset + 1:offset + 1 + HAND_SHAPE_FEATURES] = shape
            encoded[row, offset + 43:offset + 45] = (hand[0] - first_wrist[side]) / sign_scale
        right, left = frame
        if right is not None and left is not None:
            encoded[row, 90:92] = (right[0] - left[0]) / sign_scale
    if not np.isfinite(encoded).all():
        raise ValueError("Word features contain non-finite values.")
    return encoded


def resample_over_time(
    sequence: np.ndarray,
    times: Sequence[float],
    target_length: int = WORD_SEQUENCE_LENGTH,
) -> np.ndarray:
    """Linearly resample [frames, F] onto `target_length` evenly spaced times.

    `times` are frame indices (dataset) or timestamps (runtime); only their
    relative spacing matters.
    """
    sequence = np.asarray(sequence, dtype=np.float64)
    times = np.asarray(times, dtype=np.float64)
    if sequence.ndim != 2 or len(sequence) == 0 or len(times) != len(sequence):
        raise ValueError("Sequence and times must be non-empty and aligned.")
    if np.any(np.diff(times) <= 0):
        raise ValueError("Frame times must be strictly increasing.")
    if len(sequence) == 1:
        return np.repeat(sequence, target_length, axis=0).astype(np.float32)
    targets = np.linspace(times[0], times[-1], num=target_length)
    resampled = np.column_stack(
        [np.interp(targets, times, sequence[:, column]) for column in range(sequence.shape[1])]
    )
    return resampled.astype(np.float32)


def word_input(
    frames: Sequence[tuple[np.ndarray | None, np.ndarray | None]],
    times: Sequence[float],
) -> np.ndarray:
    """Model input [32, 92] for one isolated sign."""
    return resample_over_time(word_frame_features(frames), times)


def _mirror_points(points: np.ndarray | None) -> np.ndarray | None:
    if points is None:
        return None
    mirrored = np.asarray(points, dtype=np.float64).copy()
    mirrored[:, 0] = -mirrored[:, 0]
    return mirrored
