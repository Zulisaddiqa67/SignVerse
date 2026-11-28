import argparse
import csv
import hashlib
import json
import sqlite3
import struct
import unicodedata
import zipfile
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any


SOURCE_URL = (
    "https://www.kaggle.com/datasets/saadbutt321/"
    "pakistan-sign-language-dataset?datasetVersionNumber=2"
)
DATA_ROOT = (
    Path(__file__).resolve().parents[1]
    / "dataset"
    / "PSL_dataset"
    / "datasets"
)
OUTPUT_ROOT = Path(__file__).resolve().parents[1] / "labels"
GROUPS = ("alphabets_dataset", "words_dataset")
EXPECTED_FRAMES = {"alphabets_dataset": 1720, "words_dataset": 706}


def clean_label(label: str) -> str:
    return "".join(
        character
        for character in label
        if unicodedata.category(character) != "Cf"
    ).strip()


def raw_zip_member_name(archive: zipfile.ZipFile, info: zipfile.ZipInfo) -> str:
    stream = archive.fp
    if stream is None:
        raise ValueError("The source archive is closed.")

    stream.seek(info.header_offset)
    header = stream.read(30)
    if len(header) != 30 or header[:4] != b"PK\x03\x04":
        raise ValueError(f"Invalid local ZIP header for {info.filename!r}.")

    name_length, extra_length = struct.unpack_from("<HH", header, 26)
    raw_name = stream.read(name_length)
    stream.seek(extra_length, 1)
    return raw_name.decode("utf-8", errors="strict")


def read_database_label_maps(
    archive: zipfile.ZipFile,
) -> tuple[set[str], dict[str, int], dict[str, str]]:
    try:
        database_bytes = archive.read("main_dataset.db")
    except KeyError as error:
        raise ValueError("The source archive has no main_dataset.db.") from error

    connection = sqlite3.connect(":memory:")
    try:
        connection.deserialize(database_bytes)
        alphabet_labels = {
            clean_label(row[0])
            for row in connection.execute(
                "SELECT DISTINCT label FROM rightHandDataset"
            )
        }
        word_counts = dict(
            connection.execute(
                "SELECT label, COUNT(*) FROM poseDataset GROUP BY label"
            )
        )
        english_counts = dict(
            connection.execute(
                "SELECT label, COUNT(*) FROM wordDataset GROUP BY label"
            )
        )
    except sqlite3.Error as error:
        raise ValueError(f"Could not read labels from main_dataset.db: {error}") from error
    finally:
        connection.close()

    cleaned_word_counts = {
        clean_label(label): count for label, count in word_counts.items()
    }
    english_by_count: dict[int, list[str]] = defaultdict(list)
    for label, count in english_counts.items():
        english_by_count[count].append(clean_label(label))

    english_labels: dict[str, str] = {}
    for urdu_label, count in cleaned_word_counts.items():
        matches = english_by_count.get(count, [])
        if len(matches) == 1:
            english_labels[urdu_label] = matches[0]

    return alphabet_labels, cleaned_word_counts, english_labels


def read_archive_recordings(
    archive: zipfile.ZipFile,
) -> dict[tuple[str, str], dict[str, Any]]:
    recordings: dict[tuple[str, str], dict[str, Any]] = {}
    for info in archive.infolist():
        if not info.filename.endswith("_keypoints.json"):
            continue

        member_name = raw_zip_member_name(archive, info)
        parts = member_name.split("/")
        if len(parts) != 6 or parts[0] != "PSL_dataset" or parts[1] != "datasets":
            continue

        group, label, timestamp, frame_name = (
            parts[2],
            clean_label(parts[3]),
            parts[4],
            parts[5],
        )
        if group not in GROUPS:
            continue

        key = (group, timestamp)
        record = recordings.setdefault(
            key,
            {"labels": set(), "frames": set(), "raw_labels": set()},
        )
        record["labels"].add(label)
        record["raw_labels"].add(parts[3])
        record["frames"].add(frame_name)
    return recordings


