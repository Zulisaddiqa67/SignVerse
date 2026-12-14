import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

class TextToSpeechVoiceUnavailableException implements Exception {
  const TextToSpeechVoiceUnavailableException(this.language);

  final String language;

  String get installHint {
    if (kIsWeb) {
      return 'Install the $language voice in your computer’s speech settings, '
          'restart the browser, and try again.';
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'Open Settings, search for “Text-to-speech output”, choose '
          'Speech Services by Google, then Install voice data > $language.';
    }
    return 'Install the $language voice in your device’s speech settings.';
  }

  @override
  String toString() =>
      '$language text-to-speech voice is unavailable. $installHint';
}

class TextToSpeechEngineUnavailableException implements Exception {
  const TextToSpeechEngineUnavailableException();

  @override
  String toString() =>
      'Text-to-speech is unavailable. Install or enable “Speech Services by '
      'Google” on this device, then try again.';
}

/// Text-to-speech for one screen.
///
/// flutter_tts delivers playback events only to its newest instance, so all
/// screens share one engine and the screen that speaks receives its events.
class TextToSpeechService {
  TextToSpeechService({FlutterTts? engine})
    : _engine = engine ?? (_sharedEngine ??= FlutterTts());

  static FlutterTts? _sharedEngine;
  static TextToSpeechService? _owner;

  /// Android rejects utterances longer than 4000 characters.
  static const maxUtteranceLength = 3500;
  static const _timeout = Duration(seconds: 10);

  final FlutterTts _engine;
  Future<void>? _initialization;
  bool _initialized = false;
  bool _speaking = false;
  bool _requestInProgress = false;
  bool _disposed = false;
  int _request = 0;
  String _language = 'English';
  List<String> _remaining = [];

  VoidCallback? _onStart;
  VoidCallback? _onComplete;
  void Function(String message)? _onError;

  bool get isSpeaking => _speaking;
  bool get isRequestInProgress => _requestInProgress;

  void configureHandlers({
    required void Function() onStart,
    required void Function() onComplete,
    required void Function(String message) onError,
  }) {
    _onStart = onStart;
    _onComplete = onComplete;
    _onError = onError;
  }

  /// Prepares the engine. A failed attempt is retried on the next call.
  Future<void> initialize() => _initialization ??= _configure();

  Future<void> _configure() async {
    try {
      await Future.wait([
        _engine.awaitSpeakCompletion(false),
        _engine.setVolume(1.0),
        _engine.setSpeechRate(0.5),
        _engine.setPitch(1.0),
        _engine.setLanguage('en-US'),
      ]);
      _initialized = true;
    } catch (_) {
      _initialization = null;
      throw const TextToSpeechEngineUnavailableException();
    }
  }

  Future<void> _ready() => initialize().timeout(
    _timeout,
    onTimeout: () {
      _initialization = null;
      throw const TextToSpeechEngineUnavailableException();
    },
  );

