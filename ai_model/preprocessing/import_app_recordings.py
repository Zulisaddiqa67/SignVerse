"""Import landmark recordings made with the app's data-collection mode.

The app (Sign to Speech screen -> Collect data) writes one JSON file per take
to app-specific storage on the phone:
    /sdcard/Android/data/com.comsats.signverse/files/psl_recordings/<kind>/<index>_<name>/<time>.json
Copy that folder to the PC with
    adb pull /sdcard/Android/data/com.comsats.signverse/files/psl_recordings ai_model/dataset/app_recordings
then run (from the repository root):
    ai_model\\.venv\\Scripts\\python.exe -m ai_model.preprocessing.import_app_recordings

Output (nothing existing is modified):
    processed/app_recordings_v2.npz         raw isotropic-pixel points in the v2 layout
    processed/app_recordings_report.json    counts, rejected files and reasons

Points go through the same conversion as the live app (mediapipe_hand_points,
corrected_side), so they can be merged with psl_landmarks_v2.npz for training.
Labels are stored as Urdu strings and checked against the deployed label files.
Takes must be reviewed by the group before use: the app cannot verify that the
recorded sign matches the chosen label.
"""

import argparse
import json
from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from ai_model.preprocessing.psl_features_v2 import (
    FEATURE_SCHEMA_VERSION,
    LANDMARK_COUNT,
    corrected_side,
    mediapipe_hand_points,
    select_alphabet_hand,
)

AI_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = AI_ROOT.parent
DEFAULT_INPUT = AI_ROOT / "dataset" / "app_recordings"
DEFAULT_OUTPUT_NPZ = AI_ROOT / "processed" / "app_recordings_v2.npz"
DEFAULT_REPORT = AI_ROOT / "processed" / "app_recordings_report.json"
ASSETS = REPO_ROOT / "android" / "app" / "src" / "main" / "assets"
FORMAT = "signverse-landmark-recording"
MIN_HAND_FRAMES = {"letter": 1, "word": 6}


class RecordingError(ValueError):
    pass


def load_label_names(path: Path) -> list[str]:
    data = json.loads(path.read_text(encoding="utf-8"))
    return [c["urdu_label"] for c in sorted(data["classes"], key=lambda c: c["index"])]


def frame_hands(frame: dict[str, Any], width: int, height: int, mirrored: bool):
    """(right, left) [21, 2] points for one frame; the higher score wins per side."""
    best: dict[str, tuple[float, np.ndarray]] = {}
    for hand in frame.get("hands", []):
        side = corrected_side(str(hand.get("handedness", "")), mirrored)
        landmarks = np.asarray(hand.get("landmarks", []), dtype=np.float64)
        if side is None or landmarks.shape != (LANDMARK_COUNT, 3):
            continue
        points = mediapipe_hand_points(landmarks[:, :2], width, height, mirrored)
        if points is None:
            continue
        score = float(hand.get("score") or 0.0)
        if side not in best or score > best[side][0]:
            best[side] = (score, points)
    return (best.get("right", (0, None))[1], best.get("left", (0, None))[1])


