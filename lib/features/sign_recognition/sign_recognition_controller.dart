import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/hand_landmark_frame.dart';

enum RecognitionMode { alphabet, word }

class SignRecognitionController extends ChangeNotifier {
  SignRecognitionController();

  static const MethodChannel _methodChannel = MethodChannel(
    'com.comsats.signverse/sign_recognition',
  );
  static const EventChannel _eventChannel = EventChannel(
    'com.comsats.signverse/hand_landmarks',
  );

  StreamSubscription<dynamic>? _landmarkSubscription;
  HandLandmarkFrame? _latestFrame;
  RecognitionPrediction? recognition;
  RecognitionMode recognitionMode = RecognitionMode.alphabet;
  String? errorMessage;
  bool isPermissionGranted = false;
  bool isRunning = false;
  bool _startPending = false;
  int _operationGeneration = 0;

  HandLandmarkFrame? get latestFrame => _latestFrame;
  int get handCount => _latestFrame?.hands.length ?? 0;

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

  Future<void> start() async {
    if (isRunning || _startPending) return;
    _startPending = true;
    await _landmarkSubscription?.cancel();
    _landmarkSubscription = _eventChannel.receiveBroadcastStream().listen(
      (event) {
        if (event is Map) {
          _latestFrame = HandLandmarkFrame.fromJson(event);
          final prediction = _latestFrame!.recognition;
          if (prediction != null && prediction.mode == recognitionMode.name) {
            recognition = prediction;
          }
          errorMessage = null;
          notifyListeners();
        }
      },
      onError: (Object error) {
        errorMessage = error.toString();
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
      await _methodChannel.invokeMethod<void>('start');
      if (generation == _operationGeneration) {
        isRunning = true;
        errorMessage = null;
      }
    } on PlatformException catch (error) {
      if (generation == _operationGeneration) {
        errorMessage = error.message ?? error.code;
      }
    } finally {
      _startPending = false;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    if (!isRunning && _landmarkSubscription == null && !_startPending) return;
    ++_operationGeneration;
    await _landmarkSubscription?.cancel();
    _landmarkSubscription = null;
    try {
      await _methodChannel.invokeMethod<void>('stop');
      isRunning = false;
      _latestFrame = null;
      recognition = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? error.code;
    } finally {
      notifyListeners();
    }
  }

  Future<void> switchCamera() async {
    try {
      await _methodChannel.invokeMethod<void>('switchCamera');
      errorMessage = null;
    } on PlatformException catch (error) {
      errorMessage = error.message ?? error.code;
    }
    notifyListeners();
  }

  Future<void> setRecognitionMode(RecognitionMode mode) async {
    if (mode == recognitionMode) return;
    final previousMode = recognitionMode;
    recognitionMode = mode;
    recognition = null;
    errorMessage = null;
    notifyListeners();
    try {
      await _methodChannel.invokeMethod<void>('setRecognitionMode', {
        'mode': mode.name,
      });
    } on PlatformException catch (error) {
      recognitionMode = previousMode;
      errorMessage = error.message ?? error.code;
      notifyListeners();
    }
  }

  Future<void> clearRecognition() async {
    recognition = null;
    errorMessage = null;
    notifyListeners();
    try {
      await _methodChannel.invokeMethod<void>('clearRecognition');
    } on PlatformException catch (error) {
      errorMessage = error.message ?? error.code;
      notifyListeners();
    }
  }

  Future<void> openSettings() => openAppSettings();

  @override
  void dispose() {
    unawaited(_landmarkSubscription?.cancel());
    unawaited(_methodChannel.invokeMethod<void>('stop'));
    super.dispose();
  }
}
