import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/text_to_speech_service.dart';

/// Adds text-to-speech to a screen: playback state, error messages, cleanup.
mixin SpeechPlayback<T extends StatefulWidget> on State<T> {
  final _tts = TextToSpeechService();
  bool _speaking = false;
  int _stops = 0;

  bool get isSpeaking => _speaking;

  @override
  void initState() {
    super.initState();
    _tts.configureHandlers(
      onStart: () => _setSpeaking(true),
      onComplete: () => _setSpeaking(false),
      onError: (message) {
        _setSpeaking(false);
        showSpeechMessage(message);
      },
    );
    unawaited(
      _tts.initialize().catchError((Object error) {
        debugPrint('Text-to-speech initialization failed: $error');
      }),
    );
  }

  @override
  void dispose() {
    unawaited(_tts.dispose());
    super.dispose();
  }

  /// Speaks [text] and returns whether playback was started.
  Future<bool> speakText(String text) async {
    if (text.trim().isEmpty) {
      showSpeechMessage('Enter text before using playback.');
      return false;
    }
    if (_tts.isRequestInProgress) return false;
    final stops = _stops;
    try {
      await _tts.speak(text);
      if (!mounted || stops != _stops) return false;
      _setSpeaking(_tts.isSpeaking);
      return true;
    } on Exception catch (error) {
      _setSpeaking(false);
      showSpeechMessage(error.toString());
      return false;
    }
  }

  Future<void> stopSpeaking() async {
    _stops++;
    _setSpeaking(false);
    try {
      await _tts.stop();
    } on Exception catch (error) {
      debugPrint('Could not stop text-to-speech: $error');
    }
  }

  void showSpeechMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _setSpeaking(bool value) {
    if (mounted && _speaking != value) setState(() => _speaking = value);
  }
}
