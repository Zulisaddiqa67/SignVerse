# SignVerse PSL recognition

## Version 2 (current Android models)

The app ships the v2 models from `models/v2/`. The v1 pipeline below is kept unchanged for reference; the previous Android assets are backed up in `models/backup_android_assets_v1/`.

### Reproduce (PowerShell, repository root, `ai_model\.venv`)

```powershell
$py = "ai_model\.venv\Scripts\python.exe"
& $py -m ai_model.preprocessing.prepare_dataset_v2        # processed\psl_landmarks_v2.npz
& $py -m ai_model.training.train_models_v2                # models\v2, evaluation\v2 (~30 min)
& $py -m ai_model.preprocessing.export_feature_fixtures   # Kotlin test fixtures
$tests = Get-ChildItem ai_model\tests\test_*.py | ForEach-Object { "ai_model.tests." + $_.BaseName }
& $py -m unittest @tests
```

Copy `psl_alphabet_model.tflite`, `psl_word_model.tflite`, `alphabet_labels.json`, `word_labels.json` and `recognition_config.json` from `models\v2` to `android\app\src\main\assets` after retraining. The app refuses assets whose `feature_schema` does not match `PslFeatures.SCHEMA`.

### Feature contract (`preprocessing/psl_features_v2.py`, Kotlin port `PslFeatures.kt`)

- MediaPipe normalized x/y are multiplied by the image width/height (front-camera mirroring undone), giving the same pixel geometry as the OpenPose data.
- Hand shape: wrist-centred, divided by the largest wrist-to-landmark distance (one scale for both axes); 21 x/y pairs in MediaPipe/OpenPose point order.
- Alphabet input `[1, 42]`: the right hand, or the mirrored left hand when no right hand is visible.
- Word input `[1, 32, 92]`: one sign segment (hands up → hands down), resampled over real time (frame index / timestamp) to 32 steps; per step right and left presence + shape + wrist displacement, and the right-minus-left wrist offset. A sign made only with the left hand is mirrored.
- `PslFeaturesTest.kt` checks the Kotlin code against Python output on real dataset hands.

### Results (held-out recordings only; `evaluation/v2/evaluation_report.json`)

Round-robin cross-validation grouped by recording (no recording is ever in both training and evaluation data).

| Alphabet (19 classes with ≥2 recordings; 49 recordings, 1,123 frames) | Frame acc. | Macro P / R / F1 | Recording acc. |
|---|---|---|---|
| v1 features, MLP | 0.845 | 0.799 / 0.835 / 0.810 | 0.898 |
| **v2 features + augmentation, MLP (deployed)** | **0.866** | **0.864 / 0.865 / 0.831** | **0.898** |
| v2 + augmentation, SVM (RBF) | 0.865 | 0.821 / 0.870 / 0.837 | 0.918 |
| v2 + augmentation, random forest | 0.745 | 0.758 / 0.718 / 0.720 | 0.816 |

On the v1 fixed split (same 19 test recordings) the deployed configuration scores 0.930 frame / 0.895 recording accuracy, versus 0.632 recording accuracy for v1. v2 trained on the v1 train + validation recordings (v1 used validation only for monitoring), so part of the gain comes from 8 more training recordings. ش and ی are not recognized on held-out data (F1 0.00 and 0.08).

| Words (5 classes with ≥2 recordings; 11 recordings) | Recording acc. |
|---|---|
| v1 model and features | 0.727 (8/11) |
| **v2 temporal CNN + augmentation (deployed)** | **0.909 (10/11)** |
| v2 static mean hand shape, logistic regression | 1.000 (11/11) |

The static baseline matching the temporal model means the dataset does not show that motion improves accuracy for these 5 words. Confusion matrices: `evaluation/v2/*_confusion_matrix.{csv,png}`.

Thresholds (`recognition_config.json`): alphabet 0.70 (held-out frames: 92.7% accuracy on accepted predictions, 91.6% coverage); word 0.90, fixed and uncalibrated, because the word model gave its one held-out error with 0.99 confidence.

### v2 limitations

- 18 of 37 letters and 7 of 12 words have a single recording and cannot be evaluated at all.
- All training data is OpenPose from one dataset; accuracy with live MediaPipe on a phone has not been measured.
- The word model is overconfident; a gesture outside the 12 words can still produce a confident wrong word.
- Word mode recognizes one isolated sign per segment, not continuous signing.

This pipeline trains separate PSL alphabet and isolated-word classifiers from the verified OpenPose landmark recordings. It does not recognize continuous sentences.

## Dataset and label verification

Original dataset files remain unchanged under `dataset/PSL_dataset/datasets/`. The recording-level manifests in `labels/` were matched against Kaggle dataset version 2 by recording timestamp and exact frame filename:

- Alphabet: 67 recordings, 1,720 frames, 37 Urdu labels.
- Words: 18 recordings, 706 frames, 12 Urdu/English labels.
- The verifier found no unmatched or ambiguous recordings. See `labels/verification_report.json`.

The alphabet must use recording-level labels because multiple alphabet letters share raw folder names. See `labels/alphabet_recordings.csv`. Word meanings are sourced from the original dataset database; see `labels/word_recordings.csv` and `labels/word_labels.json`.

## Landmark features

OpenPose and MediaPipe share the 21-point hand topology, but the coordinates differ. The shared feature contract is documented in `preprocessing/feature_schema.json` and implemented by `preprocessing/psl_features.py`:

- Use x/y only; OpenPose z is not present in the dataset.
- For OpenPose, discard points below confidence 0.05; require a valid wrist and at least 15 valid points, then interpolate missing points within finger chains.
- Unmirror front-camera x coordinates. Correct MediaPipe handedness for the camera mirror convention.
- Center each hand at its wrist and divide x and y independently by their maximum absolute wrist-relative extent.
- Alphabet input uses the canonical right hand and has shape `[42]`.
- Word input orders right then left hand and has shape `[32, 92]`, including presence flags, normalized hand shapes, wrist movement, and the two-hand wrist offset.
- Word recordings are linearly resampled to 32 temporal frames. Runtime inference uses a rolling 32-frame window.

## Prepare, train, and export

From the repository root in PowerShell:

```powershell
py -3.11 -m venv ai_model\.venv
.\ai_model\.venv\Scripts\Activate.ps1
python -m pip install -r ai_model\requirements.txt
python -m ai_model.preprocessing.prepare_dataset
python -m ai_model.training.train_models
```

Pinned training dependencies are TensorFlow 2.15.1, NumPy 1.26.4, scikit-learn 1.5.2, and matplotlib 3.9.2. The preparation step writes `processed\psl_landmarks_v1.npz` and a recording-grouped split report. No frames from one recording cross train, validation, and test splits.

Outputs:

- `models\psl_alphabet_model.tflite` — 37-class MLP, input `[1, 42]`.
- `models\psl_word_model.tflite` — 12-class temporal CNN, input `[1, 32, 92]`.
- `models\alphabet_labels.json`, `models\word_labels.json`, `models\recognition_config.json`.
- `models\*.keras` — TensorFlow training models.
- `models\model_metadata.json` — input, architecture, preprocessing, and TFLite verification details.
- `evaluation\training_history.json` — per-epoch training/validation loss and accuracy, recording-level test metrics, class reports, and per-recording predictions.
- `evaluation\*_confusion_matrix.csv` and `.png`.

The trainer checks that TensorFlow Lite and Keras produce matching predictions on a real prepared dataset sample for each model.

## Current evaluation and limitations

The split is intentionally recording-based. Many alphabet and word classes have only one recording, so those classes remain train-only:

- Alphabet: 40 train, 8 validation, 19 test recordings. Final train accuracy/loss: 99.7% / 0.0163; validation: 68.0% / 0.4257; recording-level test accuracy: 63.2% (12 of 19). The test set covers 19 of 37 classes.
- Words: 12 train, 1 validation, 5 test recordings. Final train accuracy/loss: 100% / 0.0484; validation: 0% / 0.7732 on one recording; recording-level test accuracy: 60% (3 of 5). The test set covers 5 of 12 classes.

These are small, sparse offline results, not reliable estimates of real-world PSL accuracy. The visible confidence is the model's softmax score, not calibrated confidence. The default 0.65 threshold is configurable in `models\recognition_config.json`; it is not calibrated from enough validation data. More independent recordings per signer and class are needed before relying on these models.

## Android integration

The Flutter recognition screen keeps the existing CameraX/MediaPipe flow and offers Alphabet and Word modes. Native Android LiteRT 1.0.1 runs inference on the MediaPipe landmarks. Recognition results and scores are sent through the existing EventChannel.

After retraining, copy the five runtime files into Android assets:

```powershell
$source = 'ai_model\models'
$target = 'android\app\src\main\assets'
Copy-Item "$source\psl_alphabet_model.tflite" $target -Force
Copy-Item "$source\psl_word_model.tflite" $target -Force
Copy-Item "$source\alphabet_labels.json" $target -Force
Copy-Item "$source\word_labels.json" $target -Force
Copy-Item "$source\recognition_config.json" $target -Force
```

The word mode is isolated-word classification over a rolling sequence, not continuous sentence recognition. Android physical-device inference still needs device testing; a successful APK build is not evidence of live camera accuracy.