def read_local_recordings(
    data_root: Path,
) -> dict[tuple[str, str], dict[str, Any]]:
    recordings: dict[tuple[str, str], dict[str, Any]] = {}
    for group in GROUPS:
        group_root = data_root / group
        if not group_root.is_dir():
            raise ValueError(f"Dataset directory is missing: {group_root}")

        for frame_path in group_root.rglob("*_keypoints.json"):
            relative = frame_path.relative_to(group_root)
            if len(relative.parts) != 3:
                raise ValueError(
                    f"Expected class/recording/frame layout, found: {frame_path}"
                )
            raw_folder, timestamp, frame_name = relative.parts
            key = (group, timestamp)
            record = recordings.setdefault(
                key,
                {"raw_folder": raw_folder, "frames": set(), "paths": []},
            )
            if record["raw_folder"] != raw_folder:
                raise ValueError(
                    f"Recording timestamp {timestamp!r} appears under multiple folders."
                )
            if frame_name in record["frames"]:
                raise ValueError(f"Duplicate local frame: {frame_path}")
            record["frames"].add(frame_name)
            record["paths"].append(frame_path)
    return recordings


def write_csv(path: Path, fields: list[str], rows: list[dict[str, Any]]) -> None:
    with path.open("w", encoding="utf-8-sig", newline="") as output:
        writer = csv.DictWriter(output, fieldnames=fields)
        writer.writeheader()
        writer.writerows(rows)


