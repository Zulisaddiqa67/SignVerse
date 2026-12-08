"""Read-only inventory of an image-based PSL dataset.

Reports classes, image counts, formats, resolutions, unreadable files,
exact duplicates, near-duplicates (perceptual hash), cross-class duplicates,
and simple quality signals (brightness, blur). Never modifies source images.

Usage (from the repository root):
    python -m ai_model.preprocessing.inspect_image_dataset
    python -m ai_model.preprocessing.inspect_image_dataset --root <images dir>
"""

import argparse
import csv
import hashlib
import json
import statistics
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError


AI_ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ROOT = AI_ROOT / "dataset" / "new_dataset" / "images"
OUTPUT_ROOT = AI_ROOT / "processed" / "new_dataset_inspection"
EXISTING_WORD_LABELS = AI_ROOT / "labels" / "word_labels.json"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
SPLIT_FOLDER_NAMES = {"train", "training", "val", "valid", "validation", "test", "testing"}
NEAR_DUPLICATE_DISTANCE = 4  # Hamming distance on a 64-bit dHash.


def discover_images(root: Path) -> list[tuple[str, str | None, Path]]:
    """Return (class_name, split_name_or_None, path) for every image file.

    The class is the image's parent folder. If a folder named like a split
    (train/test/...) appears above it, that split is recorded separately.
    """
    found = []
    for path in sorted(root.rglob("*")):
        if not path.is_file() or path.suffix.lower() not in IMAGE_SUFFIXES:
            continue
        relative_parts = path.relative_to(root).parts[:-1]
        if not relative_parts:
            class_name = "<root>"
        else:
            class_name = relative_parts[-1]
        split = next(
            (part for part in relative_parts[:-1] if part.lower() in SPLIT_FOLDER_NAMES),
            None,
        )
        found.append((class_name, split, path))
    return found


def difference_hash(image: Image.Image) -> int:
    grey = image.convert("L").resize((9, 8), Image.Resampling.LANCZOS)
    pixels = np.asarray(grey, dtype=np.int16)
    bits = (pixels[:, 1:] > pixels[:, :-1]).flatten()
    value = 0
    for bit in bits:
        value = (value << 1) | int(bit)
    return value


def laplacian_variance(grey: np.ndarray) -> float:
    """Variance of a 3x3 Laplacian; low values indicate blur."""
    kernel_sum = (
        -4 * grey[1:-1, 1:-1]
        + grey[:-2, 1:-1]
        + grey[2:, 1:-1]
        + grey[1:-1, :-2]
        + grey[1:-1, 2:]
    )
    return float(kernel_sum.var())


def inspect_image(path: Path) -> dict[str, Any]:
    raw = path.read_bytes()
    record: dict[str, Any] = {
        "sha256": hashlib.sha256(raw).hexdigest(),
        "bytes": len(raw),
    }
    try:
        with Image.open(path) as image:
            record["format"] = image.format
            record["mode"] = image.mode
            exif_orientation = image.getexif().get(0x0112)
            record["exif_orientation"] = exif_orientation
            upright = ImageOps.exif_transpose(image)
            upright.load()
    except (UnidentifiedImageError, OSError, ValueError) as error:
        record["error"] = f"{type(error).__name__}: {error}"
        return record

    record["width"], record["height"] = upright.size
    record["dhash"] = difference_hash(upright)
    preview = upright.convert("L")
    preview.thumbnail((256, 256))
    grey = np.asarray(preview, dtype=np.float32)
    record["mean_brightness"] = float(grey.mean())
    record["blur_laplacian_var"] = laplacian_variance(grey)
    return record


_POPCOUNT_TABLE = np.array([bin(value).count("1") for value in range(256)], dtype=np.uint8)


def close_hash_pairs(
    hashes: list[int],
    max_distance: int = NEAR_DUPLICATE_DISTANCE,
    chunk: int = 512,
) -> list[tuple[int, int]]:
    """Index pairs (i < j) whose 64-bit hashes differ in <= max_distance bits."""
    if len(hashes) < 2:
        return []
    values = np.asarray(hashes, dtype=np.uint64)
    pairs: list[tuple[int, int]] = []
    for start in range(0, len(values), chunk):
        block = values[start:start + chunk]
        xor = block[:, None] ^ values[None, :]
        distance = _POPCOUNT_TABLE[xor.view(np.uint8)].reshape(*xor.shape, 8).sum(axis=2)
        rows, cols = np.nonzero(distance <= max_distance)
        for row, col in zip(rows.tolist(), cols.tolist()):
            first = start + row
            if first < col:
                pairs.append((first, col))
    return pairs


