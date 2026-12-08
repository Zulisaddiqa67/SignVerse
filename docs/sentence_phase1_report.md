# SignVerse — Sentence Builder (Phase 1) Report

Date: 2026-12-03 · Scope: Phase 1 (manual ABC/Word switch). Phase 2 (automatic sign-type detection) was not started.

## 1. What was built

| Feature | Where | Notes |
|---|---|---|
| Sentence builder (ordering, fingerspelled words, de-duplication, Undo, End Word, Clear) | `lib/features/sign_recognition/sentence/sentence_builder.dart` | Consecutive letters form one spelled word; a word sign or **End Word** closes it. Duplicate native events are dropped by `sessionId:eventId`. |
| Editable Urdu/English templates | `assets/psl/sentence_templates.json` | 10 draft templates, **all** marked `needs_psl_expert_review`. Nothing claims correct PSL grammar. Unmatched signs are shown as a word-by-word gloss. |
| Sentence mode in the camera screen | `sign_screens.dart`, `sentence/sentence_panel.dart` | Third segment **Sentence**, with a manual **ABC / Word** switch. Urdu (RTL) and English shown separately. Chips: "Generated sentence — draft, needs PSL expert review" vs "Word-by-word gloss (not a sentence)". Generated text is highlighted. A note appears when a spelled name is romanized (approximate). |
| Buttons | same | Undo, End Word, Clear Sentence, Speak Urdu, Speak English, Send to Sign to Speech. |
| Text-to-speech | `lib/services/tts_service.dart`, `flutter_tts 4.2.5`, manifest `TTS_SERVICE` query | Urdu tries `ur-PK` then `ur`; English `en-US`, `en-GB`, `en`. If no Urdu voice is installed the app says so; it never reads Urdu text with an English voice. The **Sign to Speech** screen now speaks too (it previously said "TTS engine not connected"). |
| Native sentence timing | `PslLandmarkClassifier.kt`, `SignSegmenter.kt` | `setRecognitionMode(mode, sentence)`. In sentence mode a letter needs 5 stable readings (Alphabet mode keeps 3), and a word ends when the hands are **held still** for 400 ms *or* lowered, so a sentence can continue without dropping the hands. Recognized events carry `sessionId` and `eventId`. |
| Word-mode refactor | `SignSegmenter.kt` | The original Word mode rules were moved into `SignSegmenter` unchanged (`endOnStillness = false`). |
| Data-collection (recording) mode | `LandmarkRecorder.kt`, PlatformView/MainActivity channel methods, `DataCollectionPanel` | "Collect training data" section: choose Letter/Word + label, **Start recording**, **Stop & save** / **Discard**. Saves landmarks only (no images) through the real CameraX → MediaPipe pipeline, max 15 s per take, to `Android/data/com.comsats.signverse/files/psl_recordings/<kind>/<index>_<name>/<time>.json`. |
| Recording importer | `ai_model/preprocessing/import_app_recordings.py` | Converts pulled takes with the same geometry code as the app (`mediapipe_hand_points`, `corrected_side`) into `processed/app_recordings_v2.npz` + a report listing rejected files and reasons. |
| Mode restore fix | controller `start()` | The selected mode is sent to a newly created camera view before it starts (previously a re-opened screen could stay in alphabet mode while the UI showed Word). |

Not changed: the alphabet and word TFLite models (SHA-256 identical to `ai_model/models/v2/`), Firebase, other screens. Alphabet and Word modes behave as before.

Backups of every modified pre-existing file: `backups/2026-12-02_sentence_phase1/` (`*.bak`).

## 2. Test results (run 2026-12-02/03 on the development PC)

| Suite | Command | Result |
|---|---|---|
| Flutter static analysis | `flutter analyze` | No issues |
| Flutter tests | `flutter test` | **59 passed**, 0 failed (20 sentence builder, 14 controller, 10 widget/TTS, plus the 15 earlier tests) |
| Kotlin unit tests | `cd android; .\gradlew.bat :app:testDebugUnitTest` | **21 passed** (PslFeatures 4, SignSegmenter 10, LandmarkRecorder 7) |
| Python tests | `ai_model\.venv\Scripts\python.exe -m unittest <modules>` | **25 passed** (4 new importer tests) |
| Android build | `flutter build apk --debug` | Built `build\app\outputs\flutter-apk\app-debug.apk`; models, labels, config and templates confirmed inside |

