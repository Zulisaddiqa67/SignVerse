from dataclasses import dataclass
from typing import Any, Mapping, Sequence

import numpy as np


LANDMARK_COUNT = 21
ALPHABET_FEATURE_COUNT = LANDMARK_COUNT * 2
WORD_SEQUENCE_LENGTH = 32
WORD_FRAME_FEATURE_COUNT = 92
MIN_VALID_LANDMARKS = 15
OPENPOSE_CONFIDENCE_THRESHOLD = 0.05
FEATURE_SCHEMA_VERSION = "psl-hand-xy-bbox-wrist-sequence-v1"

_FINGER_CHAINS = (
    (0, 1, 2, 3, 4),
    (0, 5, 6, 7, 8),
    (0, 9, 10, 11, 12),
    (0, 13, 14, 15, 16),
    (0, 17, 18, 19, 20),
)


@dataclass(frozen=True)
class PreparedHand:
    points: np.ndarray
    normalized_xy: np.ndarray
    wrist_x: float
    wrist_y: float
    scale_x: float
    scale_y: float


def _filled_points(
    coordinates: np.ndarray,
    confidence: np.ndarray,
) -> np.ndarray | None:
    valid = (
        np.isfinite(coordinates).all(axis=1)
        & np.isfinite(confidence)
        & (confidence >= OPENPOSE_CONFIDENCE_THRESHOLD)
    )
    if int(valid.sum()) < MIN_VALID_LANDMARKS or not valid[0]:
        return None

    points = coordinates.astype(np.float64, copy=True)
    for chain in _FINGER_CHAINS:
        chain_indices = np.asarray(chain)
        available = chain_indices[valid[chain_indices]]
        if not len(available):
            continue
        for axis in range(2):
            points[chain_indices, axis] = np.interp(
                chain_indices,
                available,
                points[available, axis],
            )
    if not np.isfinite(points).all():
        return None
    return points


def prepare_openpose_hand(values: Any) -> PreparedHand | None:
    if values is None:
        return None
    if not isinstance(values, list) or len(values) != LANDMARK_COUNT * 3:
        raise ValueError("OpenPose hand arrays must contain 21 x/y/confidence triples.")
    triples = np.asarray(values, dtype=np.float64).reshape(LANDMARK_COUNT, 3)
    points = _filled_points(triples[:, :2], triples[:, 2])
    if points is None:
        return None
    return _prepare_points(points)


def prepare_mediapipe_hand(
    landmarks: Sequence[Mapping[str, Any]],
    mirrored: bool,
) -> PreparedHand | None:
    if len(landmarks) != LANDMARK_COUNT:
        raise ValueError("MediaPipe hands must contain exactly 21 landmarks.")
    coordinates = np.asarray(
        [
            [
                float(landmark["x"]),
                float(landmark["y"]),
            ]
            for landmark in landmarks
        ],
        dtype=np.float64,
    )
    if not np.isfinite(coordinates).all():
        return None
    if mirrored:
        coordinates[:, 0] = 1.0 - coordinates[:, 0]
    return _prepare_points(coordinates)


def _prepare_points(points: np.ndarray) -> PreparedHand | None:
    centered = points - points[0]
    scale_x = float(np.max(np.abs(centered[:, 0])))
    scale_y = float(np.max(np.abs(centered[:, 1])))
    if scale_x <= 1e-8 or scale_y <= 1e-8:
        return None
    normalized = centered / np.asarray([scale_x, scale_y], dtype=np.float64)
    return PreparedHand(
        points=points,
        normalized_xy=normalized.astype(np.float32),
        wrist_x=float(points[0, 0]),
        wrist_y=float(points[0, 1]),
        scale_x=scale_x,
        scale_y=scale_y,
    )


def corrected_handedness(category: str, mirrored: bool) -> str | None:
    normalized = category.strip().lower()
    if normalized not in {"left", "right"}:
        return None
    if mirrored:
        return normalized
    return "left" if normalized == "right" else "right"