def verify(archive_path: Path, data_root: Path, output_root: Path) -> dict[str, Any]:
    with zipfile.ZipFile(archive_path) as archive:
        alphabet_database_labels, word_database_counts, english_labels = (
            read_database_label_maps(archive)
        )
        source_recordings = read_archive_recordings(archive)

    local_recordings = read_local_recordings(data_root)
    source_alphabet_labels = {
        label
        for (group, _), record in source_recordings.items()
        if group == "alphabets_dataset"
        for label in record["labels"]
    }
    source_word_labels = {
        label
        for (group, _), record in source_recordings.items()
        if group == "words_dataset"
        for label in record["labels"]
    }
    if source_alphabet_labels != alphabet_database_labels:
        raise ValueError("Alphabet archive labels do not match main_dataset.db.")
    if source_word_labels != set(word_database_counts):
        raise ValueError("Word archive labels do not match main_dataset.db.")

    alphabet_rows: list[dict[str, Any]] = []
    word_rows: list[dict[str, Any]] = []
    errors: list[str] = []
    verified_frame_counts = Counter()
    class_recordings: dict[str, dict[str, set[str]]] = {
        group: defaultdict(set) for group in GROUPS
    }
    class_frames: dict[str, Counter[str]] = {
        group: Counter() for group in GROUPS
    }

    for (group, timestamp), local in sorted(local_recordings.items()):
        source = source_recordings.get((group, timestamp))
        if source is None or len(source["labels"]) != 1:
            status = "unmatched" if source is None else "ambiguous_source_label"
            errors.append(f"{group}/{timestamp}: {status}")
            source_label = ""
            source_frames: set[str] = set()
        else:
            source_label = next(iter(source["labels"]))
            source_frames = source["frames"]
            status = (
                "verified_exact_frames"
                if local["frames"] == source_frames
                else "verified_label_frame_set_mismatch"
            )
            if local["frames"] != source_frames:
                errors.append(f"{group}/{timestamp}: source/local frame names differ")
            verified_frame_counts[group] += len(local["frames"])
            class_recordings[group][source_label].add(timestamp)
            class_frames[group][source_label] += len(local["frames"])

        common = {
            "raw_folder_name": local["raw_folder"],
            "recording_timestamp": timestamp,
            "json_frame_count": len(local["frames"]),
            "source_archive_frame_count": len(source_frames),
            "verification_status": status,
        }
        if group == "alphabets_dataset":
            alphabet_rows.append(
                {
                    **common,
                    "urdu_label": source_label,
                }
            )
        else:
            word_rows.append(
                {
                    **common,
                    "urdu_label": source_label,
                    "english_label": english_labels.get(source_label, ""),
                }
            )
            if source_label not in english_labels:
                errors.append(
                    f"{group}/{timestamp}: English label has no unique database match"
                )

    for group, expected in EXPECTED_FRAMES.items():
        actual = sum(
            len(record["frames"])
            for key, record in local_recordings.items()
            if key[0] == group
        )
        if actual != expected:
            errors.append(f"{group}: expected {expected} frames, found {actual}")

    output_root.mkdir(parents=True, exist_ok=True)
    write_csv(
        output_root / "alphabet_recordings.csv",
        [
            "raw_folder_name",
            "urdu_label",
            "recording_timestamp",
            "json_frame_count",
            "source_archive_frame_count",
            "verification_status",
        ],
        alphabet_rows,
    )
    write_csv(
        output_root / "word_recordings.csv",
        [
            "raw_folder_name",
            "urdu_label",
            "english_label",
            "recording_timestamp",
            "json_frame_count",
            "source_archive_frame_count",
            "verification_status",
        ],
        word_rows,
    )

    alphabet_labels = [
        {
            "urdu_label": label,
            "recording_count": len(class_recordings["alphabets_dataset"][label]),
            "json_frame_count": class_frames["alphabets_dataset"][label],
            "raw_folder_names": sorted(
                {
                    row["raw_folder_name"]
                    for row in alphabet_rows
                    if row["urdu_label"] == label
                }
            ),
        }
        for label in sorted(class_recordings["alphabets_dataset"])
    ]
    word_labels = [
        {
            "urdu_label": label,
            "english_label": english_labels[label],
            "recording_count": len(class_recordings["words_dataset"][label]),
            "json_frame_count": class_frames["words_dataset"][label],
            "raw_folder_names": sorted(
                {
                    row["raw_folder_name"]
                    for row in word_rows
                    if row["urdu_label"] == label
                }
            ),
        }
        for label in sorted(class_recordings["words_dataset"])
        if label in english_labels
    ]

    report = {
        "source_archive_name": archive_path.name,
        "source_archive_sha256": hashlib.sha256(archive_path.read_bytes()).hexdigest(),
        "source_url": SOURCE_URL,
        "dataset_root": str(data_root),
        "verified": not errors,
        "local_recordings": {
            group: sum(1 for key in local_recordings if key[0] == group)
            for group in GROUPS
        },
        "local_json_frames": {
            group: sum(
                len(record["frames"])
                for key, record in local_recordings.items()
                if key[0] == group
            )
            for group in GROUPS
        },
        "exact_archive_frame_matches": dict(verified_frame_counts),
        "alphabet_class_count": len(alphabet_labels),
        "word_class_count": len(word_labels),
        "errors": errors,
    }
    (output_root / "verification_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    (output_root / "alphabet_labels.json").write_text(
        json.dumps(
            {
                "source_url": SOURCE_URL,
                "classes": alphabet_labels,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    (output_root / "word_labels.json").write_text(
        json.dumps(
            {
                "source_url": SOURCE_URL,
                "english_labels_source": "main_dataset.db wordDataset labels",
                "english_pairing": "unique matching class sample count",
                "classes": word_labels,
            },
            ensure_ascii=False,
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )
    return report


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Verify local PSL recording labels against the Kaggle v2 archive."
    )
    parser.add_argument(
        "--archive",
        required=True,
        type=Path,
        help="Path to the original Kaggle v2 ZIP archive.",
    )
    parser.add_argument("--data-root", type=Path, default=DATA_ROOT)
    parser.add_argument("--output-root", type=Path, default=OUTPUT_ROOT)
    args = parser.parse_args()

    report = verify(args.archive, args.data_root, args.output_root)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    if not report["verified"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