What the tests cover: sentence ordering, mixing letters and words across the ABC/Word switch, duplicate and stale-mode events, Undo/End Word/Clear, template matching (longest wins), the gloss fallback, the template file (every template flagged for review, every word slot exists in the deployed labels), TTS voice choice and the missing-voice message, segmenter streams (hands lowered, too short, brief hand loss, max length, still hold, restart after motion or lowering), recorder JSON/files, and importer geometry, handedness and rejection rules.

**Not done:** no test on a real phone (no device was connected). The still-hold thresholds and the 5-reading letter hold are untuned defaults.

## 3. Limitations

1. **No on-device validation.** Sentence-mode timing (still window 400 ms, stillness 0.12 × hand size, restart travel 0.35 × hand size) is chosen by reasoning, not measured. These can be changed without rebuilding the models by adding `android/app/src/main/assets/sentence_config.json` (`alphabet_smoothing_predictions`, `word_still_window_ms`, `word_still_threshold`).
2. **Word accuracy in sentence mode is unknown.** The word model was trained on whole recordings. A segment ended by holding still may be cut differently. The held-out word result (10/11 recordings) does not transfer to sentence use.
3. **Repeated letters** (e.g. ل ل): the same letter is not added twice in a row while the hand stays up. Lower the hand briefly, or let it go unrecognized, between repeats.
4. **Templates are drafts.** Ten patterns only, written without a PSL expert. The copula ہے/is, the question order and the gender forms are assumptions, noted per template. Facial expressions (questions, negation) are not detected.
5. **Romanization of spelled names is approximate** (احمد → "Ahmd"), because Urdu spelling omits short vowels.
6. **Vocabulary** is limited to the deployed models: 37 letters and 12 words. ش and ی are weak (F1 0.00 and 0.08 on held-out recordings).
7. **Urdu speech needs an installed Urdu voice** (Speech Services by Google); some phones' default TTS engines have none.
8. **Recordings are labelled by the person recording.** The app cannot check that the sign matches the label, so review takes before training. They are deleted if the app is uninstalled, so pull them first.
9. **Phase 2 (automatic sign-type detection)** is not implemented. As agreed, it should only be enabled if it reaches 95% on a recording-separated test set.

## 4. Testing on the Vivo V2120

Menu names differ between Funtouch OS / Origin OS versions; the paths below are the usual ones.

