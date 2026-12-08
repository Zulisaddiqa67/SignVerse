"""Extract MediaPipe hand landmarks from an image-based PSL dataset.

Uses the same `hand_landmarker.task` model file and detection thresholds as
the Android app (SignRecognitionPlatformView.kt), so training-time landmarks
come from the same extractor as runtime landmarks.

Raw landmarks are stored (not model features) so feature engineering can be
changed later without re-running extraction. Source images are never modified.

Usage (from the repository root):
    python -m ai_model.preprocessing.extract_mediapipe_landmarks
    python -m ai_model.preprocessing.extract_mediapipe_landmarks --limit-per-class 5
"""

import argparse
import json
import time
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageOps, UnidentifiedImageError

from ai_model.preprocessing.inspect_image_dataset import DEFAULT_ROOT, discover_images


AI_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = AI_ROOT.parent
TASK_MODEL = REPO_ROOT / "android" / "app" / "src" / "main" / "assets" / "hand_landmarker.task"
OUTPUT_ROOT = AI_ROOT / "processed" / "new_dataset_landmarks"
EXTRACTION_VERSION = "mediapipe-hands-raw-v1"

# Must match SignRecognitionPlatformView.createHandLandmarker().
NUM_HANDS = 2
MIN_DETECTION_CONFIDENCE = 0.5
MIN_PRESENCE_CONFIDENCE = 0.5
# Runtime frames are ~640x480; very large photos are downscaled for speed.
# Landmarks are normalized to [0, 1], so this does not change coordinates.
MAX_LONG_SIDE = 960
PREVIEWS_PER_CLASS = 3

_CONNECTIONS = (
    (0, 1), (1, 2), (2, 3), (3, 4),
    (0, 5), (5, 6), (6, 7), (7, 8),
    (5, 9), (9, 10), (10, 11), (11, 12),
    (9, 13), (13, 14), (14, 15), (15, 16),
    (13, 17), (17, 18), (18, 19), (19, 20),
    (0, 17),
)


def create_landmarker(task_model: Path):
    import mediapipe as mp  # Imported lazily so inspection works without it.
    from mediapipe.tasks import python as mp_python
    from mediapipe.tasks.python import vision

    if not task_model.is_file():
        raise FileNotFoundError(f"MediaPipe model not found: {task_model}")
    options = vision.HandLandmarkerOptions(
        base_options=mp_python.BaseOptions(model_asset_buffer=task_model.read_bytes()),
        running_mode=vision.RunningMode.IMAGE,
        num_hands=NUM_HANDS,
        min_hand_detection_confidence=MIN_DETECTION_CONFIDENCE,
        min_hand_presence_confidence=MIN_PRESENCE_CONFIDENCE,
    )
    return mp, vision.HandLandmarker.create_from_options(options)


def load_upright_rgb(path: Path) -> Image.Image:
    with Image.open(path) as image:
        upright = ImageOps.exif_transpose(image).convert("RGB")
    upright.thumbnail((MAX_LONG_SIDE, MAX_LONG_SIDE), Image.Resampling.LANCZOS)
    return upright


def draw_preview(image: Image.Image, hands: list[np.ndarray], labels: list[str]) -> Image.Image:
    canvas = image.copy()
    draw = ImageDraw.Draw(canvas)
    width, height = canvas.size
    for points, label in zip(hands, labels):
        pixels = [(float(x) * width, float(y) * height) for x, y, _ in points]
        for start, end in _CONNECTIONS:
            draw.line([pixels[start], pixels[end]], fill=(109, 91, 208), width=3)
        for x, y in pixels:
            draw.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(167, 139, 250))
        draw.text((pixels[0][0] + 6, pixels[0][1] + 6), label, fill=(255, 255, 0))
    return canvas


