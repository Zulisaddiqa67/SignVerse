import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sign_screens.dart';
import 'package:signverse/services/text_to_speech_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('flutter_tts');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Set<String> languages;
  late List<String> engines;
  late bool failInit;

  List<Object?> spoken() => [
    for (final c in calls)
      if (c.method == 'speak') c.arguments,
  ];

  Future<void> emit(String method, [Object? arguments]) =>
      messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );

  setUp(() {
    calls = [];
    languages = {'en-US', 'ur-PK'};
    engines = ['com.google.android.tts'];
    failInit = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (failInit) throw PlatformException(code: 'TtsError');
      return switch (call.method) {
        'setLanguage' => languages.contains(call.arguments) ? 1 : 0,
        'getEngines' => engines,
        _ => 1,
      };
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('a failed initialization is retried', () async {
    final service = TextToSpeechService();
    failInit = true;
    await expectLater(
      service.initialize(),
      throwsA(isA<TextToSpeechEngineUnavailableException>()),
    );
    failInit = false;
    await service.initialize();
    expect(service.initialized, isTrue);
    await service.dispose();
  });

  test('empty text is rejected without reaching the engine', () async {
    final service = TextToSpeechService();
    await expectLater(service.speak('  \n '), throwsArgumentError);
    expect(spoken(), isEmpty);
    await service.dispose();
  });

  test('Urdu text selects an Urdu voice', () async {
    final service = TextToSpeechService();
    await service.speak('آپ کیسے ہیں؟');
    final lastLanguage = calls.lastWhere((c) => c.method == 'setLanguage');
    expect(lastLanguage.arguments, 'ur-PK');
    expect(spoken(), ['آپ کیسے ہیں؟']);
    await service.dispose();
  });

  test('a missing Urdu voice is explained, not replaced', () async {
    languages = {'en-US'};
    final service = TextToSpeechService();
    await expectLater(
      service.speak('سلام'),
      throwsA(
        isA<TextToSpeechVoiceUnavailableException>().having(
          (e) => e.toString(),
          'message',
          allOf(contains('Urdu'), contains('Install voice data')),
        ),
      ),
    );
    expect(spoken(), isEmpty);
    expect(service.isSpeaking, isFalse);
    await service.dispose();
  });

  test('a missing engine is reported as such', () async {
    languages = {};
    engines = [];
    final service = TextToSpeechService();
    await expectLater(
      service.speak('Hello'),
      throwsA(isA<TextToSpeechEngineUnavailableException>()),
    );
    await service.dispose();
  });

  test('tracks playback state through start, completion and errors', () async {
    final events = <String>[];
    final service = TextToSpeechService()
      ..configureHandlers(
        onStart: () => events.add('start'),
        onComplete: () => events.add('complete'),
        onError: (message) => events.add(message),
      );
    await service.speak('Hello');
    await emit('speak.onStart');
    expect(service.isSpeaking, isTrue);
    await emit('speak.onComplete');
    expect(service.isSpeaking, isFalse);

    await service.speak('Hello');
    await emit('speak.onError', 'interrupted');
    await service.speak('Hello');
    await emit('speak.onError', 'broken');
    expect(service.isSpeaking, isFalse);
    expect(events, ['start', 'complete', 'complete', 'broken']);
    await service.dispose();
  });

  test('repeated taps do not overlap, and stop ends playback', () async {
    final service = TextToSpeechService();
    await Future.wait([service.speak('Hello'), service.speak('Hello')]);
    expect(spoken(), ['Hello']);
    calls.clear();
    await service.stop();
    expect(calls.single.method, 'stop');
    expect(service.isSpeaking, isFalse);
    await service.dispose();
  });

  test('stopping during preparation prevents playback', () async {
    final service = TextToSpeechService();
    await service.initialize();
    final pending = service.speak('Hello');
    await service.stop();
    await pending;
    expect(spoken(), isEmpty);
    await service.dispose();
  });

  test('an older screen gets events again after a newer one closes', () async {
    var firstCompleted = 0;
    final first = TextToSpeechService()
      ..configureHandlers(
        onStart: () {},
        onComplete: () => firstCompleted++,
        onError: (_) {},
      );
    final second = TextToSpeechService();
    await first.speak('one');
    await second.speak('two');
    expect(first.isSpeaking, isFalse);
    expect(firstCompleted, 1, reason: 'told it was replaced');

    calls.clear();
    await first.stop();
    expect(calls, isEmpty, reason: 'must not stop the other screen');

    await second.dispose();
    await first.speak('three');
    await emit('speak.onComplete');
    expect(firstCompleted, 2);
    await first.dispose();
  });

  test('long messages are spoken completely, in order', () async {
    final text = List.generate(900, (i) => 'Sentence $i.').join(' ');
    expect(TextToSpeechService.splitForSpeech(text).join(), text);
    expect(
      '😀' * 10,
      TextToSpeechService.splitForSpeech('😀' * 10, limit: 7).join(),
    );

    final service = TextToSpeechService();
    await service.speak(text);
    final expected = TextToSpeechService.splitForSpeech(text);
    expect(expected.length, greaterThan(1));
    for (var i = 1; i < expected.length; i++) {
      await emit('speak.onComplete');
      await Future<void>.delayed(Duration.zero);
    }
    expect(spoken(), expected);
    expect(service.isSpeaking, isTrue);
    await emit('speak.onComplete');
    expect(service.isSpeaking, isFalse);
    await service.dispose();
  });

  testWidgets('Sign to Speech speaks the phrase', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SignToSpeechResultScreen(phrase: 'Thank you')),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(spoken(), ['Thank you']);
    expect(find.textContaining('playback was requested'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
