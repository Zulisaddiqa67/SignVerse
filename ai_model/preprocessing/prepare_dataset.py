import argparse
import csv
import json
import random
from collections import defaultdict
from pathlib import Path
from typing import Any

import numpy as np

from ai_model.preprocessing.psl_features import (
    FEATURE_SCHEMA_VERSION,
    WORD_SEQUENCE_LENGTH,
    alphabet_features,
    prepare_openpose_hand,
    resample_sequence,
    select_openpose_person,
    word_frame_features,
)


AI_ROOT = Path(__file__).resolve().parents[1]
DATA_ROOT = AI_ROOT / "dataset" / "PSL_dataset" / "datasets"
LABEL_ROOT = AI_ROOT / "labels"
OUTPUT_ROOT = AI_ROOT / "processed"
GROUPS = {
    "alphabet": "alphabets_dataset",
    "word": "words_dataset",
}


def load_manifest(name: str) -> list[dict[str, str]]:
    path = LABEL_ROOT / f"{name}_recordings.csv"
    with path.open(encoding="utf-8-sig", newline="") as source:
        rows = list(csv.DictReader(source))
    if not rows:
        raise ValueError(f"No recording mappings found in {path}.")
    for row in rows:
        if row.get("verification_status") != "verified_exact_frames":
            raise ValueError(f"Unverified recording mapping in {path}: {row}")
    return rows


def _recording_id(group: str, timestamp: str) -> str:
    return f"{GROUPS[group]}:{timestamp}"


def _read_frame(path: Path) -> tuple[Any, Any]:
    with path.open(encoding="utf-8") as source:
        data = json.load(source)
    if not isinstance(data, dict) or not isinstance(data.get("people"), list):
        raise ValueError(f"Invalid OpenPose JSON structure: {path}")
    return select_openpose_person(data["people"])


def _split_recordings(
    recording_labels: dict[str, str],
    seed: int,
) -> dict[str, list[str]]:
    by_label: dict[str, list[str]] = defaultdict(list)
    for recording_id, label in recording_labels.items():
        by_label[label].append(recording_id)

    split = {"train": [], "validation": [], "test": []}
    for label in sorted(by_label):
        recording_ids = sorted(by_label[label])
        random.Random(f"{seed}:{label}").shuffle(recording_ids)
        if len(recording_ids) >= 3:
            split["test"].append(recording_ids.pop())
            split["validation"].append(recording_ids.pop())
        elif len(recording_ids) == 2:
            split["test"].append(recording_ids.pop())
        split["train"].extend(recording_ids)

    if not split["train"]:
        raise ValueError("Recording split produced an empty training set.")
    return {name: sorted(values) for name, values in split.items()}


def _support(
    split: dict[str, list[str]],
    recording_labels: dict[str, str],
    label_names: list[str],
) -> dict[str, dict[str, int]]:
    return {
        name: {
            label: sum(recording_labels[item] == label for item in ids)
            for label in label_names
        }
        for name, ids in split.items()
    }


