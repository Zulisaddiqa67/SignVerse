import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/hand_landmark_frame.dart';
import '../../services/tts_service.dart';
import 'sentence/sentence_builder.dart';

enum RecognitionMode { alphabet, word, sentence }

/// Which model the sentence builder is currently listening to (manual switch).
enum SentenceInput { alphabet, word }

/// A model class the user can record training data for.
class SignLabelOption {
  const SignLabelOption({
    required this.kind,
    required this.classIndex,
    required this.urdu,
    required this.english,
  });

  /// 'letter' or 'word', as in the label files.
  final String kind;
  final int classIndex;
  final String urdu;
  final String english;

  static List<SignLabelOption> parseLabelFile(String source, String kind) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final classes = (json['classes'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    return [
      for (final c in classes)
        SignLabelOption(
          kind: kind,
          classIndex: (c['index'] as num).toInt(),
          urdu: c['urdu_label'] as String,
          english: c['english_label'] as String? ?? '',
        ),
    ]..sort((a, b) => a.classIndex.compareTo(b.classIndex));
  }
}

typedef AssetTextLoader = Future<String> Function(String path);

class SignRecognitionController extends ChangeNotifier {
  SignRecognitionController({
    TtsService? tts,
    AssetTextLoader? assetLoader,
    MethodChannel? methodChannel,
    this.cameraOperationTimeout = const Duration(seconds: 15),
  }) : _tts = tts ?? TtsService(),
       _loadAsset = assetLoader ?? rootBundle.loadString,
       _methodChannel = methodChannel ?? defaultMethodChannel;

  static const MethodChannel defaultMethodChannel = MethodChannel(
    'com.comsats.signverse/sign_recognition',
  );
  static const EventChannel _eventChannel = EventChannel(
    'com.comsats.signverse/hand_landmarks',
  );

  static const String templatesAsset = 'assets/psl/sentence_templates.json';
  static const String alphabetLabelsAsset =
      'android/app/src/main/assets/alphabet_labels.json';
  static const String wordLabelsAsset =
      'android/app/src/main/assets/word_labels.json';

  /// How long a recognized sign stays on screen after the hands leave view.
  static const Duration resultHoldDuration = Duration(seconds: 4);
  static const int _maxRecentResults = 12;

  final MethodChannel _methodChannel;
  final TtsService _tts;
  final AssetTextLoader _loadAsset;

  StreamSubscription<dynamic>? _landmarkSubscription;
  HandLandmarkFrame? _latestFrame;

  /// Current native recognition status (no_hand_detected, analyzing, recognized, ...).
  RecognitionPrediction? recognition;

  /// Most recent recognized sign, kept briefly so word results (reported after
  /// the hands drop) stay readable.
  RecognitionPrediction? lastResult;
  DateTime? _lastResultAt;
  final List<RecognitionPrediction> _recentResults = [];
  RecognitionMode recognitionMode = RecognitionMode.alphabet;
  SentenceInput sentenceInput = SentenceInput.word;
  String? errorMessage;
  bool isPermissionGranted = false;
  bool isRunning = false;
  bool isStarting = false;
  bool isStopping = false;
  bool isSwitching = false;
  bool _startPending = false;
  int _operationGeneration = 0;
  bool get isCameraBusy => isStarting || isStopping || isSwitching;

  /// True while a native camera view exists on screen (method calls need it).
  bool isViewReady = false;
  Future<void>? _stopFuture;

  /// Upper bound for native start/switch replies, so a button never stays stuck.
  final Duration cameraOperationTimeout;

  // ---- Sentence builder ---------------------------------------------------
  final SentenceBuilder _sentence = SentenceBuilder();
  SentenceTemplates _templates = SentenceTemplates.empty;
  Future<void>? _templatesLoading;
  String? templatesError;
  bool isSpeaking = false;
  String? speechMessage;

  // ---- Data collection ----------------------------------------------------
  List<SignLabelOption> alphabetLabels = const [];
  List<SignLabelOption> wordLabels = const [];
  Future<void>? _labelsLoading;
  SignLabelOption? recordingLabel;
  bool isRecording = false;
  bool _recordingBusy = false;
  String? recordingMessage;
  String? recordingFolder;

  HandLandmarkFrame? get latestFrame => _latestFrame;
  int get handCount => _latestFrame?.hands.length ?? 0;
  List<RecognitionPrediction> get recentResults =>
      List.unmodifiable(_recentResults);
  bool get isSentenceMode => recognitionMode == RecognitionMode.sentence;
  int? get recordingFrames => _latestFrame?.recordingFrames;

