"""Prepare the verified OpenPose PSL recordings for v2 training.

Stores raw hand landmark points (isotropic pixels) rather than features, so
training can apply geometric augmentation before computing v2 features.
Original dataset files and the v1 outputs are not modified.

Usage (from the repository root):
    ai_model\\.venv\\Scripts\\python.exe -m ai_model.preprocessing.prepare_dataset_v2
"""

import argparse
import json
from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from ai_model.preprocessing.prepare_dataset import (
    DATA_ROOT,
    GROUPS,
    _split_recordings,
    _support,
    load_manifest,
)
from ai_model.preprocessing.psl_features_v2 import (
    FEATURE_SCHEMA_VERSION,
    LANDMARK_COUNT,
    openpose_hand_points,
    select_alphabet_hand,
)


AI_ROOT = Path(__file__).resolve().parents[1]
OUTPUT_ROOT = AI_ROOT / "processed"
OUTPUT_NPZ = OUTPUT_ROOT / "psl_landmarks_v2.npz"
OUTPUT_REPORT = OUTPUT_ROOT / "preparation_report_v2.json"


def frame_index(path: Path) -> int:
    """OpenPose writes frames as <12-digit index>_keypoints.json."""
    return int(path.name.split("_", 1)[0])


def read_frame_hands(path: Path) -> tuple[np.ndarray | None, np.ndarray | None]:
    data = json.loads(path.read_text(encoding="utf-8"))
    people = data.get("people") if isinstance(data, dict) else None
    if not isinstance(people, list):
        raise ValueError(f"Invalid OpenPose JSON structure: {path}")
    best: tuple[np.ndarray | None, np.ndarray | None] = (None, None)
    best_score = -1
    for person in people:
        right = openpose_hand_points(person.get("hand_right_keypoints_2d"))
        left = openpose_hand_points(person.get("hand_left_keypoints_2d"))
        score = int(right is not None) + int(left is not None)
        if score > best_score:
            best, best_score = (right, left), score
    return best


def _recording_frames(group: str, row: dict[str, str]) -> list[Path]:
    directory = DATA_ROOT / GROUPS[group] / row["raw_folder_name"] / row["recording_timestamp"]
    paths = sorted(directory.glob("*_keypoints.json"), key=frame_index)
    if len(paths) != int(row["json_frame_count"]):
        raise ValueError(
            f"Manifest/file count mismatch in {directory}: {len(paths)} != {row['json_frame_count']}"
        )
    return paths