def near_duplicate_groups(
    items: list[tuple[str, int]],
    max_distance: int = NEAR_DUPLICATE_DISTANCE,
) -> list[list[str]]:
    """Union-find grouping of images whose dHash differ by <= max_distance."""
    parent = list(range(len(items)))

    def find(index: int) -> int:
        while parent[index] != index:
            parent[index] = parent[parent[index]]
            index = parent[index]
        return index

    for first, second in close_hash_pairs([h for _, h in items], max_distance):
        parent[find(first)] = find(second)

    groups: dict[int, list[str]] = defaultdict(list)
    for index, (name, _) in enumerate(items):
        groups[find(index)].append(name)
    return [sorted(group) for group in groups.values() if len(group) > 1]


def _summary(values: list[float]) -> dict[str, float] | None:
    if not values:
        return None
    return {
        "min": round(min(values), 2),
        "median": round(statistics.median(values), 2),
        "max": round(max(values), 2),
    }


def existing_word_classes() -> list[dict[str, str]]:
    if not EXISTING_WORD_LABELS.is_file():
        return []
    return json.loads(EXISTING_WORD_LABELS.read_text(encoding="utf-8"))["classes"]


def overlap_candidates(class_name: str, existing: list[dict[str, str]]) -> list[str]:
    """Exact (case/space-insensitive) matches against existing Urdu/English labels.

    This only flags candidates for human review; it never decides a mapping.
    """
    key = " ".join(class_name.replace("_", " ").replace("-", " ").split()).casefold()
    matches = []
    for item in existing:
        for field in ("urdu_label", "english_label"):
            if key == " ".join(item[field].split()).casefold():
                matches.append(f"{item['urdu_label']} / {item['english_label']}")
    return sorted(set(matches))