  /// Model mode the native classifier runs ('alphabet' or 'word').
  String get nativeMode =>
      isSentenceMode ? sentenceInput.name : recognitionMode.name;

  SentenceBuilder get sentence => _sentence;
  SentenceTemplates get templates => _templates;
  SentenceOutput get sentenceOutput => _sentence.build(_templates);

  /// The recognized sign to display, or null. Hidden once no hand has been
  /// visible for [resultHoldDuration], so no prediction is shown without a hand.
  RecognitionPrediction? get displayedResult {
    final result = lastResult;
    final shownAt = _lastResultAt;
    if (result == null || shownAt == null) return null;
    final handGone =
        recognition?.status == 'no_hand_detected' || handCount == 0;
    if (handGone && DateTime.now().difference(shownAt) > resultHoldDuration) {
      return null;
    }
    return result;
  }

  /// Handles one EventChannel message from the native camera view.
  @visibleForTesting
  void handleNativeEvent(Map<Object?, Object?> event) {
    _latestFrame = HandLandmarkFrame.fromJson(event);
    final prediction = _latestFrame!.recognition;
    // Ignore results produced under a previous mode (in flight while switching).
    if (prediction != null &&
        prediction.mode == nativeMode &&
        (prediction.status != 'recognized' ||
            prediction.sentence == isSentenceMode)) {
      _onRecognition(prediction);
    }
    errorMessage = null;
    notifyListeners();
  }

  void _onRecognition(RecognitionPrediction prediction) {
    recognition = prediction;
    if (prediction.status != 'recognized') return;
    final now = DateTime.now();
    if (prediction.isNew || lastResult == null) {
      _recentResults.add(prediction);
      if (_recentResults.length > _maxRecentResults) _recentResults.removeAt(0);
    }
    lastResult = prediction;
    _lastResultAt = now;
    if (isSentenceMode && prediction.isNew) _addToSentence(prediction);
  }

  void _addToSentence(RecognitionPrediction prediction) {
    final sessionId = prediction.sessionId;
    final eventId = prediction.eventId;
    final urdu = prediction.urduLabel;
    // Only native events with an identity can be de-duplicated safely.
    if (sessionId == null || eventId == null || urdu == null) return;
    _sentence.add(
      SignToken(
        sessionId: sessionId,
        eventId: eventId,
        type: prediction.mode == 'word'
            ? SignTokenType.word
            : SignTokenType.letter,
        urdu: urdu,
        english: prediction.englishLabel ?? '',
        confidence: prediction.confidence,
      ),
    );
    speechMessage = null;
  }

  void _clearResults() {
    recognition = null;
    lastResult = null;
    _lastResultAt = null;
    _recentResults.clear();
  }

  Future<bool> requestCameraPermission() async {
    final status = await Permission.camera.request();
    isPermissionGranted = status.isGranted;
    if (!status.isGranted) {
      errorMessage = status.isPermanentlyDenied
          ? 'Camera permission is permanently denied. Enable it in app settings.'
          : 'Camera permission is required for hand landmark detection.';
    } else {
      errorMessage = null;
    }
    notifyListeners();
    return isPermissionGranted;
  }

  /// Called when a new native camera view has been created. A new view is
  /// never running, whatever this app-wide controller remembered before.
  void onCameraViewCreated() {
    ++_operationGeneration;
    unawaited(_landmarkSubscription?.cancel());
    _landmarkSubscription = null;
    isViewReady = true;
    isRunning = false;
    isStarting = false;
    isSwitching = false;
    _startPending = false;
    _latestFrame = null;
    _clearResults();
    errorMessage = null;
    notifyListeners();
  }

  /// Called when the camera screen closes; the native view is going away.
  Future<void> onCameraViewDisposed() async {
    await stop();
    isViewReady = false;
  }

  static String _describeError(Object error) {
    if (error is PlatformException) return error.message ?? error.code;
    return error.toString();
  }

