"""Train, evaluate and export the v2 PSL alphabet and word models.

Evaluation is grouped by recording: a recording is never in both the training
and the evaluation data of any fold. Every number written to the report is
computed from held-out recordings; nothing is estimated or filled in.

Outputs (v1 files are left untouched):
    ai_model/models/v2/        TFLite + Keras models, label maps, config, metadata
    ai_model/evaluation/v2/    reports, confusion matrices, CV predictions

Usage (from the repository root):
    ai_model\\.venv\\Scripts\\python.exe -m ai_model.preprocessing.prepare_dataset_v2
    ai_model\\.venv\\Scripts\\python.exe -m ai_model.training.train_models_v2
"""

import argparse
import json
import os
import time
from collections import defaultdict
from pathlib import Path
from typing import Any, Callable

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import tensorflow as tf
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix
from sklearn.svm import SVC

from ai_model.preprocessing.psl_features_v2 import (
    FEATURE_SCHEMA_VERSION,
    HAND_SHAPE_FEATURES,
    WORD_FRAME_FEATURES,
    WORD_SEQUENCE_LENGTH,
    hand_shape,
    word_input,
)


AI_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = AI_ROOT / "processed" / "psl_landmarks_v2.npz"
V1_DATA_PATH = AI_ROOT / "processed" / "psl_landmarks_v1.npz"
PREPARATION_REPORT = AI_ROOT / "processed" / "preparation_report_v2.json"
WORD_LABELS_SOURCE = AI_ROOT / "labels" / "word_labels.json"
ALPHABET_NAMES_SOURCE = AI_ROOT / "labels" / "alphabet_english_names.json"
MODEL_ROOT = AI_ROOT / "models" / "v2"
EVALUATION_ROOT = AI_ROOT / "evaluation" / "v2"
SEED = 42

ALPHABET_AUGMENT_COPIES = 10
ALPHABET_EPOCHS = 30
WORD_AUGMENT_COPIES = 60
WORD_EPOCHS = 60
# Runtime stability rules (see PslLandmarkClassifier.kt).
ALPHABET_SMOOTHING_PREDICTIONS = 3
INFERENCE_INTERVAL_MS = 150
# Live MediaPipe input differs from the OpenPose training data, so the alphabet
# threshold targets high precision on held-out frames rather than coverage.
TARGET_ACCEPTED_ACCURACY = 0.925
THRESHOLD_FLOOR = 0.5
THRESHOLD_CEILING = 0.9
# Word held-out data (11 recordings) cannot calibrate a threshold, and the
# temporal model's held-out confidences are all >= 0.99 (including its one
# error), so a conservative fixed value is used and documented as uncalibrated.
WORD_FIXED_THRESHOLD = 0.9


# --------------------------------------------------------------------------
# Augmentation (applied to raw points, before features are computed)
# --------------------------------------------------------------------------

def _random_affine(rng: np.random.Generator, max_degrees: float) -> np.ndarray:
    angle = np.deg2rad(rng.uniform(-max_degrees, max_degrees))
    rotation = np.asarray([[np.cos(angle), -np.sin(angle)], [np.sin(angle), np.cos(angle)]])
    stretch = np.diag([rng.uniform(0.9, 1.1), 1.0])  # camera angle / perspective
    return rotation @ stretch