def inspect(root: Path) -> dict[str, Any]:
    if not root.is_dir():
        raise FileNotFoundError(
            f"Image dataset folder not found: {root}. "
            "Extract the downloaded class folders there first."
        )
    images = discover_images(root)
    if not images:
        raise ValueError(f"No image files ({sorted(IMAGE_SUFFIXES)}) found under {root}.")

    per_class: dict[str, list[dict[str, Any]]] = defaultdict(list)
    unreadable = []
    for class_name, split, path in images:
        record = inspect_image(path)
        record["path"] = str(path.relative_to(root))
        record["split_folder"] = split
        if "error" in record:
            unreadable.append({"path": record["path"], "error": record["error"]})
        per_class[class_name].append(record)

    readable = [r for records in per_class.values() for r in records if "error" not in r]

    by_hash: dict[str, list[tuple[str, str]]] = defaultdict(list)
    for class_name, records in per_class.items():
        for record in records:
            by_hash[record["sha256"]].append((class_name, record["path"]))
    exact_duplicate_sets = [paths for paths in by_hash.values() if len(paths) > 1]
    cross_class_exact = [
        paths for paths in exact_duplicate_sets if len({c for c, _ in paths}) > 1
    ]

    class_reports = {}
    all_hashes: list[tuple[str, int, str]] = []
    for class_name in sorted(per_class):
        records = per_class[class_name]
        ok = [r for r in records if "error" not in r]
        hashed = [(r["path"], r["dhash"]) for r in ok]
        all_hashes.extend((r["path"], r["dhash"], class_name) for r in ok)
        near_groups = near_duplicate_groups(hashed)
        class_reports[class_name] = {
            "images": len(records),
            "readable": len(ok),
            "unreadable": len(records) - len(ok),
            "split_folders": dict(Counter(r["split_folder"] for r in records)),
            "formats": dict(Counter(r.get("format") for r in ok)),
            "exif_rotated": sum(1 for r in ok if r.get("exif_orientation") not in (None, 1)),
            "width": _summary([r["width"] for r in ok]),
            "height": _summary([r["height"] for r in ok]),
            "mean_brightness_0_255": _summary([r["mean_brightness"] for r in ok]),
            "blur_laplacian_var": _summary([r["blur_laplacian_var"] for r in ok]),
            "near_duplicate_groups": len(near_groups),
            "images_in_near_duplicate_groups": sum(len(g) for g in near_groups),
            "largest_near_duplicate_group": max((len(g) for g in near_groups), default=0),
        }

    # Cross-class near-duplicates: same picture filed under two labels.
    cross_class_near = []
    for first, second in close_hash_pairs([h for _, h, _ in all_hashes]):
        a, b = all_hashes[first], all_hashes[second]
        if a[2] != b[2]:
            cross_class_near.append([f"{a[2]}: {a[0]}", f"{b[2]}: {b[0]}"])

    existing = existing_word_classes()
    blur_values = sorted(r["blur_laplacian_var"] for r in readable)
    blur_threshold = blur_values[max(0, len(blur_values) // 20 - 1)] if blur_values else 0
    dark = [r["path"] for r in readable if r["mean_brightness"] < 40]
    bright = [r["path"] for r in readable if r["mean_brightness"] > 220]
    blurriest = [r["path"] for r in readable if r["blur_laplacian_var"] <= blur_threshold]

    counts = [report["images"] for report in class_reports.values()]
    return {
        "root": str(root),
        "class_count": len(class_reports),
        "image_count": len(images),
        "readable_image_count": len(readable),
        "images_per_class": _summary([float(c) for c in counts]),
        "imbalance_ratio_max_over_min": round(max(counts) / max(1, min(counts)), 2),
        "split_folders_found": sorted({s for _, s, _ in images if s}),
        "unreadable_files": unreadable,
        "exact_duplicate_sets": len(exact_duplicate_sets),
        "exact_duplicate_extra_files": sum(len(p) - 1 for p in exact_duplicate_sets),
        "cross_class_exact_duplicates": cross_class_exact,
        "cross_class_near_duplicates": cross_class_near[:200],
        "cross_class_near_duplicate_pairs": len(cross_class_near),
        "quality_flags": {
            "dark_images_mean_below_40": dark,
            "overexposed_images_mean_above_220": bright,
            "blurriest_5_percent": blurriest,
        },
        "classes": class_reports,
        "existing_word_overlap_candidates": {
            name: overlap_candidates(name, existing) for name in sorted(class_reports)
        },
        "notes": [
            "Read-only inspection: no source image was modified.",
            f"Near-duplicates use 64-bit dHash with Hamming distance <= {NEAR_DUPLICATE_DISTANCE}.",
            "Overlap candidates are exact text matches only and require human review.",
        ],
    }


def write_label_review_sheet(report: dict[str, Any], destination: Path) -> None:
    """CSV for a person to fill in verified Urdu/English meanings per class."""
    with destination.open("w", encoding="utf-8-sig", newline="") as target:
        writer = csv.writer(target)
        writer.writerow(
            [
                "folder_name",
                "image_count",
                "urdu_label",
                "english_label",
                "same_sign_as_existing_word",
                "include",
                "reviewer_notes",
            ]
        )
        for name, info in report["classes"].items():
            candidates = report["existing_word_overlap_candidates"].get(name, [])
            writer.writerow(
                [name, info["images"], "", "", "; ".join(candidates), "", ""]
            )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT)
    parser.add_argument("--output", type=Path, default=OUTPUT_ROOT)
    args = parser.parse_args()

    report = inspect(args.root)
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "inspection_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    sheet = args.output / "label_review_sheet.csv"
    write_label_review_sheet(report, sheet)

    print(f"Classes: {report['class_count']}  Images: {report['image_count']}  "
          f"Readable: {report['readable_image_count']}")
    print(f"Unreadable: {len(report['unreadable_files'])}  "
          f"Exact duplicate extra files: {report['exact_duplicate_extra_files']}  "
          f"Cross-class near-duplicate pairs: {report['cross_class_near_duplicate_pairs']}")
    for name, info in report["classes"].items():
        print(f"  {name}: {info['images']} images, "
              f"{info['images_in_near_duplicate_groups']} in near-duplicate groups")
    print(f"Report: {args.output / 'inspection_report.json'}")
    print(f"Label review sheet: {sheet}")


if __name__ == "__main__":
    main()