def extract(
    root: Path,
    output: Path,
    task_model: Path,
    limit_per_class: int | None = None,
) -> dict[str, Any]:
    images = discover_images(root)
    if not images:
        raise ValueError(f"No images found under {root}.")
    if limit_per_class:
        taken: Counter = Counter()
        limited = []
        for item in images:
            if taken[item[0]] < limit_per_class:
                limited.append(item)
                taken[item[0]] += 1
        images = limited

    mp, landmarker = create_landmarker(task_model)
    preview_dir = output / "previews"
    preview_dir.mkdir(parents=True, exist_ok=True)

    count = len(images)
    landmarks = np.zeros((count, NUM_HANDS, 21, 3), dtype=np.float32)
    present = np.zeros((count, NUM_HANDS), dtype=bool)
    handedness = np.full((count, NUM_HANDS), "", dtype="<U8")
    handedness_score = np.zeros((count, NUM_HANDS), dtype=np.float32)
    image_size = np.zeros((count, 2), dtype=np.int32)
    status = np.full(count, "", dtype="<U16")

    previews_written: Counter = Counter()
    per_class: dict[str, Counter] = defaultdict(Counter)
    failures: list[dict[str, str]] = []
    started = time.perf_counter()

    try:
        for index, (class_name, _split, path) in enumerate(images):
            relative = str(path.relative_to(root))
            try:
                image = load_upright_rgb(path)
            except (UnidentifiedImageError, OSError, ValueError) as error:
                status[index] = "unreadable"
                per_class[class_name]["unreadable"] += 1
                failures.append({"path": relative, "reason": f"{type(error).__name__}: {error}"})
                continue

            image_size[index] = image.size
            frame = mp.Image(
                image_format=mp.ImageFormat.SRGB,
                data=np.ascontiguousarray(np.asarray(image, dtype=np.uint8)),
            )
            result = landmarker.detect(frame)
            hand_count = len(result.hand_landmarks)
            for hand_index, hand in enumerate(result.hand_landmarks[:NUM_HANDS]):
                landmarks[index, hand_index] = [[p.x, p.y, p.z] for p in hand]
                present[index, hand_index] = True
                category = result.handedness[hand_index][0]
                handedness[index, hand_index] = category.category_name
                handedness_score[index, hand_index] = category.score

            if hand_count == 0:
                status[index] = "no_hand"
                failures.append({"path": relative, "reason": "no hand detected"})
            else:
                status[index] = "one_hand" if hand_count == 1 else "two_hands"
            per_class[class_name][status[index]] += 1

            if hand_count and previews_written[class_name] < PREVIEWS_PER_CLASS:
                preview = draw_preview(
                    image,
                    [landmarks[index, h] for h in range(hand_count)],
                    [str(handedness[index, h]) for h in range(hand_count)],
                )
                safe_name = f"{previews_written[class_name]}_{path.stem}.jpg"
                class_dir = preview_dir / class_name
                class_dir.mkdir(parents=True, exist_ok=True)
                preview.save(class_dir / safe_name, quality=85)
                previews_written[class_name] += 1

            if (index + 1) % 250 == 0:
                print(f"  {index + 1}/{count} images processed")
    finally:
        landmarker.close()

    elapsed = time.perf_counter() - started
    output.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(
        output / "mediapipe_landmarks_v1.npz",
        landmarks=landmarks,
        hand_present=present,
        handedness=handedness,
        handedness_score=handedness_score,
        image_size=image_size,
        status=status,
        class_names=np.asarray([c for c, _, _ in images]),
        split_folders=np.asarray([s or "" for _, s, _ in images]),
        paths=np.asarray([str(p.relative_to(root)) for _, _, p in images]),
    )

    class_report = {}
    for class_name in sorted(per_class):
        stats = per_class[class_name]
        total = sum(stats.values())
        detected = stats["one_hand"] + stats["two_hands"]
        class_report[class_name] = {
            "images": total,
            "one_hand": stats["one_hand"],
            "two_hands": stats["two_hands"],
            "no_hand": stats["no_hand"],
            "unreadable": stats["unreadable"],
            "detection_rate": round(detected / total, 4) if total else 0.0,
        }

    detected_total = int(present.any(axis=1).sum())
    report = {
        "extraction_version": EXTRACTION_VERSION,
        "task_model": str(task_model.relative_to(REPO_ROOT)),
        "settings": {
            "running_mode": "IMAGE",
            "num_hands": NUM_HANDS,
            "min_hand_detection_confidence": MIN_DETECTION_CONFIDENCE,
            "min_hand_presence_confidence": MIN_PRESENCE_CONFIDENCE,
            "max_long_side_px": MAX_LONG_SIDE,
            "exif_orientation_applied": True,
        },
        "images_processed": count,
        "images_with_hand": detected_total,
        "overall_detection_rate": round(detected_total / count, 4),
        "two_hand_images": int(present.all(axis=1).sum()),
        "handedness_counts": dict(Counter(h for h in handedness.flatten().tolist() if h)),
        "seconds": round(elapsed, 1),
        "classes": class_report,
        "failures": failures,
        "notes": [
            "Landmarks are raw MediaPipe normalized x/y/z of the upright image; no mirroring applied.",
            "MediaPipe handedness assumes a mirrored (selfie) image; verify on previews before use.",
            "Source images were not modified.",
        ],
    }
    (output / "extraction_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT)
    parser.add_argument("--output", type=Path, default=OUTPUT_ROOT)
    parser.add_argument("--task-model", type=Path, default=TASK_MODEL)
    parser.add_argument("--limit-per-class", type=int, default=None)
    args = parser.parse_args()

    report = extract(args.root, args.output, args.task_model, args.limit_per_class)
    print(f"Processed {report['images_processed']} images in {report['seconds']} s; "
          f"hand detected in {report['images_with_hand']} "
          f"({report['overall_detection_rate']:.1%}); two hands in {report['two_hand_images']}.")
    for name, info in report["classes"].items():
        print(f"  {name}: {info['detection_rate']:.0%} detected "
              f"({info['no_hand']} no-hand, {info['two_hands']} two-hand)")
    print(f"Report: {args.output / 'extraction_report.json'}")


if __name__ == "__main__":
    main()