  Future<void> start() async {
    // A stop still in progress (e.g. app returning from background) finishes first.
    final pendingStop = _stopFuture;
    if (pendingStop != null) await pendingStop;
    if (isRunning || _startPending || isSwitching || isStopping) return;
    if (!isViewReady) {
      errorMessage =
          'The camera view is still loading. Please try again in a moment.';
      notifyListeners();
      return;
    }
    _startPending = true;
    isStarting = true;
    errorMessage = null;
    notifyListeners();
    await _landmarkSubscription?.cancel();
    _landmarkSubscription = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) handleNativeEvent(event);
      },
      onError: (Object error) {
        if (error is PlatformException &&
            error.code == 'CAMERA_VIEW_DISPOSED') {
          // The native view was destroyed: the camera is off and must be recreated.
          isRunning = false;
          isViewReady = false;
          _latestFrame = null;
          notifyListeners();
          return;
        }
        errorMessage = _describeError(error);
        if (error is PlatformException &&
            const {
              'MEDIAPIPE_INIT_ERROR',
              'CAMERA_BIND_ERROR',
              'CAMERA_UNAVAILABLE',
              'CAMERA_PERMISSION_DENIED',
            }.contains(error.code)) {
          isRunning = false;
        }
        notifyListeners();
      },
    );

    final generation = ++_operationGeneration;
    try {
      // A new native view starts in alphabet mode; send the selected mode first.
      await _sendNativeMode();
      // Native replies only after the camera is bound (or has failed).
      await _methodChannel
          .invokeMethod<void>('start')
          .timeout(cameraOperationTimeout);
      if (generation == _operationGeneration) {
        isRunning = true;
        errorMessage = null;
      }
    } on PlatformException catch (error) {
      if (generation == _operationGeneration &&
          error.code != 'CAMERA_START_CANCELLED') {
        errorMessage = _describeError(error);
      }
    } on TimeoutException {
      if (generation == _operationGeneration) {
        errorMessage = 'The camera did not start. Press Start camera again, or reopen this screen.';
      }
    } finally {
      _startPending = false;
      isStarting = false;
      notifyListeners();
    }
  }

  Future<void> stop() {
    final pending = _stopFuture;
    if (pending != null) return pending;
    if (!isRunning && _landmarkSubscription == null && !_startPending) {
      return Future.value();
    }
    final future = _stop();
    _stopFuture = future;
    return future.whenComplete(() => _stopFuture = null);
  }

  Future<void> _stop() async {
    isStopping = true;
    isStarting = false;
    notifyListeners();
    ++_operationGeneration;
    await _landmarkSubscription?.cancel();
    _landmarkSubscription = null;
    try {
      await _methodChannel.invokeMethod<void>('stop');
    } on PlatformException catch (error) {
      errorMessage = _describeError(error);
    } on MissingPluginException catch (_) {
    } finally {
      // The native view stops even if the call failed (e.g. view already gone).
      isRunning = false;
      _latestFrame = null;
      _clearResults();
      if (isRecording) {
        isRecording = false;
        recordingMessage = 'Recording cancelled because the camera stopped.';
      }
      isStopping = false;
      notifyListeners();
    }
  }

  Future<void> switchCamera() async {
    if (!isRunning || isCameraBusy) return;
    isSwitching = true;
    errorMessage = null;
    notifyListeners();
    try {
      // Native replies after the other camera is bound, or after falling back.
      await _methodChannel
          .invokeMethod<void>('switchCamera')
          .timeout(cameraOperationTimeout);
      _latestFrame = null;
      _clearResults();
    } on PlatformException catch (error) {
      errorMessage = _describeError(error);
      if (error.code == 'CAMERA_NOT_RUNNING') isRunning = false;
    } on TimeoutException {
      errorMessage = 'Switching camera took too long. Please try again.';
    } finally {
      isSwitching = false;
      notifyListeners();
    }
  }

  Future<void> _sendNativeMode() => _methodChannel.invokeMethod<void>(
    'setRecognitionMode',
    {'mode': nativeMode, 'sentence': isSentenceMode},
  );

  Future<void> setRecognitionMode(RecognitionMode mode) async {
    if (mode == recognitionMode) return;
    final previousMode = recognitionMode;
    recognitionMode = mode;
    _clearResults();
    errorMessage = null;
    if (mode == RecognitionMode.sentence) unawaited(loadTemplates());
    notifyListeners();
    try {
      await _sendNativeMode();
    } on PlatformException catch (error) {
      recognitionMode = previousMode;
      errorMessage = error.message ?? error.code;
      notifyListeners();
    }
  }

  /// Manual ABC / Word switch inside sentence mode; the sentence is kept.
  Future<void> setSentenceInput(SentenceInput input) async {
    if (input == sentenceInput) return;
    final previous = sentenceInput;
    sentenceInput = input;
    _clearResults();
    errorMessage = null;
    notifyListeners();
    if (!isSentenceMode) return;
    try {
      await _sendNativeMode();
    } on PlatformException catch (error) {
      sentenceInput = previous;
      errorMessage = error.message ?? error.code;
      notifyListeners();
    }
  }

  Future<void> clearRecognition() async {
    _clearResults();
    errorMessage = null;
    notifyListeners();
    try {
      await _methodChannel.invokeMethod<void>('clearRecognition');
    } on PlatformException catch (error) {
      errorMessage = error.message ?? error.code;
      notifyListeners();
    }
  }

  // ---- Sentence actions ---------------------------------------------------

  Future<void> loadTemplates() => _templatesLoading ??= _loadTemplates();

  Future<void> _loadTemplates() async {
    try {
      _templates = SentenceTemplates.fromJson(await _loadAsset(templatesAsset));
      templatesError = null;
    } catch (error) {
      // Without templates every sentence is shown as a word-by-word gloss.
      _templates = SentenceTemplates.empty;
      templatesError =
          'Sentence templates could not be loaded ($error). Showing word-by-word gloss only.';
      _templatesLoading = null;
    }
    notifyListeners();
  }

  void undoSentence() {
    if (_sentence.undo()) {
      speechMessage = null;
      notifyListeners();
    }
  }

  void clearSentence() {
    _sentence.clear();
    speechMessage = null;
    notifyListeners();
  }

  void endWord() {
    if (_sentence.endWord()) notifyListeners();
  }

  Future<void> speakSentence(SpeechLanguage language) async {
    final output = sentenceOutput;
    await speakText(
      language == SpeechLanguage.urdu ? output.urdu : output.english,
      language,
    );
  }

  Future<void> speakText(String text, SpeechLanguage language) async {
    if (isSpeaking) await _tts.stop();
    isSpeaking = true;
    speechMessage = null;
    notifyListeners();
    final outcome = await _tts.speak(text, language);
    isSpeaking = false;
    speechMessage = TtsService.describe(outcome, language);
    notifyListeners();
  }

  // ---- Data collection ----------------------------------------------------

  Future<void> loadLabels() => _labelsLoading ??= _loadLabels();

  Future<void> _loadLabels() async {
    try {
      alphabetLabels = SignLabelOption.parseLabelFile(
        await _loadAsset(alphabetLabelsAsset),
        'letter',
      );
      wordLabels = SignLabelOption.parseLabelFile(
        await _loadAsset(wordLabelsAsset),
        'word',
      );
    } catch (error) {
      recordingMessage = 'Could not load the model labels: $error';
      _labelsLoading = null;
    }
    notifyListeners();
  }

  void selectRecordingLabel(SignLabelOption? label) {
    recordingLabel = label;
    notifyListeners();
  }

  Future<void> startRecording() async {
    final label = recordingLabel;
    if (label == null || isRecording || _recordingBusy) return;
    if (!isRunning) {
      recordingMessage = 'Start the camera before recording.';
      notifyListeners();
      return;
    }
    _recordingBusy = true;
    try {
      recordingFolder = await _methodChannel.invokeMethod<String>(
        'startRecording',
        {
          'kind': label.kind,
          'classIndex': label.classIndex,
          'urduLabel': label.urdu,
          'englishLabel': label.english,
        },
      );
      isRecording = true;
      recordingMessage =
          'Recording "${label.urdu}" (${label.english}). Perform the sign, then press Stop & save.';
    } on PlatformException catch (error) {
      recordingMessage = error.message ?? error.code;
    } finally {
      _recordingBusy = false;
      notifyListeners();
    }
  }

  Future<void> stopRecording() async {
    if (!isRecording || _recordingBusy) return;
    _recordingBusy = true;
    try {
      final saved = await _methodChannel.invokeMapMethod<String, Object?>(
        'stopRecording',
      );
      if (saved == null) {
        recordingMessage =
            'Nothing saved: no hand was detected during the take.';
      } else {
        final seconds = ((saved['durationMs'] as num?) ?? 0) / 1000;
        recordingMessage =
            'Saved ${saved['handFrames']} hand frames (${seconds.toStringAsFixed(1)} s)'
            '${saved['truncated'] == true ? ', stopped at the 15 s limit' : ''}.\n${saved['path']}';
      }
    } on PlatformException catch (error) {
      recordingMessage = error.message ?? error.code;
    } finally {
      isRecording = false;
      _recordingBusy = false;
      notifyListeners();
    }
  }

  Future<void> cancelRecording() async {
    if (!isRecording) return;
    try {
      await _methodChannel.invokeMethod<void>('cancelRecording');
    } on PlatformException catch (_) {}
    isRecording = false;
    recordingMessage = 'Recording discarded.';
    notifyListeners();
  }

  Future<void> openSettings() => openAppSettings();

  @override
  void dispose() {
    unawaited(_landmarkSubscription?.cancel());
    unawaited(_tts.stop());
    unawaited(
      _methodChannel.invokeMethod<void>('stop').catchError((Object _) {}),
    );
    super.dispose();
  }
}