def prepare(seed: int = 42) -> dict[str, Any]:
    alphabet_rows = load_manifest("alphabet")
    word_rows = load_manifest("word")
    alphabet_names = sorted({row["urdu_label"] for row in alphabet_rows})
    word_names = sorted({row["urdu_label"] for row in word_rows})
    alphabet_indices = {label: index for index, label in enumerate(alphabet_names)}
    word_indices = {label: index for index, label in enumerate(word_names)}

    alphabet_x: list[np.ndarray] = []
    alphabet_y: list[int] = []
    alphabet_recording_ids: list[str] = []
    alphabet_frame_paths: list[str] = []
    alphabet_recording_labels: dict[str, str] = {}
    dropped_alphabet_frames: list[str] = []

    for row in alphabet_rows:
        recording_id = _recording_id("alphabet", row["recording_timestamp"])
        label = row["urdu_label"]
        recording_dir = DATA_ROOT / GROUPS["alphabet"] / row["raw_folder_name"] / row[
            "recording_timestamp"
        ]
        paths = sorted(recording_dir.glob("*_keypoints.json"))
        if len(paths) != int(row["json_frame_count"]):
            raise ValueError(
                f"Manifest/file count mismatch for {recording_id}: "
                f"{len(paths)} != {row['json_frame_count']}"
            )
        valid_recording_frames = 0
        for path in paths:
            right, _ = _read_frame(path)
            if right is None:
                dropped_alphabet_frames.append(str(path))
                continue
            alphabet_x.append(alphabet_features(right))
            alphabet_y.append(alphabet_indices[label])
            alphabet_recording_ids.append(recording_id)
            alphabet_frame_paths.append(str(path.relative_to(AI_ROOT)))
            valid_recording_frames += 1
        if not valid_recording_frames:
            raise ValueError(f"No valid right-hand frames in {recording_id}.")
        alphabet_recording_labels[recording_id] = label

    word_sequences: list[np.ndarray] = []
    word_y: list[int] = []
    word_recording_ids: list[str] = []
    word_recording_labels: dict[str, str] = {}
    empty_word_frames: list[str] = []

    for row in word_rows:
        recording_id = _recording_id("word", row["recording_timestamp"])
        label = row["urdu_label"]
        recording_dir = DATA_ROOT / GROUPS["word"] / row["raw_folder_name"] / row[
            "recording_timestamp"
        ]
        paths = sorted(recording_dir.glob("*_keypoints.json"))
        if len(paths) != int(row["json_frame_count"]):
            raise ValueError(
                f"Manifest/file count mismatch for {recording_id}: "
                f"{len(paths)} != {row['json_frame_count']}"
            )
        frames = []
        for path in paths:
            right, left = _read_frame(path)
            if right is None and left is None:
                empty_word_frames.append(str(path))
            frames.append((right, left))
        sequence = resample_sequence(word_frame_features(frames))
        if sequence.shape != (WORD_SEQUENCE_LENGTH, 92):
            raise AssertionError(f"Unexpected sequence shape for {recording_id}.")
        word_sequences.append(sequence)
        word_y.append(word_indices[label])
        word_recording_ids.append(recording_id)
        word_recording_labels[recording_id] = label

    alphabet_split = _split_recordings(alphabet_recording_labels, seed)
    word_split = _split_recordings(word_recording_labels, seed)
    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)
    output_npz = OUTPUT_ROOT / "psl_landmarks_v1.npz"
    np.savez_compressed(
        output_npz,
        alphabet_x=np.asarray(alphabet_x, dtype=np.float32),
        alphabet_y=np.asarray(alphabet_y, dtype=np.int64),
        alphabet_recording_ids=np.asarray(alphabet_recording_ids),
        alphabet_frame_paths=np.asarray(alphabet_frame_paths),
        alphabet_label_names=np.asarray(alphabet_names),
        word_x=np.asarray(word_sequences, dtype=np.float32),
        word_y=np.asarray(word_y, dtype=np.int64),
        word_recording_ids=np.asarray(word_recording_ids),
        word_label_names=np.asarray(word_names),
    )

    report = {
        "feature_schema_version": FEATURE_SCHEMA_VERSION,
        "random_seed": seed,
        "source_manifests": [
            "labels/alphabet_recordings.csv",
            "labels/word_recordings.csv",
        ],
        "output_npz": str(output_npz.relative_to(AI_ROOT)),
        "alphabet": {
            "classes": alphabet_names,
            "verified_recordings": len(alphabet_recording_labels),
            "valid_frames": len(alphabet_x),
            "dropped_invalid_frames": dropped_alphabet_frames,
            "split_recordings": alphabet_split,
            "recording_support_by_split": _support(
                alphabet_split,
                alphabet_recording_labels,
                alphabet_names,
            ),
        },
        "word": {
            "classes": word_names,
            "verified_recordings": len(word_recording_labels),
            "sequences": len(word_sequences),
            "sequence_shape": [WORD_SEQUENCE_LENGTH, 92],
            "frames_with_no_detected_hands": empty_word_frames,
            "split_recordings": word_split,
            "recording_support_by_split": _support(
                word_split,
                word_recording_labels,
                word_names,
            ),
        },
        "limitations": [
            "Splits are grouped by recording timestamp; frames from a recording never cross splits.",
            "Classes with one recording are train-only and have no independent evaluation support.",
            "The small number of recordings cannot establish reliable real-world generalization.",
        ],
    }
    report_path = OUTPUT_ROOT / "preparation_report.json"
    report_path.write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    return report


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Prepare verified OpenPose PSL recordings for model training."
    )
    parser.add_argument("--seed", type=int, default=42)
    args = parser.parse_args()
    report = prepare(args.seed)
    print(json.dumps(report, ensure_ascii=True, indent=2))


if __name__ == "__main__":
    main()