def prepare(seed: int = 42) -> dict[str, Any]:
    alphabet_rows = load_manifest("alphabet")
    word_rows = load_manifest("word")
    alphabet_names = sorted({row["urdu_label"] for row in alphabet_rows})
    word_names = sorted({row["urdu_label"] for row in word_rows})

    # ---- Alphabet: one sample per frame with a usable hand. -------------
    a_points, a_mirror, a_labels, a_recordings, a_paths = [], [], [], [], []
    a_recording_labels: dict[str, str] = {}
    a_dropped: list[str] = []
    a_hand_source: Counter = Counter()
    for row in alphabet_rows:
        recording_id = f"{GROUPS['alphabet']}:{row['recording_timestamp']}"
        a_recording_labels[recording_id] = row["urdu_label"]
        kept = 0
        for path in _recording_frames("alphabet", row):
            selected = select_alphabet_hand(*read_frame_hands(path))
            if selected is None:
                a_dropped.append(str(path.relative_to(AI_ROOT)))
                continue
            points, mirror = selected
            a_points.append(points)
            a_mirror.append(mirror)
            a_labels.append(alphabet_names.index(row["urdu_label"]))
            a_recordings.append(recording_id)
            a_paths.append(str(path.relative_to(AI_ROOT)))
            a_hand_source["left_mirrored" if mirror else "right"] += 1
            kept += 1
        if not kept:
            raise ValueError(f"No usable hand in alphabet recording {recording_id}.")

    # ---- Words: one variable-length sequence per recording. -------------
    w_right, w_left, w_right_present, w_left_present = [], [], [], []
    w_times, w_offsets, w_labels, w_recordings = [], [0], [], []
    w_recording_labels: dict[str, str] = {}
    w_empty_frames: list[str] = []
    for row in word_rows:
        recording_id = f"{GROUPS['word']}:{row['recording_timestamp']}"
        w_recording_labels[recording_id] = row["urdu_label"]
        hands_seen = 0
        for path in _recording_frames("word", row):
            right, left = read_frame_hands(path)
            w_right_present.append(right is not None)
            w_left_present.append(left is not None)
            w_right.append(right if right is not None else np.zeros((LANDMARK_COUNT, 2)))
            w_left.append(left if left is not None else np.zeros((LANDMARK_COUNT, 2)))
            w_times.append(frame_index(path))
            if right is None and left is None:
                w_empty_frames.append(str(path.relative_to(AI_ROOT)))
            else:
                hands_seen += 1
        if not hands_seen:
            raise ValueError(f"No usable hand in word recording {recording_id}.")
        w_offsets.append(len(w_times))
        w_labels.append(word_names.index(row["urdu_label"]))
        w_recordings.append(recording_id)

    alphabet_split = _split_recordings(a_recording_labels, seed)
    word_split = _split_recordings(w_recording_labels, seed)

    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(
        OUTPUT_NPZ,
        alphabet_points=np.asarray(a_points, dtype=np.float32),
        alphabet_mirror=np.asarray(a_mirror, dtype=bool),
        alphabet_y=np.asarray(a_labels, dtype=np.int64),
        alphabet_recording_ids=np.asarray(a_recordings),
        alphabet_frame_paths=np.asarray(a_paths),
        alphabet_label_names=np.asarray(alphabet_names),
        word_right=np.asarray(w_right, dtype=np.float32),
        word_left=np.asarray(w_left, dtype=np.float32),
        word_right_present=np.asarray(w_right_present, dtype=bool),
        word_left_present=np.asarray(w_left_present, dtype=bool),
        word_frame_times=np.asarray(w_times, dtype=np.float64),
        word_offsets=np.asarray(w_offsets, dtype=np.int64),
        word_y=np.asarray(w_labels, dtype=np.int64),
        word_recording_ids=np.asarray(w_recordings),
        word_label_names=np.asarray(word_names),
    )

    lengths = np.diff(w_offsets)
    report = {
        "feature_schema_version": FEATURE_SCHEMA_VERSION,
        "random_seed": seed,
        "source_manifests": ["labels/alphabet_recordings.csv", "labels/word_recordings.csv"],
        "output_npz": str(OUTPUT_NPZ.relative_to(AI_ROOT)),
        "alphabet": {
            "class_count": len(alphabet_names),
            "classes": alphabet_names,
            "raw_folder_count": len({row["raw_folder_name"] for row in alphabet_rows}),
            "recordings": len(a_recording_labels),
            "usable_frames": len(a_points),
            "hand_source": dict(a_hand_source),
            "dropped_frames_without_usable_hand": a_dropped,
            "recordings_per_class": dict(Counter(a_recording_labels.values())),
            "split_recordings": alphabet_split,
            "recording_support_by_split": _support(alphabet_split, a_recording_labels, alphabet_names),
        },
        "word": {
            "class_count": len(word_names),
            "classes": word_names,
            "recordings": len(w_recording_labels),
            "frames": int(lengths.sum()),
            "frames_per_recording": {
                "min": int(lengths.min()),
                "median": float(np.median(lengths)),
                "max": int(lengths.max()),
            },
            "frames_with_right_hand": int(np.sum(w_right_present)),
            "frames_with_left_hand": int(np.sum(w_left_present)),
            "frames_with_no_usable_hand": w_empty_frames,
            "recordings_per_class": dict(Counter(w_recording_labels.values())),
            "split_recordings": word_split,
            "recording_support_by_split": _support(word_split, w_recording_labels, word_names),
        },
        "notes": [
            "Points are raw OpenPose pixels after low-confidence interpolation; features are computed at training time.",
            "Alphabet frames use the right hand, or the mirrored left hand when no right hand is usable.",
            "Word frame times are OpenPose frame indices; gaps from dropped frames are kept.",
            "Splits are grouped by recording; frames from one recording never cross splits.",
        ],
    }
    OUTPUT_REPORT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()
    report = prepare(args.seed)
    a, w = report["alphabet"], report["word"]
    print(f"Alphabet: {a['class_count']} classes from {a['raw_folder_count']} folders, "
          f"{a['recordings']} recordings, {a['usable_frames']} usable frames {a['hand_source']}, "
          f"{len(a['dropped_frames_without_usable_hand'])} dropped")
    print(f"Words: {w['class_count']} classes, {w['recordings']} recordings, {w['frames']} frames "
          f"(per recording {w['frames_per_recording']}), "
          f"{len(w['frames_with_no_usable_hand'])} frames without a usable hand")
    print(f"Wrote {OUTPUT_NPZ} and {OUTPUT_REPORT}")


if __name__ == "__main__":
    main()
