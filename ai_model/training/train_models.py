import json
import os
from pathlib import Path
from typing import Any

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import tensorflow as tf
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix


AI_ROOT = Path(__file__).resolve().parents[1]
DATA_PATH = AI_ROOT / "processed" / "psl_landmarks_v1.npz"
PREPARATION_REPORT = AI_ROOT / "processed" / "preparation_report.json"
OUTPUT_ROOT = AI_ROOT / "models"
EVALUATION_ROOT = AI_ROOT / "evaluation"
SEED = 42
RECOGNITION_CONFIG = {
    "confidence_threshold": 0.65,
    "alphabet_smoothing_predictions": 3,
    "inference_interval_ms": 200,
    "word_minimum_frames": 32,
    "word_inference_stride": 8,
}


def _json_write(path: Path, value: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(value, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )


def _build_alphabet_model(class_count: int) -> tf.keras.Model:
    inputs = tf.keras.Input(shape=(42,), name="normalized_hand_xy")
    hidden = tf.keras.layers.Dense(128, activation="relu")(inputs)
    hidden = tf.keras.layers.Dropout(0.25)(hidden)
    hidden = tf.keras.layers.Dense(64, activation="relu")(hidden)
    outputs = tf.keras.layers.Dense(class_count, activation="softmax")(hidden)
    model = tf.keras.Model(inputs, outputs, name="psl_alphabet_mlp")
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=0.001),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    return model


def _build_word_model(class_count: int) -> tf.keras.Model:
    inputs = tf.keras.Input(shape=(32, 92), name="landmark_sequence")
    hidden = tf.keras.layers.Conv1D(32, 3, padding="same", activation="relu")(inputs)
    hidden = tf.keras.layers.Conv1D(48, 3, padding="same", activation="relu")(hidden)
    hidden = tf.keras.layers.GlobalAveragePooling1D()(hidden)
    hidden = tf.keras.layers.Dense(64, activation="relu")(hidden)
    hidden = tf.keras.layers.Dropout(0.3)(hidden)
    outputs = tf.keras.layers.Dense(class_count, activation="softmax")(hidden)
    model = tf.keras.Model(inputs, outputs, name="psl_word_temporal_cnn")
    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=0.001),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )
    return model


def _sample_weights(
    recording_ids: np.ndarray,
    labels: np.ndarray,
    selected_recording_labels: dict[str, int],
) -> np.ndarray:
    frame_counts = {
        recording_id: int(np.count_nonzero(recording_ids == recording_id))
        for recording_id in selected_recording_labels
    }
    class_recording_counts: dict[int, int] = {}
    for label in selected_recording_labels.values():
        class_recording_counts[label] = class_recording_counts.get(label, 0) + 1
    recording_count = len(selected_recording_labels)
    weights = np.asarray(
        [
            recording_count
            / class_recording_counts[selected_recording_labels[recording_id]]
            / frame_counts[recording_id]
            for recording_id in recording_ids
        ],
        dtype=np.float32,
    )
    if len(weights) != len(labels):
        raise AssertionError("Training sample weights do not match samples.")
    return weights