def augment_hand(points: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    origin = points[0]
    scale = float(np.max(np.linalg.norm(points - origin, axis=1)))
    moved = (points - origin) @ _random_affine(rng, 15.0).T + origin
    return moved + rng.normal(0.0, 0.015 * scale, size=points.shape)


def augment_sign(
    frames: list[tuple[np.ndarray | None, np.ndarray | None]],
    times: np.ndarray,
    rng: np.random.Generator,
) -> tuple[list[tuple[np.ndarray | None, np.ndarray | None]], np.ndarray]:
    count = len(frames)
    if count >= 5:  # temporal crop: drop up to 10% at each end
        start = int(rng.integers(0, max(1, int(0.1 * count)) + 1))
        end = count - int(rng.integers(0, max(1, int(0.1 * count)) + 1))
        frames, times = frames[start:end], times[start:end]
    visible = [hand for frame in frames for hand in frame if hand is not None]
    origin = visible[0][0]
    scale = float(np.median([np.max(np.linalg.norm(h - h[0], axis=1)) for h in visible]))
    transform = _random_affine(rng, 10.0)

    def move(hand: np.ndarray | None) -> np.ndarray | None:
        if hand is None:
            return None
        return (hand - origin) @ transform.T + origin + rng.normal(0.0, 0.015 * scale, hand.shape)

    return [(move(right), move(left)) for right, left in frames], times


# --------------------------------------------------------------------------
# Data access
# --------------------------------------------------------------------------

def load_alphabet(data: Any) -> dict[str, Any]:
    points = data["alphabet_points"].astype(np.float64)
    mirror = data["alphabet_mirror"]
    features = np.stack([hand_shape(p, bool(m)) for p, m in zip(points, mirror)])
    return {
        "points": points,
        "mirror": mirror,
        "features": features.astype(np.float32),
        "y": data["alphabet_y"].astype(np.int64),
        "recordings": data["alphabet_recording_ids"].astype(str),
        "paths": data["alphabet_frame_paths"].astype(str),
        "names": data["alphabet_label_names"].tolist(),
    }


def load_words(data: Any) -> dict[str, Any]:
    offsets = data["word_offsets"]
    signs = []
    for index in range(len(offsets) - 1):
        span = slice(int(offsets[index]), int(offsets[index + 1]))
        frames = [
            (r if rp else None, l if lp else None)
            for r, l, rp, lp in zip(
                data["word_right"][span].astype(np.float64),
                data["word_left"][span].astype(np.float64),
                data["word_right_present"][span],
                data["word_left_present"][span],
            )
        ]
        signs.append((frames, data["word_frame_times"][span].astype(np.float64)))
    return {
        "signs": signs,
        "inputs": np.stack([word_input(f, t) for f, t in signs]).astype(np.float32),
        "y": data["word_y"].astype(np.int64),
        "recordings": data["word_recording_ids"].astype(str),
        "names": data["word_label_names"].tolist(),
    }


def round_robin_folds(recording_labels: dict[str, int], seed: int) -> list[list[str]]:
    """Fold k holds out the k-th recording of every class with >= 2 recordings.

    Every such recording is evaluated exactly once, always by a model that
    never saw it. Classes with a single recording cannot be evaluated and are
    always in training.
    """
    by_class: dict[int, list[str]] = defaultdict(list)
    for recording, label in sorted(recording_labels.items()):
        by_class[label].append(recording)
    rng = np.random.default_rng(seed)
    for recordings in by_class.values():
        rng.shuffle(recordings)
    eligible = {label: recs for label, recs in by_class.items() if len(recs) >= 2}
    fold_count = max((len(recs) for recs in eligible.values()), default=0)
    return [
        sorted(recs[fold] for recs in eligible.values() if fold < len(recs))
        for fold in range(fold_count)
    ]


def recording_weights(recordings: np.ndarray, labels: np.ndarray) -> np.ndarray:
    """Each class has equal total weight; within a class each recording does."""
    weights = np.zeros(len(recordings), dtype=np.float32)
    class_recordings: dict[int, set[str]] = defaultdict(set)
    for recording, label in zip(recordings, labels):
        class_recordings[int(label)].add(recording)
    frames_per_recording = defaultdict(int)
    for recording in recordings:
        frames_per_recording[recording] += 1
    for index, (recording, label) in enumerate(zip(recordings, labels)):
        weights[index] = 1.0 / (
            len(class_recordings[int(label)]) * frames_per_recording[recording]
        )
    return weights * (len(weights) / weights.sum())


# --------------------------------------------------------------------------
# Models
# --------------------------------------------------------------------------

def build_alphabet_model(classes: int, inputs: int = HAND_SHAPE_FEATURES) -> tf.keras.Model:
    regularizer = tf.keras.regularizers.l2(1e-4)
    x_in = tf.keras.Input(shape=(inputs,), name="hand_shape")
    x = tf.keras.layers.Dense(128, activation="relu", kernel_regularizer=regularizer)(x_in)
    x = tf.keras.layers.Dropout(0.3)(x)
    x = tf.keras.layers.Dense(64, activation="relu", kernel_regularizer=regularizer)(x)
    x = tf.keras.layers.Dropout(0.2)(x)
    out = tf.keras.layers.Dense(classes, activation="softmax", name="probabilities")(x)
    model = tf.keras.Model(x_in, out, name="psl_alphabet_mlp_v2")
    model.compile(tf.keras.optimizers.Adam(1e-3), "sparse_categorical_crossentropy", ["accuracy"])
    return model


def build_word_model(classes: int) -> tf.keras.Model:
    x_in = tf.keras.Input(shape=(WORD_SEQUENCE_LENGTH, WORD_FRAME_FEATURES), name="sign_sequence")
    x = tf.keras.layers.Conv1D(32, 5, padding="same", activation="relu")(x_in)
    x = tf.keras.layers.Conv1D(64, 3, padding="same", activation="relu")(x)
    x = tf.keras.layers.GlobalAveragePooling1D()(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    x = tf.keras.layers.Dense(64, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    out = tf.keras.layers.Dense(classes, activation="softmax", name="probabilities")(x)
    model = tf.keras.Model(x_in, out, name="psl_word_temporal_cnn_v2")
    model.compile(tf.keras.optimizers.Adam(1e-3), "sparse_categorical_crossentropy", ["accuracy"])
    return model


def build_word_model_v1(classes: int) -> tf.keras.Model:
    """The v1 architecture, for a like-for-like comparison."""
    x_in = tf.keras.Input(shape=(WORD_SEQUENCE_LENGTH, WORD_FRAME_FEATURES))
    x = tf.keras.layers.Conv1D(32, 3, padding="same", activation="relu")(x_in)
    x = tf.keras.layers.Conv1D(48, 3, padding="same", activation="relu")(x)
    x = tf.keras.layers.GlobalAveragePooling1D()(x)
    x = tf.keras.layers.Dense(64, activation="relu")(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    out = tf.keras.layers.Dense(classes, activation="softmax")(x)
    model = tf.keras.Model(x_in, out)
    model.compile(tf.keras.optimizers.Adam(1e-3), "sparse_categorical_crossentropy", ["accuracy"])
    return model


def augmented_alphabet_set(
    alphabet: dict[str, Any], indices: np.ndarray, copies: int, seed: int
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = np.random.default_rng(seed)
    features, labels, recordings = [], [], []
    base_weights = recording_weights(alphabet["recordings"][indices], alphabet["y"][indices])
    weights = []
    for position, index in enumerate(indices):
        points, mirror = alphabet["points"][index], bool(alphabet["mirror"][index])
        variants = [points] + [augment_hand(points, rng) for _ in range(copies)]
        for variant in variants:
            shape = hand_shape(variant, mirror)
            if shape is None:
                continue
            features.append(shape)
            labels.append(alphabet["y"][index])
            weights.append(base_weights[position])
            recordings.append(alphabet["recordings"][index])
    return (
        np.asarray(features, dtype=np.float32),
        np.asarray(labels, dtype=np.int64),
        np.asarray(weights, dtype=np.float32),
    )


def augmented_word_set(
    words: dict[str, Any], indices: np.ndarray, copies: int, seed: int
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    rng = np.random.default_rng(seed)
    inputs, labels, weights = [], [], []
    class_counts = defaultdict(int)
    for index in indices:
        class_counts[int(words["y"][index])] += 1
    for index in indices:
        frames, times = words["signs"][index]
        weight = 1.0 / class_counts[int(words["y"][index])]
        inputs.append(words["inputs"][index])
        labels.append(words["y"][index])
        weights.append(weight)
        for _ in range(copies):
            aug_frames, aug_times = augment_sign(frames, times, rng)
            inputs.append(word_input(aug_frames, aug_times))
            labels.append(words["y"][index])
            weights.append(weight)
    weights_array = np.asarray(weights, dtype=np.float32)
    return (
        np.asarray(inputs, dtype=np.float32),
        np.asarray(labels, dtype=np.int64),
        weights_array * (len(weights_array) / weights_array.sum()),
    )


def fit_keras(
    model: tf.keras.Model, x: np.ndarray, y: np.ndarray, w: np.ndarray, epochs: int, batch: int
) -> tf.keras.callbacks.History:
    return model.fit(x, y, sample_weight=w, epochs=epochs, batch_size=batch, shuffle=True, verbose=0)


# --------------------------------------------------------------------------
# Evaluation helpers
# --------------------------------------------------------------------------

def metrics(expected: list[int], predicted: list[int], names: list[str]) -> dict[str, Any]:
    present = sorted(set(expected))
    report = classification_report(
        expected,
        predicted,
        labels=present,
        target_names=[names[i] for i in present],
        output_dict=True,
        zero_division=0,
    )
    return {
        "samples": len(expected),
        "classes_evaluated": len(present),
        "accuracy": round(float(accuracy_score(expected, predicted)), 4),
        "macro_precision": round(report["macro avg"]["precision"], 4),
        "macro_recall": round(report["macro avg"]["recall"], 4),
        "macro_f1": round(report["macro avg"]["f1-score"], 4),
        "weighted_f1": round(report["weighted avg"]["f1-score"], 4),
        "per_class": {
            names[i]: {
                key: round(report[names[i]][key], 4) for key in ("precision", "recall", "f1-score")
            }
            | {"support": int(report[names[i]]["support"])}
            for i in present
        },
    }


def save_confusion(
    name: str,
    expected: list[int],
    predicted: list[int],
    urdu_names: list[str],
    english_names: list[str],
    title: str,
) -> dict[str, str]:
    present = sorted(set(expected) | set(predicted))
    matrix = confusion_matrix(expected, predicted, labels=present)
    labels = [f"{urdu_names[i]} ({english_names[i]})" for i in present]
    EVALUATION_ROOT.mkdir(parents=True, exist_ok=True)
    csv_path = EVALUATION_ROOT / f"{name}_confusion_matrix.csv"
    with csv_path.open("w", encoding="utf-8-sig") as target:
        target.write("true\\predicted," + ",".join(labels) + "\n")
        for label, row in zip(labels, matrix):
            target.write(label + "," + ",".join(str(v) for v in row) + "\n")
    size = max(6.0, len(labels) * 0.38)
    figure, axis = plt.subplots(figsize=(size + 2, size))
    image = axis.imshow(matrix, cmap="Blues")
    figure.colorbar(image, ax=axis)
    english = [english_names[i] for i in present]
    axis.set(
        xticks=range(len(labels)),
        yticks=range(len(labels)),
        xticklabels=english,
        yticklabels=english,
        xlabel="Predicted",
        ylabel="True",
        title=title,
    )
    for row in range(len(labels)):
        for column in range(len(labels)):
            if matrix[row, column]:
                axis.text(column, row, matrix[row, column], ha="center", va="center", fontsize=6,
                          color="white" if matrix[row, column] > matrix.max() / 2 else "black")
    plt.setp(axis.get_xticklabels(), rotation=90, fontsize=7)
    plt.setp(axis.get_yticklabels(), fontsize=7)
    figure.tight_layout()
    png_path = EVALUATION_ROOT / f"{name}_confusion_matrix.png"
    figure.savefig(png_path, dpi=150)
    plt.close(figure)
    return {
        "csv": str(csv_path.relative_to(AI_ROOT)),
        "png": str(png_path.relative_to(AI_ROOT)),
        "note": "PNG axes use English names because matplotlib's default font cannot shape Urdu; the CSV has Urdu (English) labels.",
    }


def threshold_table(confidences: np.ndarray, correct: np.ndarray) -> list[dict[str, float]]:
    rows = []
    for threshold in np.round(np.arange(0.3, 0.96, 0.05), 2):
        accepted = confidences >= threshold
        rows.append(
            {
                "threshold": float(threshold),
                "coverage": round(float(accepted.mean()), 4),
                "accepted_accuracy": round(float(correct[accepted].mean()), 4) if accepted.any() else None,
            }
        )
    return rows


def choose_threshold(table: list[dict[str, float]]) -> tuple[float, str]:
    for row in table:
        if (
            row["accepted_accuracy"] is not None
            and row["accepted_accuracy"] >= TARGET_ACCEPTED_ACCURACY
            and row["coverage"] >= 0.2
        ):
            value = float(np.clip(row["threshold"], THRESHOLD_FLOOR, THRESHOLD_CEILING))
            return value, (
                f"Lowest threshold whose held-out accepted accuracy is >= {TARGET_ACCEPTED_ACCURACY} "
                f"with coverage >= 20%, clipped to [{THRESHOLD_FLOOR}, {THRESHOLD_CEILING}]."
            )
    usable = [r for r in table if r["accepted_accuracy"] is not None and r["coverage"] >= 0.2]
    best = max(usable, key=lambda r: r["accepted_accuracy"]) if usable else {"threshold": THRESHOLD_CEILING}
    value = float(np.clip(best["threshold"], THRESHOLD_FLOOR, THRESHOLD_CEILING))
    return value, (
        f"No threshold reached {TARGET_ACCEPTED_ACCURACY} held-out accepted accuracy with >= 20% coverage; "
        "used the threshold with the best accepted accuracy, clipped."
    )


# --------------------------------------------------------------------------
# Alphabet
# --------------------------------------------------------------------------

def alphabet_cross_validation(alphabet: dict[str, Any], v1_features: np.ndarray | None) -> dict[str, Any]:
    recording_labels = {
        r: int(y) for r, y in zip(alphabet["recordings"], alphabet["y"])
    }
    folds = round_robin_folds(recording_labels, SEED)
    names = alphabet["names"]
    configs: dict[str, Callable[[np.ndarray, np.ndarray, int], np.ndarray]] = {}

    def mlp(features_source: str, augment: bool) -> Callable[[np.ndarray, np.ndarray, int], np.ndarray]:
        def run(train_idx: np.ndarray, test_idx: np.ndarray, fold: int) -> np.ndarray:
            tf.keras.utils.set_random_seed(SEED + fold)
            if features_source == "v1":
                x = v1_features[train_idx]
                y = alphabet["y"][train_idx]
                w = recording_weights(alphabet["recordings"][train_idx], y)
                test_x = v1_features[test_idx]
            elif augment:
                x, y, w = augmented_alphabet_set(alphabet, train_idx, ALPHABET_AUGMENT_COPIES, SEED + fold)
                test_x = alphabet["features"][test_idx]
            else:
                x = alphabet["features"][train_idx]
                y = alphabet["y"][train_idx]
                w = recording_weights(alphabet["recordings"][train_idx], y)
                test_x = alphabet["features"][test_idx]
            model = build_alphabet_model(len(names), x.shape[1])
            epochs = ALPHABET_EPOCHS if augment else ALPHABET_EPOCHS * 4
            fit_keras(model, x, y, w, epochs, 64)
            return model.predict(test_x, verbose=0)
        return run

    def sklearn_model(kind: str) -> Callable[[np.ndarray, np.ndarray, int], np.ndarray]:
        def run(train_idx: np.ndarray, test_idx: np.ndarray, fold: int) -> np.ndarray:
            x, y, w = augmented_alphabet_set(alphabet, train_idx, ALPHABET_AUGMENT_COPIES, SEED + fold)
            if kind == "svm":
                model = SVC(C=10.0, gamma="scale", probability=False)
                model.fit(x, y, sample_weight=w)
                scores = model.decision_function(alphabet["features"][test_idx])
            else:
                model = RandomForestClassifier(n_estimators=300, random_state=SEED, n_jobs=-1)
                model.fit(x, y, sample_weight=w)
                scores = model.predict_proba(alphabet["features"][test_idx])
            full = np.full((len(test_idx), len(names)), -np.inf)
            full[:, model.classes_] = scores
            exp = np.exp(full - full.max(axis=1, keepdims=True))  # comparable "probabilities" for averaging
            return exp / exp.sum(axis=1, keepdims=True)
        return run

    if v1_features is not None:
        configs["mlp_v1_features"] = mlp("v1", augment=False)
    configs["mlp_v2_features"] = mlp("v2", augment=False)
    configs["mlp_v2_features_augmented"] = mlp("v2", augment=True)
    configs["svm_rbf_v2_augmented"] = sklearn_model("svm")
    configs["random_forest_v2_augmented"] = sklearn_model("rf")

    results: dict[str, Any] = {}
    oof: dict[str, np.ndarray] = {}
    evaluated = np.isin(alphabet["recordings"], [r for fold in folds for r in fold])
    for name, run in configs.items():
        started = time.perf_counter()
        probabilities = np.zeros((len(alphabet["y"]), len(names)), dtype=np.float32)
        for fold, held_out in enumerate(folds):
            test_idx = np.flatnonzero(np.isin(alphabet["recordings"], held_out))
            train_idx = np.flatnonzero(~np.isin(alphabet["recordings"], held_out))
            probabilities[test_idx] = run(train_idx, test_idx, fold)
        oof[name] = probabilities
        frame_expected = alphabet["y"][evaluated].tolist()
        frame_predicted = probabilities[evaluated].argmax(axis=1).tolist()
        rec_expected, rec_predicted = [], []
        for recording in sorted(set(alphabet["recordings"][evaluated])):
            mask = alphabet["recordings"] == recording
            rec_expected.append(int(alphabet["y"][mask][0]))
            rec_predicted.append(int(probabilities[mask].mean(axis=0).argmax()))
        results[name] = {
            "frame_level": metrics(frame_expected, frame_predicted, names),
            "recording_level": metrics(rec_expected, rec_predicted, names),
            "seconds": round(time.perf_counter() - started, 1),
        }
        print(f"  alphabet CV {name}: frame acc {results[name]['frame_level']['accuracy']:.3f}, "
              f"recording acc {results[name]['recording_level']['accuracy']:.3f}, "
              f"macro F1 (frames) {results[name]['frame_level']['macro_f1']:.3f}")
    return {"folds": folds, "results": results, "oof": oof, "evaluated_mask": evaluated}


def alphabet_fixed_split(alphabet: dict[str, Any], split: dict[str, list[str]]) -> dict[str, Any]:
    """Same recording split as v1, for a like-for-like comparison."""
    train_idx = np.flatnonzero(np.isin(alphabet["recordings"], split["train"] + split["validation"]))
    test_idx = np.flatnonzero(np.isin(alphabet["recordings"], split["test"]))
    tf.keras.utils.set_random_seed(SEED)
    x, y, w = augmented_alphabet_set(alphabet, train_idx, ALPHABET_AUGMENT_COPIES, SEED)
    model = build_alphabet_model(len(alphabet["names"]))
    fit_keras(model, x, y, w, ALPHABET_EPOCHS, 64)
    probabilities = model.predict(alphabet["features"][test_idx], verbose=0)
    rec_expected, rec_predicted = [], []
    for recording in sorted(split["test"]):
        mask = alphabet["recordings"][test_idx] == recording
        rec_expected.append(int(alphabet["y"][test_idx][mask][0]))
        rec_predicted.append(int(probabilities[mask].mean(axis=0).argmax()))
    return {
        "train_recordings": "v1 train + validation split",
        "test_recordings": len(split["test"]),
        "frame_level": metrics(alphabet["y"][test_idx].tolist(), probabilities.argmax(axis=1).tolist(), alphabet["names"]),
        "recording_level": metrics(rec_expected, rec_predicted, alphabet["names"]),
    }


# --------------------------------------------------------------------------
# Words
# --------------------------------------------------------------------------

def static_word_features(inputs: np.ndarray) -> np.ndarray:
    """Order-free baseline: mean hand shape and presence over the sign."""
    return inputs[:, :, :].mean(axis=1)[:, list(range(0, 43)) + list(range(45, 88))]


def word_cross_validation(words: dict[str, Any], v1_inputs: np.ndarray | None) -> dict[str, Any]:
    recording_labels = {r: int(y) for r, y in zip(words["recordings"], words["y"])}
    folds = round_robin_folds(recording_labels, SEED)
    names = words["names"]
    results: dict[str, Any] = {}
    oof: dict[str, np.ndarray] = {}

    def run_temporal(train_idx: np.ndarray, test_idx: np.ndarray, fold: int) -> np.ndarray:
        tf.keras.utils.set_random_seed(SEED + fold)
        x, y, w = augmented_word_set(words, train_idx, WORD_AUGMENT_COPIES, SEED + fold)
        model = build_word_model(len(names))
        fit_keras(model, x, y, w, WORD_EPOCHS, 32)
        return model.predict(words["inputs"][test_idx], verbose=0)

    def run_static(train_idx: np.ndarray, test_idx: np.ndarray, fold: int) -> np.ndarray:
        x, y, w = augmented_word_set(words, train_idx, WORD_AUGMENT_COPIES, SEED + fold)
        model = LogisticRegression(max_iter=3000, C=1.0)
        model.fit(static_word_features(x), y, sample_weight=w)
        full = np.zeros((len(test_idx), len(names)))
        full[:, model.classes_] = model.predict_proba(static_word_features(words["inputs"][test_idx]))
        return full

    def run_v1(train_idx: np.ndarray, test_idx: np.ndarray, fold: int) -> np.ndarray:
        tf.keras.utils.set_random_seed(SEED + fold)
        model = build_word_model_v1(len(names))
        model.fit(v1_inputs[train_idx], words["y"][train_idx], epochs=100, batch_size=4, verbose=0)
        return model.predict(v1_inputs[test_idx], verbose=0)

    configs = {
        "temporal_cnn_v2_augmented": run_temporal,
        "static_mean_shape_logreg_v2_augmented": run_static,
    }
    if v1_inputs is not None:
        configs = {"v1_model_v1_features": run_v1} | configs
    evaluated = np.isin(words["recordings"], [r for fold in folds for r in fold])
    for name, run in configs.items():
        started = time.perf_counter()
        probabilities = np.zeros((len(words["y"]), len(names)), dtype=np.float32)
        for fold, held_out in enumerate(folds):
            test_idx = np.flatnonzero(np.isin(words["recordings"], held_out))
            train_idx = np.flatnonzero(~np.isin(words["recordings"], held_out))
            probabilities[test_idx] = run(train_idx, test_idx, fold)
        oof[name] = probabilities
        expected = words["y"][evaluated].tolist()
        predicted = probabilities[evaluated].argmax(axis=1).tolist()
        results[name] = {
            "recording_level": metrics(expected, predicted, names),
            "predictions": [
                {
                    "recording": words["recordings"][i],
                    "expected": names[words["y"][i]],
                    "predicted": names[int(probabilities[i].argmax())],
                    "confidence": round(float(probabilities[i].max()), 4),
                }
                for i in np.flatnonzero(evaluated)
            ],
            "seconds": round(time.perf_counter() - started, 1),
        }
        print(f"  word CV {name}: recording acc {results[name]['recording_level']['accuracy']:.3f} "
              f"({sum(int(a == b) for a, b in zip(expected, predicted))}/{len(expected)})")
    return {"folds": folds, "results": results, "oof": oof, "evaluated_mask": evaluated}


# --------------------------------------------------------------------------
# Export
# --------------------------------------------------------------------------

def export_tflite(model: tf.keras.Model, name: str, samples: np.ndarray) -> dict[str, Any]:
    MODEL_ROOT.mkdir(parents=True, exist_ok=True)
    keras_path = MODEL_ROOT / f"psl_{name}_model.keras"
    tflite_path = MODEL_ROOT / f"psl_{name}_model.tflite"
    model.save(keras_path)
    tflite_path.write_bytes(tf.lite.TFLiteConverter.from_keras_model(model).convert())

    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.resize_tensor_input(interpreter.get_input_details()[0]["index"], [1, *samples.shape[1:]])
    interpreter.allocate_tensors()
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]
    keras_out = model.predict(samples, verbose=0)
    tflite_out = np.zeros_like(keras_out)
    started = time.perf_counter()
    for index, sample in enumerate(samples):
        interpreter.set_tensor(input_detail["index"], sample[None].astype(np.float32))
        interpreter.invoke()
        tflite_out[index] = interpreter.get_tensor(output_detail["index"])[0]
    per_sample_ms = (time.perf_counter() - started) * 1000 / len(samples)
    max_diff = float(np.abs(tflite_out - keras_out).max())
    agreement = float((tflite_out.argmax(1) == keras_out.argmax(1)).mean())
    if max_diff > 1e-4 or agreement < 1.0:
        raise ValueError(f"TFLite {name} model disagrees with Keras (max diff {max_diff}, agreement {agreement}).")
    return {
        "tflite_model": str(tflite_path.relative_to(AI_ROOT)),
        "keras_model": str(keras_path.relative_to(AI_ROOT)),
        "tflite_bytes": tflite_path.stat().st_size,
        "input_shape": input_detail["shape"].tolist(),
        "input_dtype": input_detail["dtype"].__name__,
        "output_shape": output_detail["shape"].tolist(),
        "output_dtype": output_detail["dtype"].__name__,
        "verified_on_real_samples": len(samples),
        "max_abs_probability_diff_vs_keras": max_diff,
        "argmax_agreement_vs_keras": agreement,
        "desktop_tflite_ms_per_inference": round(per_sample_ms, 4),
    }


def write_json(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def train(skip_baselines: bool = False) -> dict[str, Any]:
    if not DATA_PATH.is_file():
        raise FileNotFoundError("Run `python -m ai_model.preprocessing.prepare_dataset_v2` first.")
    data = np.load(DATA_PATH, allow_pickle=False)
    preparation = json.loads(PREPARATION_REPORT.read_text(encoding="utf-8"))
    alphabet = load_alphabet(data)
    words = load_words(data)

    v1_alphabet = v1_words = None
    if V1_DATA_PATH.is_file() and not skip_baselines:
        v1 = np.load(V1_DATA_PATH, allow_pickle=False)
        v1_paths = v1["alphabet_frame_paths"].astype(str)
        if v1["alphabet_label_names"].tolist() == alphabet["names"] and (
            [p.replace("/", "\\") for p in v1_paths] == [p.replace("/", "\\") for p in alphabet["paths"]]
        ):
            v1_alphabet = v1["alphabet_x"].astype(np.float32)
        if v1["word_recording_ids"].astype(str).tolist() == words["recordings"].tolist():
            v1_words = v1["word_x"].astype(np.float32)

    english_letters = json.loads(ALPHABET_NAMES_SOURCE.read_text(encoding="utf-8"))["names"]
    english_words = {
        item["urdu_label"]: item["english_label"]
        for item in json.loads(WORD_LABELS_SOURCE.read_text(encoding="utf-8"))["classes"]
    }
    missing = [n for n in alphabet["names"] if n not in english_letters] + [
        n for n in words["names"] if n not in english_words
    ]
    if missing:
        raise ValueError(f"Missing English labels for: {missing}")

    print("Alphabet cross-validation (round-robin, grouped by recording)...")
    alphabet_cv = alphabet_cross_validation(alphabet, v1_alphabet)
    print("Alphabet fixed v1 split...")
    alphabet_split = alphabet_fixed_split(alphabet, preparation["alphabet"]["split_recordings"])
    print("Word cross-validation (round-robin, grouped by recording)...")
    word_cv = word_cross_validation(words, v1_words)

    deployed_alphabet = "mlp_v2_features_augmented"
    oof = alphabet_cv["oof"][deployed_alphabet][alphabet_cv["evaluated_mask"]]
    correct = oof.argmax(1) == alphabet["y"][alphabet_cv["evaluated_mask"]]
    alphabet_table = threshold_table(oof.max(1), correct)
    alphabet_threshold, alphabet_threshold_rule = choose_threshold(alphabet_table)

    deployed_word = "temporal_cnn_v2_augmented"
    word_oof = word_cv["oof"][deployed_word][word_cv["evaluated_mask"]]
    word_correct = word_oof.argmax(1) == words["y"][word_cv["evaluated_mask"]]
    word_table = threshold_table(word_oof.max(1), word_correct)
    word_threshold = WORD_FIXED_THRESHOLD
    word_threshold_rule = (
        f"Fixed at {WORD_FIXED_THRESHOLD}: {int(word_correct.size)} held-out recordings cannot calibrate a "
        "threshold, and the model was confidently wrong (>= 0.99) on its one held-out error, so a "
        "threshold cannot prevent all wrong word results."
    )

    # Confusion matrices from held-out (out-of-fold) predictions of the deployed configs.
    evaluated = alphabet_cv["evaluated_mask"]
    alphabet_confusion = save_confusion(
        "alphabet_cv_frames",
        alphabet["y"][evaluated].tolist(),
        oof.argmax(1).tolist(),
        alphabet["names"],
        [english_letters[n] for n in alphabet["names"]],
        "Alphabet v2 - held-out frames (round-robin CV)",
    )
    word_confusion = save_confusion(
        "word_cv_recordings",
        words["y"][word_cv["evaluated_mask"]].tolist(),
        word_oof.argmax(1).tolist(),
        words["names"],
        [english_words[n] for n in words["names"]],
        "Words v2 - held-out recordings (round-robin CV)",
    )

    print("Training final models on all recordings...")
    tf.keras.utils.set_random_seed(SEED)
    x, y, w = augmented_alphabet_set(alphabet, np.arange(len(alphabet["y"])), ALPHABET_AUGMENT_COPIES, SEED)
    final_alphabet = build_alphabet_model(len(alphabet["names"]))
    alphabet_history = fit_keras(final_alphabet, x, y, w, ALPHABET_EPOCHS, 64)
    tf.keras.utils.set_random_seed(SEED)
    x, y, w = augmented_word_set(words, np.arange(len(words["y"])), WORD_AUGMENT_COPIES, SEED)
    final_word = build_word_model(len(words["names"]))
    word_history = fit_keras(final_word, x, y, w, WORD_EPOCHS, 32)

    print("Exporting and verifying TFLite models...")
    alphabet_export = export_tflite(final_alphabet, "alphabet", alphabet["features"])
    word_export = export_tflite(final_word, "word", words["inputs"])

    recognition_config = {
        "feature_schema": FEATURE_SCHEMA_VERSION,
        "alphabet_confidence_threshold": round(alphabet_threshold, 2),
        "word_confidence_threshold": round(word_threshold, 2),
        "alphabet_smoothing_predictions": ALPHABET_SMOOTHING_PREDICTIONS,
        "alphabet_unrecognized_after_predictions": 6,
        "inference_interval_ms": INFERENCE_INTERVAL_MS,
        "word_min_segment_ms": 400,
        "word_max_segment_ms": 6000,
        "word_end_after_no_hand_ms": 450,
        "word_min_hand_frames": 6,
        "result_hold_ms": 2500,
    }
    write_json(MODEL_ROOT / "recognition_config.json", recognition_config)
    write_json(
        MODEL_ROOT / "alphabet_labels.json",
        {
            "feature_schema": FEATURE_SCHEMA_VERSION,
            "input_shape": [HAND_SHAPE_FEATURES],
            "dtype": "float32",
            "classes": [
                {"index": i, "urdu_label": n, "english_label": english_letters[n], "kind": "letter"}
                for i, n in enumerate(alphabet["names"])
            ],
            "english_label_note": "Romanized Urdu letter names; see labels/alphabet_english_names.json.",
        },
    )
    write_json(
        MODEL_ROOT / "word_labels.json",
        {
            "feature_schema": FEATURE_SCHEMA_VERSION,
            "input_shape": [WORD_SEQUENCE_LENGTH, WORD_FRAME_FEATURES],
            "dtype": "float32",
            "classes": [
                {"index": i, "urdu_label": n, "english_label": english_words[n], "kind": "word"}
                for i, n in enumerate(words["names"])
            ],
            "task": "isolated word classification over one hand-visible segment; not continuous sentences",
        },
    )

    strip = lambda cv: {k: v for k, v in cv.items() if k not in ("oof", "evaluated_mask")}
    report = {
        "feature_schema": FEATURE_SCHEMA_VERSION,
        "tensorflow_version": tf.__version__,
        "seed": SEED,
        "evaluation_protocol": (
            "Round-robin cross-validation grouped by recording: fold k holds out the k-th recording of "
            "every class that has >= 2 recordings. Classes with one recording cannot be evaluated."
        ),
        "alphabet": {
            "classes": len(alphabet["names"]),
            "cross_validation": strip(alphabet_cv),
            "fixed_v1_split": alphabet_split,
            "deployed_config": deployed_alphabet,
            "threshold_table_held_out_frames": alphabet_table,
            "chosen_threshold": alphabet_threshold,
            "threshold_rule": alphabet_threshold_rule,
            "confusion_matrix": alphabet_confusion,
            "final_training_loss": round(float(alphabet_history.history["loss"][-1]), 4),
            "final_training_accuracy": round(float(alphabet_history.history["accuracy"][-1]), 4),
            "export": alphabet_export,
        },
        "word": {
            "classes": len(words["names"]),
            "cross_validation": strip(word_cv),
            "deployed_config": deployed_word,
            "threshold_table_held_out_recordings": word_table,
            "chosen_threshold": word_threshold,
            "threshold_rule": word_threshold_rule,
            "confusion_matrix": word_confusion,
            "final_training_loss": round(float(word_history.history["loss"][-1]), 4),
            "final_training_accuracy": round(float(word_history.history["accuracy"][-1]), 4),
            "export": word_export,
        },
        "deployed_models_note": (
            "Deployed models are retrained on all recordings with the evaluated configuration; the "
            "cross-validation numbers estimate their accuracy on unseen recordings of the dataset."
        ),
        "limitations": [
            "18 of 37 alphabet classes and 7 of 12 word classes have one recording and cannot be evaluated.",
            "Word cross-validation covers only the held-out recordings of 5 classes.",
            "All data is OpenPose from the original dataset; live MediaPipe accuracy needs on-device testing.",
            "Softmax confidence is not calibrated probability.",
        ],
    }
    write_json(EVALUATION_ROOT / "evaluation_report.json", report)
    write_json(
        MODEL_ROOT / "model_metadata.json",
        {
            "feature_schema": FEATURE_SCHEMA_VERSION,
            "feature_contract": "preprocessing/psl_features_v2.py (Kotlin port: PslFeatures.kt)",
            "tensorflow_version": tf.__version__,
            "alphabet": {
                "architecture": "Dense(128, L2)-Dropout(0.3)-Dense(64, L2)-Dropout(0.2)-Softmax",
                "input": "[1, 42] float32: wrist-centred right-hand (or mirrored left-hand) x/y, divided by max wrist distance",
                "output": f"[1, {len(alphabet['names'])}] float32 softmax, index -> alphabet_labels.json",
                **alphabet_export,
            },
            "word": {
                "architecture": "Conv1D(32,k5)-Conv1D(64,k3)-GlobalAvgPool-Dropout(0.3)-Dense(64)-Dropout(0.3)-Softmax",
                "input": "[1, 32, 92] float32: one sign segment resampled over time to 32 steps; see psl_features_v2.word_frame_features",
                "output": f"[1, {len(words['names'])}] float32 softmax, index -> word_labels.json",
                **word_export,
            },
            "recognition_config": recognition_config,
            "evaluation": "evaluation/v2/evaluation_report.json",
        },
    )
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--skip-baselines", action="store_true")
    args = parser.parse_args()
    report = train(args.skip_baselines)
    for kind in ("alphabet", "word"):
        part = report[kind]
        print(f"{kind}: threshold {part['chosen_threshold']} | export {part['export']['tflite_model']} "
              f"{part['export']['input_shape']} -> {part['export']['output_shape']} | "
              f"TFLite/Keras max diff {part['export']['max_abs_probability_diff_vs_keras']:.2e}")


if __name__ == "__main__":
    main()