def read_recording(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise RecordingError(f"not valid JSON: {error}") from error
    if not isinstance(data, dict) or data.get("format") != FORMAT:
        raise RecordingError("not a SignVerse landmark recording")
    if data.get("format_version") != 1:
        raise RecordingError(f"unsupported format_version {data.get('format_version')}")
    label = data.get("label") or {}
    kind = label.get("kind")
    if kind not in MIN_HAND_FRAMES:
        raise RecordingError(f"unknown label kind {kind!r}")
    width, height = int(data.get("image_width") or 0), int(data.get("image_height") or 0)
    if width <= 0 or height <= 0:
        raise RecordingError("missing image size")
    mirrored = bool(data.get("mirrored"))
    frames = data.get("frames")
    if not isinstance(frames, list) or not frames:
        raise RecordingError("no frames")

    times, rights, lefts = [], [], []
    for frame in frames:
        t = frame.get("t_ms")
        if not isinstance(t, (int, float)) or (times and t <= times[-1]):
            raise RecordingError("frame times must increase")
        right, left = frame_hands(frame, width, height, mirrored)
        times.append(float(t))
        rights.append(right)
        lefts.append(left)
    hand_frames = sum(r is not None or l is not None for r, l in zip(rights, lefts))
    if hand_frames < MIN_HAND_FRAMES[kind]:
        raise RecordingError(f"only {hand_frames} frames with a usable hand")
    return {
        "kind": kind,
        "urdu_label": str(label.get("urdu_label", "")),
        "english_label": str(label.get("english_label", "")),
        "feature_schema": data.get("feature_schema"),
        "times": times,
        "right": rights,
        "left": lefts,
        "hand_frames": hand_frames,
        "truncated": bool(data.get("truncated")),
    }


def import_recordings(
    input_dir: Path,
    output_npz: Path,
    report_path: Path,
    alphabet_labels: list[str],
    word_labels: list[str],
) -> dict[str, Any]:
    files = sorted(p for p in input_dir.rglob("*.json") if p.is_file())
    known = {"letter": set(alphabet_labels), "word": set(word_labels)}
    a_points, a_mirror, a_labels, a_recordings = [], [], [], []
    w_right, w_left, w_rp, w_lp, w_times, w_offsets, w_labels, w_recordings = [], [], [], [], [], [0], [], []
    rejected: dict[str, str] = {}
    per_label: Counter = Counter()
    truncated: list[str] = []

    for path in files:
        recording_id = "app:" + path.relative_to(input_dir).as_posix()
        try:
            rec = read_recording(path)
            if rec["urdu_label"] not in known[rec["kind"]]:
                raise RecordingError(f"label {rec['urdu_label']!r} is not a deployed {rec['kind']} class")
            if rec["feature_schema"] != FEATURE_SCHEMA_VERSION:
                raise RecordingError(f"recorded for feature schema {rec['feature_schema']!r}")
        except RecordingError as error:
            rejected[recording_id] = str(error)
            continue
        if rec["truncated"]:
            truncated.append(recording_id)
        per_label[f"{rec['kind']}:{rec['urdu_label']}"] += 1
        if rec["kind"] == "letter":
            for right, left in zip(rec["right"], rec["left"]):
                selected = select_alphabet_hand(right, left)
                if selected is None:
                    continue
                a_points.append(selected[0])
                a_mirror.append(selected[1])
                a_labels.append(rec["urdu_label"])
                a_recordings.append(recording_id)
        else:
            for t, right, left in zip(rec["times"], rec["right"], rec["left"]):
                w_rp.append(right is not None)
                w_lp.append(left is not None)
                w_right.append(right if right is not None else np.zeros((LANDMARK_COUNT, 2)))
                w_left.append(left if left is not None else np.zeros((LANDMARK_COUNT, 2)))
                w_times.append(t)
            w_offsets.append(len(w_times))
            w_labels.append(rec["urdu_label"])
            w_recordings.append(recording_id)

    output_npz.parent.mkdir(parents=True, exist_ok=True)
    empty_points = np.zeros((0, LANDMARK_COUNT, 2), dtype=np.float32)
    np.savez_compressed(
        output_npz,
        alphabet_points=np.asarray(a_points, dtype=np.float32) if a_points else empty_points,
        alphabet_mirror=np.asarray(a_mirror, dtype=bool),
        alphabet_urdu_labels=np.asarray(a_labels, dtype=str),
        alphabet_recording_ids=np.asarray(a_recordings, dtype=str),
        word_right=np.asarray(w_right, dtype=np.float32) if w_right else empty_points,
        word_left=np.asarray(w_left, dtype=np.float32) if w_left else empty_points,
        word_right_present=np.asarray(w_rp, dtype=bool),
        word_left_present=np.asarray(w_lp, dtype=bool),
        word_frame_times_ms=np.asarray(w_times, dtype=np.float64),
        word_offsets=np.asarray(w_offsets, dtype=np.int64),
        word_urdu_labels=np.asarray(w_labels, dtype=str),
        word_recording_ids=np.asarray(w_recordings, dtype=str),
    )
    report = {
        "feature_schema_version": FEATURE_SCHEMA_VERSION,
        "input_dir": str(input_dir),
        "output_npz": str(output_npz),
        "files_found": len(files),
        "imported_recordings": len(files) - len(rejected),
        "alphabet_frames": len(a_points),
        "word_recordings": len(w_labels),
        "recordings_per_label": dict(sorted(per_label.items())),
        "truncated_recordings": truncated,
        "rejected": rejected,
        "notes": [
            "Word frame times are milliseconds (the OpenPose set uses frame indices); "
            "word_input resamples over the time span, so only relative timing matters.",
            "Labels were chosen by the person recording; review takes before training.",
            "Group by recording id when splitting, as for the original dataset.",
        ],
    }
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--input", type=Path, default=DEFAULT_INPUT)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT_NPZ)
    parser.add_argument("--report", type=Path, default=DEFAULT_REPORT)
    args = parser.parse_args()
    if not args.input.is_dir():
        raise SystemExit(f"Input folder not found: {args.input}")
    report = import_recordings(
        args.input,
        args.output,
        args.report,
        load_label_names(ASSETS / "alphabet_labels.json"),
        load_label_names(ASSETS / "word_labels.json"),
    )
    summary = {k: report[k] for k in ("files_found", "imported_recordings", "alphabet_frames", "word_recordings")}
    print(json.dumps(summary, indent=2))
    if report["rejected"]:
        print(f"{len(report['rejected'])} file(s) rejected; see {args.report}")


if __name__ == "__main__":
    main()