  String requestedLanguageForText(String text) {
    final urduOnly = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]');
    return urduOnly.hasMatch(text) ? 'Urdu' : 'English';
  }

  /// Speaks all of [text], replacing anything already being spoken.
  ///
  /// The language follows the script of [text] unless [language] is given.
  Future<void> speak(String text, {String? language}) async {
    if (text.trim().isEmpty) {
      throw ArgumentError('Enter text before using playback.');
    }
    if (_disposed || _requestInProgress) return;

    _requestInProgress = true;
    final request = ++_request;
    final previous = _owner;
    final interrupting = previous?._speaking ?? false;
    _takeOver();
    _language = language ?? requestedLanguageForText(text);
    final chunks = splitForSpeech(text);
    try {
      if (kIsWeb && _language == 'English' && !interrupting) {
        // Invoke Web Speech synchronously from the tap handler. Chrome may
        // populate its voice list later; an empty initial list is not failure.
        final stopRequest = _engine.stop();
        final languageRequest = _engine.setLanguage('en-US');
        _remaining = chunks.sublist(1);
        _speaking = true;
        final speech = _engine.speak(chunks.first);
        await _ready();
        await Future.wait([stopRequest, languageRequest, speech]);
        return;
      }

      await _ready();
      await _engine.stop().timeout(_timeout);
      if (kIsWeb && interrupting) {
        // The browser ignores new speech until the cancelled one has ended.
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      await _selectLanguage(_language);
      // Stopped, or replaced by another screen, while preparing.
      if (request != _request || _owner != this) return;

      _remaining = chunks.sublist(1);
      _speaking = true;
      await _speakChunk(chunks.first);
    } catch (error) {
      if (request == _request) {
        _speaking = false;
        _remaining = [];
      }
      if (error is TextToSpeechEngineUnavailableException ||
          error is TextToSpeechVoiceUnavailableException ||
          error is ArgumentError) {
        rethrow;
      }
      if (error is TimeoutException) {
        throw const TextToSpeechEngineUnavailableException();
      }
      throw Exception('Text-to-speech playback failed: $error');
    } finally {
      _requestInProgress = false;
    }
  }

  Future<void> stop() async {
    _request++; // Abandon playback that is still being prepared.
    _remaining = [];
    _speaking = false;
    if (!_initialized || (_owner != null && _owner != this)) return;
    await _engine.stop();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _onStart = null;
    _onComplete = null;
    _onError = null;
    try {
      await stop();
    } catch (error) {
      debugPrint('Could not stop text-to-speech: $error');
    }
    if (_owner == this) _owner = null;
  }

  Future<void> _speakChunk(String text) async {
    final result = await _engine.speak(text).timeout(_timeout);
    if (result == 0) throw StateError('The speech engine rejected the text.');
  }

  /// Routes engine events to this instance and tells the previous one it ended.
  void _takeOver() {
    final previous = _owner;
    _owner = this;
    if (previous != null && previous != this && previous._speaking) {
      previous._request++;
      previous._remaining = [];
      previous._handleEnd();
    }
    _engine.setStartHandler(() {
      _speaking = true;
      _onStart?.call();
    });
    _engine.setCompletionHandler(_handleComplete);
    _engine.setCancelHandler(_handleEnd);
    _engine.setErrorHandler((message) => _handleError(message?.toString()));
  }

  void _handleComplete() {
    if (_remaining.isEmpty) {
      _handleEnd();
      return;
    }
    final next = _remaining.removeAt(0);
    unawaited(
      _speakChunk(next).catchError((Object error) => _handleError('$error')),
    );
  }

  void _handleEnd() {
    _speaking = false;
    _onComplete?.call();
  }

  void _handleError(String? message) {
    // Browsers report a deliberate stop as an error.
    if (message == 'interrupted' || message == 'canceled') {
      _handleEnd();
      return;
    }
    _speaking = false;
    _remaining = [];
    // Android code -9: the voice has not finished downloading.
    final missingVoice =
        message != null &&
        (message.endsWith('- -9') ||
            message == 'language-unavailable' ||
            message == 'voice-unavailable');
    _onError?.call(
      missingVoice
          ? TextToSpeechVoiceUnavailableException(_language).toString()
          : message ?? 'Text-to-speech playback failed.',
    );
  }

  /// Selects a voice for [language], or throws rather than use a wrong one.
  Future<void> _selectLanguage(String language) async {
    if (kIsWeb) {
      if (language == 'English') {
        await _engine.setLanguage('en-US');
        return;
      }
      final voice = await _webVoice('ur');
      if (voice == null) throw TextToSpeechVoiceUnavailableException(language);
      await _engine.setVoice(voice);
      await _engine.setLanguage(voice['locale']!);
      return;
    }

    final tags = language == 'Urdu'
        ? const ['ur-PK', 'ur-IN', 'ur']
        : const ['en-US', 'en-GB', 'en'];
    for (final tag in tags) {
      final result = await _engine.setLanguage(tag).timeout(_timeout);
      if (result != 0 && result != false) return;
    }
    // With no engine bound, every language is reported as missing.
    if (defaultTargetPlatform == TargetPlatform.android) {
      final engines = await _engine.getEngines.timeout(_timeout);
      if (engines is List && engines.isEmpty) {
        throw const TextToSpeechEngineUnavailableException();
      }
    }
    throw TextToSpeechVoiceUnavailableException(language);
  }

  Future<Map<String, String>?> _webVoice(String prefix) async {
    // Browsers load their voice list in the background.
    for (var attempt = 0; attempt < 5; attempt++) {
      final voices = await _engine.getVoices;
      if (voices is List && voices.isNotEmpty) {
        for (final voice in voices.whereType<Map>()) {
          final locale = voice['locale']?.toString() ?? '';
          if (locale.toLowerCase().split(RegExp('[-_]')).first == prefix) {
            return {'name': voice['name'].toString(), 'locale': locale};
          }
        }
        return null;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    return null;
  }

  /// Splits long text at sentence or word boundaries so all of it is spoken.
  @visibleForTesting
  static List<String> splitForSpeech(
    String text, {
    int limit = maxUtteranceLength,
  }) {
    final chunks = <String>[];
    var rest = text;
    while (rest.length > limit) {
      final window = rest.substring(0, limit);
      var cut = window.lastIndexOf(RegExp(r'[.!?۔؟\n]\s*')) + 1;
      if (cut < limit ~/ 2) cut = window.lastIndexOf(RegExp(r'\s')) + 1;
      if (cut <= 0) {
        cut = limit;
        // Do not cut a surrogate pair (such as an emoji) in half.
        if ((rest.codeUnitAt(cut - 1) & 0xFC00) == 0xD800) cut--;
      }
      chunks.add(rest.substring(0, cut));
      rest = rest.substring(cut);
    }
    if (rest.trim().isNotEmpty || chunks.isEmpty) chunks.add(rest);
    return chunks;
  }

  void markSpeaking(bool value) {
    _speaking = value;
  }

  @visibleForTesting
  bool get initialized => _initialized;
}