### 4.1 One-time phone setup
1. **Developer options:** Settings → About phone → tap **Software version** 7 times (on some versions: Settings → About phone → Version, or System → About phone).
2. **USB debugging:** Settings → System management (or More settings / Additional settings) → Developer options → turn on **USB debugging**. If present, also turn on **Install via USB** (vivo may ask you to sign in to a vivo account for this).
3. **Urdu voice:** Settings → System management → Languages & input → Text-to-speech output (search "Text-to-speech" in Settings if you can't find it). Set **Speech Services by Google** as the preferred engine; install it from the Play Store if it's missing. Open its settings → Install voice data → **Urdu (Pakistan)**. Use **Listen to an example** to confirm.

### 4.2 Install the build
Connect the phone by USB, accept the "Allow USB debugging" prompt, then in PowerShell:

```powershell
cd C:\Users\LENOVO\StudioProjects\signverse
adb devices                      # the phone must show as "device", not "unauthorized"
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```
If the phone shows an install confirmation, tap Install. (Or run `flutter run` to build, install and see logs in one step.)

Optional live log in a second window: `adb logcat -s SignRecognition`

### 4.3 Test script
Use good front lighting, a plain background, and the phone about an arm's length away with your hands and upper body in view. Open **Sign Recognition**, allow the camera.

1. **Regression:** in **Alphabet**, sign ب: the card shows ب / Bay. In **Word**, sign *thanks* and lower your hands: شکریہ / thanks. These modes should work as before.
2. Tap **Sentence**. The ABC/Word switch appears with **Word** selected.
3. Sign **my**, then hold your hands still about half a second (or lower them). میرا / my is added as a gloss.
4. Sign **name**, then hold still. نام is added.
5. Switch to **ABC**. Spell ا ح م د, holding each letter steady until it is added (about 0.75 s). Expected: Urdu **میرا نام احمد ہے۔**, English **My name is Ahmd.**, with the "Generated sentence — draft, needs PSL expert review" chip and the romanization note.
6. Tap **Undo**: the last letter (د) is removed. Sign د again to restore it. Tap **End Word**, then sign another letter: it starts a new spelled word.
7. Tap **Speak Urdu**, then **Speak English**. If the phone says no Urdu voice is installed, repeat step 4.1.3.
8. Tap **Send to Sign to Speech**: both lines appear, and both speak buttons work.
9. Back in Sentence, tap **Clear Sentence**. Then sign *eat*, *little* (Word): shown as a **word-by-word gloss** chip, not a generated sentence.
10. Note for the report: which signs were missed or wrong, whether the still hold ends words too early or late, and whether letters need too long a hold.

### 4.4 Data collection test
1. On the camera screen, open **Collect training data**. Choose **Word** → *name*.
2. Tap **Start recording**, perform the sign once, tap **Stop & save**. The message shows frames saved and the file path.
3. Copy the recordings to the PC and import them:
```powershell
cd C:\Users\LENOVO\StudioProjects\signverse
adb pull /sdcard/Android/data/com.comsats.signverse/files/psl_recordings ai_model\dataset\app_recordings
ai_model\.venv\Scripts\python.exe -m ai_model.preprocessing.import_app_recordings
```
   This writes `ai_model\processed\app_recordings_v2.npz` and `app_recordings_report.json`. Check the report's `rejected` list.

Recommended for training data: one sign per take, several signers, different lighting and distances. Record the weak letters (ش, ی) first.

## 5. Camera controls and accuracy fixes (2026-12-04)

Backups of every file changed: `backups/2026-12-04_camera_controls/`.

| Problem | Cause | Fix |
|---|---|---|
| After leaving and reopening Sign Recognition, the button said "Stop camera" though nothing ran; Stop/Start needed two taps | The screen looked up the controller inside `dispose()`, which Flutter forbids, so `stop()` never ran and the app-wide controller kept `isRunning = true` | Controller cached in `initState`; a newly created camera view resets the running state (`onCameraViewCreated`) |
| Start reported success before the camera was open; a bind failure left native "running" so the next Start did nothing | Native `start` replied immediately and never cleared `running` on failure | Native start replies only after the camera is bound or has failed; failures reset `running`; 15 s timeout on the Flutter side so the button can't stay stuck |
| Switch camera stopped working after one failed attempt, or left a black preview | `cameraSwitchInProgress` was not cleared on every exit path; the old camera was unbound before the new one was known to work | Flag cleared on all paths; if the other camera fails, the previous camera is bound again; Flutter waits for the switch result ("Switching camera...") |
| Start pressed too early showed "native camera view has not been created" | Start was possible before the platform view existed | Button shows "Preparing camera..." until the view is ready |
| Camera restarted when pulling down the notification shade | `inactive` lifecycle state stopped the camera | Camera released only when the app is hidden/paused; a start waits for a stop still in progress |
| Wrong recognition after rotating the phone | Activity handles rotation itself, so CameraX target rotation was never updated and frames reached MediaPipe sideways | Display listener updates preview/analysis target rotation |
| Mirroring wrong for a few frames after switching | Mirroring was read from the current lens, not the lens the frame came from | Each frame carries its own mirroring flag |
| Landmark overlay offset from the hand | Preview and analysis could use different aspect ratios | Both use 4:3 |
| Second hand dropped in two-handed signs | MediaPipe sometimes labels both hands the same side | Same-side pairs are split by position (`PslFeatures.assignSides`) |

Tests: `flutter analyze` clean; `flutter test` 68 passed (9 new camera-control tests); Kotlin 25 passed (4 new hand-side tests); debug APK built and installed on the V2120 (Android 12). Not yet exercised on the phone: the phone was locked during installation, so start/stop/switch still need a hands-on check.
