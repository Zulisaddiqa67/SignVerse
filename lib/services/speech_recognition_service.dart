import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

enum SpeechInputState { idle, starting, listening, processing, success, error }

/// Speech-to-text for one screen. Listen to it for state and transcript changes.
///
/// The speech_to_text engine is a process-wide singleton that keeps the
/// callbacks of whoever initialized it first, so the instance that starts
/// listening takes over those callbacks and ends any other screen's session.
class SpeechRecognitionService extends ChangeNotifier {
  SpeechRecognitionService({stt.SpeechToText? engine})
    : _engine = engine ?? stt.SpeechToText();

  static SpeechRecognitionService? _owner;

  /// Longest wait for the microphone to open (includes the browser prompt).
  static const startTimeout = Duration(seconds: 20);

  /// Longest wait for final words once the microphone has closed.
  static const settleTimeout = Duration(milliseconds: 2500);

  final stt.SpeechToText _engine;
  SpeechInputState _state = SpeechInputState.idle;
  String _transcript = '';
  String? _errorMessage;
  String? _language;
  double _soundLevel = 0;
  int _session = 0;
  bool _disposed = false;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  SpeechInputState get state => _state;
  String get transcript => _transcript;
  String? get errorMessage => _errorMessage;
  double get soundLevel => _soundLevel;
  bool get isListening => _state == SpeechInputState.listening;

  /// The microphone is opening, or final words are still being processed.
  bool get isBusy =>
      _state == SpeechInputState.starting ||
      _state == SpeechInputState.processing;

  /// Starts listening, or stops if already listening.
  Future<void> toggle({String? language}) =>
      isListening ? stop() : start(language: language);

