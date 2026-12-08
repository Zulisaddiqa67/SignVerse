import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

enum SpeechLanguage { urdu, english }

enum SpeakOutcome {
  spoken,
  nothingToSpeak,

  /// No installed voice for the language. Urdu text is never read with an
  /// English voice, which would mispronounce it.
  languageUnavailable,
  failed,
}

/// The engine calls used by [TtsService]; replaced by a fake in tests.
abstract class TtsEngine {
  Future<bool> isLanguageAvailable(String locale);
  Future<bool> setLanguage(String locale);
  Future<bool> speak(String text);
  Future<void> stop();
}

class FlutterTtsEngine implements TtsEngine {
  FlutterTtsEngine([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _configured = false;

  Future<void> _configure() async {
    if (_configured) return;
    _configured = true;
    await _tts.awaitSpeakCompletion(true);
    await _tts.setSpeechRate(0.45);
  }

  @override
  Future<bool> isLanguageAvailable(String locale) async =>
      await _tts.isLanguageAvailable(locale) == true;

  @override
  Future<bool> setLanguage(String locale) async {
    await _configure();
    final result = await _tts.setLanguage(locale);
    return result == 1 || result == true;
  }

  @override
  Future<bool> speak(String text) async {
    await _configure();
    final result = await _tts.speak(text);
    return result == 1 || result == true;
  }

  @override
  Future<void> stop() async {
    await _tts.stop();
  }
}

/// Speaks Urdu (ur-PK, then ur) or English (en-US, then en-GB) text.
class TtsService {
  TtsService({TtsEngine? engine}) {
    _engine = engine;
  }

  /// Created on first use so constructing the service needs no platform plugin.
  TtsEngine? _engine;
  TtsEngine get _tts => _engine ??= FlutterTtsEngine();

  static const Map<SpeechLanguage, List<String>> locales = {
    SpeechLanguage.urdu: ['ur-PK', 'ur'],
    SpeechLanguage.english: ['en-US', 'en-GB', 'en'],
  };

  final Map<SpeechLanguage, String?> _resolved = {};

  /// The first installed locale for [language], or null.
  Future<String?> resolveLocale(SpeechLanguage language) async {
    if (_resolved.containsKey(language)) return _resolved[language];
    String? found;
    for (final locale in locales[language]!) {
      try {
        if (await _tts.isLanguageAvailable(locale)) {
          found = locale;
          break;
        }
      } on PlatformException catch (error) {
        debugPrint('TTS availability check failed for $locale: $error');
      }
    }
    // Only cache successes so a voice installed later is picked up.
    if (found != null) _resolved[language] = found;
    return found;
  }

  Future<SpeakOutcome> speak(String text, SpeechLanguage language) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return SpeakOutcome.nothingToSpeak;
    final locale = await resolveLocale(language);
    if (locale == null) return SpeakOutcome.languageUnavailable;
    try {
      await _tts.stop();
      if (!await _tts.setLanguage(locale)) {
        _resolved.remove(language);
        return SpeakOutcome.languageUnavailable;
      }
      return await _tts.speak(trimmed)
          ? SpeakOutcome.spoken
          : SpeakOutcome.failed;
    } on PlatformException catch (error) {
      debugPrint('TTS failed: $error');
      return SpeakOutcome.failed;
    } on MissingPluginException {
      return SpeakOutcome.failed;
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }

  /// User-facing explanation for a non-spoken outcome, or null.
  static String? describe(SpeakOutcome outcome, SpeechLanguage language) =>
      switch (outcome) {
        SpeakOutcome.spoken => null,
        SpeakOutcome.nothingToSpeak => 'There is nothing to speak yet.',
        SpeakOutcome.languageUnavailable =>
          language == SpeechLanguage.urdu
              ? 'No Urdu voice is installed. Install Urdu voice data in Android Settings > '
                    'Text-to-speech (Speech Services by Google).'
              : 'No English voice is installed on this device.',
        SpeakOutcome.failed => 'Text-to-speech failed. Please try again.',
      };
}

/// True when [text] contains Arabic-script (Urdu) characters.
bool containsUrduScript(String text) => RegExp(r'[؀-ۿݐ-ݿ]').hasMatch(text);