def _alphabet_split(
    features: np.ndarray,
    labels: np.ndarray,
    recording_ids: np.ndarray,
    split_ids: list[str],
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    mask = np.isin(recording_ids, split_ids)
    return features[mask], labels[mask], recording_ids[mask]


def _recording_predictions(
    model: tf.keras.Model,
    features: np.ndarray,
    labels: np.ndarray,
    recording_ids: np.ndarray,
) -> tuple[list[int], list[int], list[dict[str, Any]]]:
    probabilities = model.predict(features, verbose=0)
    expected: list[int] = []
    predicted: list[int] = []
    details: list[dict[str, Any]] = []
    for recording_id in sorted(set(recording_ids.tolist())):
        indices = np.flatnonzero(recording_ids == recording_id)
        mean_probability = probabilities[indices].mean(axis=0)
        expected_label = int(labels[indices[0]])
        predicted_label = int(np.argmax(mean_probability))
        expected.append(expected_label)
        predicted.append(predicted_label)
        details.append(
            {
                "recording_id": recording_id,
                "expected_class_index": expected_label,
                "predicted_class_index": predicted_label,
                "confidence": float(mean_probability[predicted_label]),
                "correct": expected_label == predicted_label,
            }
        )
    return expected, predicted, details


def _word_predictions(
    model: tf.keras.Model,
    features: np.ndarray,
    labels: np.ndarray,
    recording_ids: np.ndarray,
    split_ids: list[str],
) -> tuple[list[int], list[int], list[dict[str, Any]]]:
    mask = np.isin(recording_ids, split_ids)
    probabilities = model.predict(features[mask], verbose=0)
    expected = labels[mask].astype(int).tolist()
    predicted = np.argmax(probabilities, axis=1).astype(int).tolist()
    details = [
        {
            "recording_id": recording_id,
            "expected_class_index": expected_label,
            "predicted_class_index": predicted_label,
            "confidence": float(probabilities[index, predicted_label]),
            "correct": expected_label == predicted_label,
        }
        for index, (recording_id, expected_label, predicted_label) in enumerate(
            zip(recording_ids[mask].tolist(), expected, predicted)
        )
    ]
    return expected, predicted, details


def _evaluate(
    name: str,
    expected: list[int],
    predicted: list[int],
    label_names: list[str],
    details: list[dict[str, Any]],
) -> dict[str, Any]:
    labels = list(range(len(label_names)))
    matrix = confusion_matrix(expected, predicted, labels=labels)
    EVALUATION_ROOT.mkdir(parents=True, exist_ok=True)
    np.savetxt(
        EVALUATION_ROOT / f"{name}_confusion_matrix.csv",
        matrix,
        delimiter=",",
        fmt="%d",
    )

    figure, axis = plt.subplots(figsize=(max(10, len(label_names) * 0.38), 9))
    image = axis.imshow(matrix, interpolation="nearest", cmap="Blues")
    figure.colorbar(image, ax=axis)
    axis.set(
        xticks=np.arange(len(label_names)),
        yticks=np.arange(len(label_names)),
        xticklabels=label_names,
        yticklabels=label_names,
        xlabel="Predicted label",
        ylabel="True label",
        title=f"{name.title()} test confusion matrix (recording-level)",
    )
    plt.setp(axis.get_xticklabels(), rotation=90, ha="right", fontsize=7)
    plt.setp(axis.get_yticklabels(), fontsize=7)
    figure.tight_layout()
    figure.savefig(EVALUATION_ROOT / f"{name}_confusion_matrix.png", dpi=160)
    plt.close(figure)

    report = classification_report(
        expected,
        predicted,
        labels=labels,
        target_names=label_names,
        output_dict=True,
        zero_division=0,
    )
    return {
        "evaluation_unit": "recording",
        "test_recording_count": len(expected),
        "accuracy": float(accuracy_score(expected, predicted)),
        "classification_report": report,
        "confusion_matrix_csv": f"evaluation/{name}_confusion_matrix.csv",
        "confusion_matrix_png": f"evaluation/{name}_confusion_matrix.png",
        "recording_predictions": details,
    }


def _export_tflite(
    model: tf.keras.Model,
    name: str,
    example: np.ndarray,
) -> tuple[Path, dict[str, Any]]:
    model_path = OUTPUT_ROOT / f"psl_{name}_model.keras"
    tflite_path = OUTPUT_ROOT / f"psl_{name}_model.tflite"
    model.save(model_path)
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    model_bytes = converter.convert()
    tflite_path.write_bytes(model_bytes)

    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    input_details = interpreter.get_input_details()
    output_details = interpreter.get_output_details()
    sample = example[:1].astype(np.float32)
    if tuple(input_details[0]["shape"]) != sample.shape:
        raise ValueError(f"TFLite input shape does not match the {name} example.")
    interpreter.set_tensor(input_details[0]["index"], sample)
    interpreter.invoke()
    output = interpreter.get_tensor(output_details[0]["index"])
    keras_output = model.predict(sample, verbose=0)
    if (
        output.shape != keras_output.shape
        or output.ndim != 2
        or not np.isfinite(output).all()
        or not np.allclose(output, keras_output, rtol=1e-4, atol=1e-5)
        or not np.allclose(output.sum(axis=1), 1.0, atol=1e-4)
    ):
        raise ValueError(f"TFLite smoke test returned invalid output for {name}.")
    return tflite_path, {
        "input_shape": input_details[0]["shape"].tolist(),
        "output_shape": output_details[0]["shape"].tolist(),
        "example_prediction": int(np.argmax(output[0])),
        "probabilities_sum_to_one": True,
        "matches_keras": True,
    }


def _load_english_labels() -> dict[str, str]:
    source = AI_ROOT / "labels" / "word_labels.json"
    value = json.loads(source.read_text(encoding="utf-8"))
    return {
        item["urdu_label"]: item["english_label"]
        for item in value["classes"]
    }


def train() -> dict[str, Any]:
    if not DATA_PATH.is_file() or not PREPARATION_REPORT.is_file():
        raise FileNotFoundError(
            "Run `python -m ai_model.preprocessing.prepare_dataset` first."
        )
    tf.keras.utils.set_random_seed(SEED)
    dataset = np.load(DATA_PATH, allow_pickle=False)
    preparation = json.loads(PREPARATION_REPORT.read_text(encoding="utf-8"))
    OUTPUT_ROOT.mkdir(parents=True, exist_ok=True)

    alphabet_names = dataset["alphabet_label_names"].tolist()
    alphabet_x = dataset["alphabet_x"].astype(np.float32)
    alphabet_y = dataset["alphabet_y"].astype(np.int64)
    alphabet_ids = dataset["alphabet_recording_ids"].astype(str)
    alphabet_split = preparation["alphabet"]["split_recordings"]
    alphabet_recording_to_label = {
        recording_id: int(label)
        for recording_id, label in zip(alphabet_ids.tolist(), alphabet_y.tolist())
    }
    alphabet_train_x, alphabet_train_y, alphabet_train_ids = _alphabet_split(
        alphabet_x,
        alphabet_y,
        alphabet_ids,
        alphabet_split["train"],
    )
    alphabet_validation = _alphabet_split(
        alphabet_x,
        alphabet_y,
        alphabet_ids,
        alphabet_split["validation"],
    )
    alphabet_test = _alphabet_split(
        alphabet_x,
        alphabet_y,
        alphabet_ids,
        alphabet_split["test"],
    )
    train_recording_labels = {
        recording_id: alphabet_recording_to_label[recording_id]
        for recording_id in alphabet_split["train"]
    }
    validation_recording_labels = {
        recording_id: alphabet_recording_to_label[recording_id]
        for recording_id in alphabet_split["validation"]
    }
    alphabet_model = _build_alphabet_model(len(alphabet_names))
    alphabet_history = alphabet_model.fit(
        alphabet_train_x,
        alphabet_train_y,
        sample_weight=_sample_weights(
            alphabet_train_ids,
            alphabet_train_y,
            train_recording_labels,
        ),
        validation_data=(
            alphabet_validation[0],
            alphabet_validation[1],
            _sample_weights(
                alphabet_validation[2],
                alphabet_validation[1],
                validation_recording_labels,
            ),
        ),
        epochs=100,
        batch_size=32,
        verbose=0,
    )
    alphabet_expected, alphabet_predicted, alphabet_details = _recording_predictions(
        alphabet_model,
        alphabet_test[0],
        alphabet_test[1],
        alphabet_test[2],
    )
    alphabet_metrics = _evaluate(
        "alphabet",
        alphabet_expected,
        alphabet_predicted,
        alphabet_names,
        alphabet_details,
    )
    alphabet_tflite, alphabet_tflite_check = _export_tflite(
        alphabet_model,
        "alphabet",
        alphabet_x,
    )
    _json_write(
        OUTPUT_ROOT / "alphabet_labels.json",
        {
            "class_names": alphabet_names,
            "input_shape": [42],
            "dtype": "float32",
            "feature_schema": "preprocessing/feature_schema.json",
            "test_evaluation_unit": "recording; frame probabilities averaged within recording",
        },
    )

    word_names = dataset["word_label_names"].tolist()
    word_x = dataset["word_x"].astype(np.float32)
    word_y = dataset["word_y"].astype(np.int64)
    word_ids = dataset["word_recording_ids"].astype(str)
    word_split = preparation["word"]["split_recordings"]
    train_mask = np.isin(word_ids, word_split["train"])
    validation_mask = np.isin(word_ids, word_split["validation"])
    word_model = _build_word_model(len(word_names))
    word_history = word_model.fit(
        word_x[train_mask],
        word_y[train_mask],
        validation_data=(word_x[validation_mask], word_y[validation_mask]),
        epochs=100,
        batch_size=4,
        verbose=0,
    )
    word_expected, word_predicted, word_details = _word_predictions(
        word_model,
        word_x,
        word_y,
        word_ids,
        word_split["test"],
    )
    word_metrics = _evaluate(
        "word",
        word_expected,
        word_predicted,
        word_names,
        word_details,
    )
    word_tflite, word_tflite_check = _export_tflite(
        word_model,
        "word",
        word_x,
    )
    english_labels = _load_english_labels()
    _json_write(
        OUTPUT_ROOT / "word_labels.json",
        {
            "classes": [
                {"urdu_label": label, "english_label": english_labels[label]}
                for label in word_names
            ],
            "input_shape": [32, 92],
            "dtype": "float32",
            "feature_schema": "preprocessing/feature_schema.json",
            "task": "isolated word classification; not continuous sentence recognition",
        },
    )
    _json_write(OUTPUT_ROOT / "recognition_config.json", RECOGNITION_CONFIG)
    _json_write(
        OUTPUT_ROOT / "model_metadata.json",
        {
            "tensorflow_version": tf.__version__,
            "feature_schema": "preprocessing/feature_schema.json",
            "random_seed": SEED,
            "normalization": "wrist-relative x/y; independently scaled by maximum absolute x/y hand extent",
            "alphabet": {
                "architecture": "Dense(128)-Dropout(0.25)-Dense(64)-Softmax",
                "input_shape": [42],
                "classes": len(alphabet_names),
                "tflite_model": "models/psl_alphabet_model.tflite",
                "tflite_validation": alphabet_tflite_check,
                "evaluation": "evaluation/training_history.json",
            },
            "word": {
                "architecture": "Conv1D(32)-Conv1D(48)-GlobalAveragePooling-Dense(64)-Softmax",
                "input_shape": [32, 92],
                "classes": len(word_names),
                "task": "isolated word classification only",
                "tflite_model": "models/psl_word_model.tflite",
                "tflite_validation": word_tflite_check,
                "evaluation": "evaluation/training_history.json",
            },
            "recognition_config": RECOGNITION_CONFIG,
            "confidence_note": "Softmax output is a model score and is not calibrated confidence.",
        },
    )

    _json_write(
        EVALUATION_ROOT / "training_history.json",
        {
            "seed": SEED,
            "alphabet": {
                "epochs": len(alphabet_history.history["loss"]),
                "history": alphabet_history.history,
                "test": alphabet_metrics,
            },
            "word": {
                "epochs": len(word_history.history["loss"]),
                "history": word_history.history,
                "test": word_metrics,
            },
            "limitations": [
                "Classes with one recording are train-only and have no independent evaluation support.",
                "The word validation set contains only one recording; its validation metrics are not a reliable generalization estimate.",
                "The word test set contains only five recordings across the 12 classes.",
                "Recorded dataset evaluation does not establish real-world mobile-camera accuracy.",
            ],
        },
    )
    return {
        "alphabet_model": str(alphabet_tflite.relative_to(AI_ROOT)),
        "word_model": str(word_tflite.relative_to(AI_ROOT)),
        "alphabet_test_accuracy": alphabet_metrics["accuracy"],
        "word_test_accuracy": word_metrics["accuracy"],
        "word_english_mapping_classes": len(english_labels),
    }


if __name__ == "__main__":
    print(json.dumps(train(), ensure_ascii=True, indent=2))