def select_openpose_person(
    people: Any,
) -> tuple[PreparedHand | None, PreparedHand | None]:
    if not isinstance(people, list):
        raise ValueError("OpenPose JSON 'people' must be a list.")
    best: tuple[PreparedHand | None, PreparedHand | None] = (None, None)
    best_score = -1
    for person in people:
        if not isinstance(person, dict):
            raise ValueError("Each OpenPose person entry must be an object.")
        right = prepare_openpose_hand(person.get("hand_right_keypoints_2d"))
        left = prepare_openpose_hand(person.get("hand_left_keypoints_2d"))
        score = int(right is not None) + int(left is not None)
        if score > best_score:
            best = (right, left)
            best_score = score
    return best


def alphabet_features(hand: PreparedHand) -> np.ndarray:
    return hand.normalized_xy.reshape(ALPHABET_FEATURE_COUNT).copy()


def word_frame_features(
    frames: Sequence[tuple[PreparedHand | None, PreparedHand | None]],
) -> np.ndarray:
    if not frames:
        raise ValueError("A word recording must contain at least one frame.")

    visible_hands = [
        hand
        for frame in frames
        for hand in frame
        if hand is not None
    ]
    if not visible_hands:
        raise ValueError("A word recording contains no valid hands.")

    scale_x = float(np.median([hand.scale_x for hand in visible_hands]))
    scale_y = float(np.median([hand.scale_y for hand in visible_hands]))
    if scale_x <= 1e-8 or scale_y <= 1e-8:
        raise ValueError("A word recording has invalid hand scale.")

    first_wrist: dict[int, tuple[float, float]] = {}
    for side_index in range(2):
        first = next(
            (frame[side_index] for frame in frames if frame[side_index] is not None),
            None,
        )
        if first is not None:
            first_wrist[side_index] = (first.wrist_x, first.wrist_y)

    encoded: list[np.ndarray] = []
    for right, left in frames:
        side_features = []
        for side_index, hand in enumerate((right, left)):
            if hand is None:
                side_features.append(np.zeros(45, dtype=np.float32))
                continue
            start_x, start_y = first_wrist[side_index]
            displacement = np.asarray(
                [
                    (hand.wrist_x - start_x) / scale_x,
                    (hand.wrist_y - start_y) / scale_y,
                ],
                dtype=np.float32,
            )
            side_features.append(
                np.concatenate(
                    (
                        np.ones(1, dtype=np.float32),
                        hand.normalized_xy.reshape(ALPHABET_FEATURE_COUNT),
                        displacement,
                    )
                )
            )

        if right is not None and left is not None:
            inter_hand = np.asarray(
                [
                    (right.wrist_x - left.wrist_x) / scale_x,
                    (right.wrist_y - left.wrist_y) / scale_y,
                ],
                dtype=np.float32,
            )
        else:
            inter_hand = np.zeros(2, dtype=np.float32)
        encoded.append(np.concatenate((*side_features, inter_hand)))

    result = np.asarray(encoded, dtype=np.float32)
    if result.shape != (len(frames), WORD_FRAME_FEATURE_COUNT):
        raise AssertionError(f"Unexpected word feature shape: {result.shape}")
    if not np.isfinite(result).all():
        raise ValueError("Word features contain non-finite values.")
    return result


def resample_sequence(
    sequence: np.ndarray,
    target_length: int = WORD_SEQUENCE_LENGTH,
) -> np.ndarray:
    if sequence.ndim != 2 or sequence.shape[1] != WORD_FRAME_FEATURE_COUNT:
        raise ValueError(
            f"Word sequences must have shape [frames, {WORD_FRAME_FEATURE_COUNT}]."
        )
    if len(sequence) == 0 or target_length < 1:
        raise ValueError("Sequence and target lengths must be positive.")
    if len(sequence) == target_length:
        return sequence.astype(np.float32, copy=True)

    source_positions = np.linspace(0.0, 1.0, num=len(sequence))
    target_positions = np.linspace(0.0, 1.0, num=target_length)
    result = np.column_stack(
        [
            np.interp(target_positions, source_positions, sequence[:, feature])
            for feature in range(sequence.shape[1])
        ]
    )
    return result.astype(np.float32)