  /// Starts listening. [language] is `English` or `Urdu`; when omitted the
  /// device's own speech language is used.
  Future<void> start({String? language}) async {
    if (_disposed || isListening || isBusy) return;
    final session = ++_session;
    final previous = _owner;
    _owner = this;
    _transcript = '';
    _errorMessage = null;
    _language = language;
    _soundLevel = 0;
    // Never keep the microphone open while the app is in the background.
    _lifecycle ??= AppLifecycleListener(
      onHide: () {
        if (isListening || _state == SpeechInputState.starting) {
          unawaited(stop());
        }
      },
    );
    _setState(SpeechInputState.starting);

    try {
      if (previous != null && previous != this) await previous.cancel();
      final available = await _engine.initialize(
        onStatus: _onStatus,
        onError: _onError,
      );
      if (session != _session) return;
      if (!available) {
        final message = await _unavailableMessage();
        if (session == _session) _fail(message);
        return;
      }
      _engine.statusListener = _onStatus;
      _engine.errorListener = _onError;

      final localeId = await _localeIdFor(language);
      if (session != _session) return;
      if (language != null && localeId == null) {
        _fail(_unsupportedLanguageMessage);
        return;
      }

      await _engine.listen(
        onResult: (result) {
          if (session == _session) _onResult(result);
        },
        onSoundLevelChange: (level) {
          if (session != _session || _disposed) return;
          _soundLevel = level;
          notifyListeners();
        },
        listenOptions: stt.SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: stt.ListenMode.dictation,
          localeId: localeId,
        ),
      );
      if (session != _session) {
        // Cancelled while the microphone was opening.
        if (_owner == this || _owner == null) await _engine.cancel();
        return;
      }
      if (_state == SpeechInputState.starting) {
        if (_engine.isListening) {
          _setState(SpeechInputState.listening);
        } else {
          _timer = Timer(startTimeout, () {
            unawaited(_engine.cancel());
            _fail('The microphone did not start. Please try again.');
          });
        }
      }
    } catch (error) {
      if (session == _session) _fail(_messageForException(error));
    }
  }

  /// Stops listening and keeps the words heard so far.
  Future<void> stop() async {
    if (_state == SpeechInputState.starting) return cancel();
    if (!isListening) return;
    _awaitFinalWords();
    try {
      await _engine.stop();
    } catch (error) {
      _fail(_messageForException(error));
    }
  }

  /// Ends the session immediately and ignores any further results.
  Future<void> cancel() async {
    _session++;
    final wasActive = isListening || isBusy;
    if (_owner == this) _owner = null;
    _setState(SpeechInputState.idle);
    if (!wasActive) return;
    try {
      await _engine.cancel();
    } catch (error) {
      debugPrint('Could not cancel speech recognition: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _lifecycle?.dispose();
    unawaited(cancel());
    super.dispose();
  }

  void _onResult(SpeechRecognitionResult result) {
    if (result.recognizedWords.isNotEmpty) {
      _transcript = result.recognizedWords;
    }
    if (result.finalResult && _state == SpeechInputState.processing) {
      _finish();
    } else if (!_disposed) {
      notifyListeners();
    }
  }

  void _onStatus(String status) {
    if (_owner != this) return;
    if (status == stt.SpeechToText.listeningStatus) {
      if (_state == SpeechInputState.starting) {
        _setState(SpeechInputState.listening);
      }
    } else if (status == stt.SpeechToText.notListeningStatus) {
      if (isListening) _awaitFinalWords();
    } else if (status == stt.SpeechToText.doneStatus) {
      if (isListening || _state == SpeechInputState.processing) _finish();
    }
  }

  void _onError(SpeechRecognitionError error) {
    if (_owner != this || !(isListening || isBusy)) return;
    final code = error.errorMsg;
    final nothingHeard = const {
      'error_no_match',
      'error_speech_timeout',
      'no-speech',
    }.contains(code);
    // Keep words already heard when the recognizer only timed out on silence.
    if (code == 'aborted' || (nothingHeard && _transcript.isNotEmpty)) {
      _finish();
      return;
    }
    _fail(_messageForCode(code));
  }

  void _awaitFinalWords() {
    _setState(SpeechInputState.processing);
    _timer = Timer(settleTimeout, _finish);
  }

  void _finish() => _setState(
    _transcript.isEmpty ? SpeechInputState.idle : SpeechInputState.success,
  );

  void _fail(String message) {
    _errorMessage = message;
    _setState(SpeechInputState.error);
  }

  void _setState(SpeechInputState value) {
    _timer?.cancel();
    _timer = null;
    _state = value;
    if (!_disposed) notifyListeners();
  }

  /// Returns null when the platform reports it cannot recognize [language].
  Future<String?> _localeIdFor(String? language) async {
    if (language == null) return null;
    final prefix = language == 'Urdu' ? 'ur' : 'en';
    final fallback = language == 'Urdu' ? 'ur-PK' : 'en-US';
    // Android and browsers do not publish a complete list of languages. They
    // report an error when listening starts if the language is unsupported.
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
      return fallback;
    }
    final ids = (await _engine.locales()).map((l) => l.localeId).toList();
    if (ids.isEmpty) return fallback;
    for (final id in ids) {
      if (id.replaceAll('_', '-') == fallback) return id;
    }
    for (final id in ids) {
      if (id.toLowerCase().split(RegExp('[-_]')).first == prefix) return id;
    }
    return null;
  }

  Future<String> _unavailableMessage() async {
    if (kIsWeb) {
      return 'This browser does not support speech recognition. Try Chrome.';
    }
    var permitted = true;
    try {
      permitted = await _engine.hasPermission;
    } catch (_) {
      // Fall through to the generic message.
    }
    return permitted ? _serviceUnavailableMessage : _permissionMessage;
  }

  static const _permissionMessage = kIsWeb
      ? 'Microphone access is blocked. Allow the microphone for this site in '
            'your browser, then try again.'
      : 'Microphone permission is off. Open Settings > Apps > SignVerse > '
            'Permissions, allow Microphone, then try again.';

  static const _serviceUnavailableMessage =
      'No speech recognition service is available. Install or enable '
      '“Speech Recognition & Synthesis” or the Google app, then try again.';

  String get _unsupportedLanguageMessage =>
      '${_language ?? 'This language'} speech recognition is not available on '
      'this device. Add the language in your device’s voice input settings, '
      'then try again.';

  String _messageForException(Object error) {
    if (error is PlatformException && error.code == 'recognizerNotAvailable') {
      return _serviceUnavailableMessage;
    }
    debugPrint('Speech recognition failed: $error');
    return 'Could not start speech recognition. Please try again.';
  }

  String _messageForCode(String code) => switch (code) {
    'error_permission' ||
    'not-allowed' ||
    'service-not-allowed' => _permissionMessage,
    'error_no_match' ||
    'error_speech_timeout' ||
    'no-speech' => 'No speech was heard. Tap the microphone and try again.',
    'error_network' ||
    'error_network_timeout' ||
    'error_server' ||
    'error_server_disconnected' ||
    'network' => 'Speech recognition needs an internet connection. Check your '
        'connection and try again.',
    'error_language_not_supported' ||
    'error_language_unavailable' ||
    'language-not-supported' => _unsupportedLanguageMessage,
    'error_busy' ||
    'error_too_many_requests' => 'Speech recognition is busy. Wait a moment '
        'and try again.',
    'error_audio_error' ||
    'audio-capture' => 'The microphone could not be used. Close other apps '
        'using it and try again.',
    _ => 'Speech recognition stopped unexpectedly ($code). Please try again.',
  };
}
