import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/communication/communication_screens.dart';
import 'package:signverse/services/speech_recognition_service.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Stands in for the plugin, including its habit of keeping only the callbacks
/// passed to the first successful initialize().
class FakeSpeechEngine extends SpeechToText {
  FakeSpeechEngine() : super.withMethodChannel();

  bool available = true;
  bool permitted = true;
  Object? initializeError;
  bool _ready = false;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  String? localeId;
  SpeechResultListener? resultListener;

  @override
  bool get isListening => false;

  @override
  Future<bool> get hasPermission async => permitted;

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) async {
    if (_ready) return true;
    if (initializeError != null) throw initializeError!;
    errorListener = onError;
    statusListener = onStatus;
    return _ready = available;
  }

  @override
  Future listen({
    SpeechResultListener? onResult,
    Duration? listenFor,
    Duration? pauseFor,
    String? localeId,
    SpeechSoundLevelChange? onSoundLevelChange,
    cancelOnError = false,
    partialResults = true,
    onDevice = false,
    ListenMode listenMode = ListenMode.confirmation,
    sampleRate = 0,
    SpeechListenOptions? listenOptions,
  }) async {
    listenCalls++;
    resultListener = onResult;
    this.localeId = listenOptions?.localeId;
    statusListener?.call(SpeechToText.listeningStatus);
  }

  @override
  Future<void> stop() async => stopCalls++;

  @override
  Future<void> cancel() async => cancelCalls++;

  void hear(String words, {bool isFinal = false}) => resultListener!(
    SpeechRecognitionResult.init([
      SpeechRecognitionWords(words, null, 0.9),
    ], isFinal ? ResultType.finalResult : ResultType.partial),
  );

  void fail(String code) => errorListener!(SpeechRecognitionError(code, true));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeSpeechEngine engine;
  late SpeechRecognitionService service;
  late List<SpeechInputState> states;

  setUp(() {
    engine = FakeSpeechEngine();
    service = SpeechRecognitionService(engine: engine);
    states = [];
    service.addListener(() {
      if (states.isEmpty || states.last != service.state) {
        states.add(service.state);
      }
    });
  });

  test('moves through starting, listening, processing and success', () async {
    await service.start();
    expect(service.isListening, isTrue);

    engine.hear('hello');
    expect(service.transcript, 'hello');
    await service.stop();
    engine.hear('hello there', isFinal: true);

    expect(service.transcript, 'hello there');
    expect(states, [
      SpeechInputState.starting,
      SpeechInputState.listening,
      SpeechInputState.processing,
      SpeechInputState.success,
    ]);
    service.dispose();
  });

  test('can be restarted with a fresh transcript', () async {
    await service.start();
    engine.hear('first');
    engine.statusListener!(SpeechToText.doneStatus);
    expect(service.state, SpeechInputState.success);

    await service.start();
    expect(service.transcript, isEmpty);
    expect(service.isListening, isTrue);
    service.dispose();
  });

  test('repeated taps open the microphone only once', () async {
    await Future.wait([service.start(), service.start()]);
    await service.start();
    expect(engine.listenCalls, 1);
    service.dispose();
  });

  testWidgets('finishes even if the recognizer never reports done', (
    tester,
  ) async {
    await service.start();
    engine.hear('browser words');
    engine.statusListener!(SpeechToText.notListeningStatus);
    expect(service.state, SpeechInputState.processing);
    await tester.pump(SpeechRecognitionService.settleTimeout);
    expect(service.state, SpeechInputState.success);
    service.dispose();
  });

  test('explains a denied microphone permission and allows a retry', () async {
    engine
      ..available = false
      ..permitted = false;
    await service.start();
    expect(service.state, SpeechInputState.error);
    expect(service.errorMessage, contains('Microphone permission is off'));

    engine.available = true;
    await service.start();
    expect(service.isListening, isTrue);
    service.dispose();
  });

  test('explains a missing speech recognition service', () async {
    engine.initializeError = PlatformException(code: 'recognizerNotAvailable');
    await service.start();
    expect(service.state, SpeechInputState.error);
    expect(service.errorMessage, contains('No speech recognition service'));
    service.dispose();
  });

  test('a late done status does not hide an error', () async {
    await service.start();
    engine.fail('error_network');
    engine.statusListener!(SpeechToText.doneStatus);
    expect(service.state, SpeechInputState.error);
    expect(service.errorMessage, contains('internet connection'));
    service.dispose();
  });

  test('keeps heard words when the recognizer times out on silence', () async {
    await service.start();
    engine.hear('kept');
    engine.fail('error_speech_timeout');
    expect(service.state, SpeechInputState.success);
    expect(service.transcript, 'kept');
    service.dispose();
  });

  test('selects the requested language', () async {
    await service.start(language: 'Urdu');
    expect(engine.localeId, 'ur-PK');
    await service.cancel();
    await service.start(language: 'English');
    expect(engine.localeId, 'en-US');
    await service.cancel();
    await service.start();
    expect(engine.localeId, isNull, reason: 'uses the device language');
    service.dispose();
  });

  test('names the language the recognizer does not support', () async {
    await service.start(language: 'Urdu');
    engine.fail('error_language_not_supported');
    expect(
      service.errorMessage,
      contains('Urdu speech recognition is not available'),
    );
    service.dispose();
  });

  test('a second screen receives events and ends the first session', () async {
    await service.start();
    final second = SpeechRecognitionService(engine: engine);
    await second.start();

    expect(service.state, SpeechInputState.idle);
    expect(second.isListening, isTrue);
    engine.hear('for the second screen');
    engine.statusListener!(SpeechToText.doneStatus);
    expect(second.state, SpeechInputState.success);
    expect(service.transcript, isEmpty);

    service.dispose();
    second.dispose();
  });

  test('leaving the screen closes the microphone', () async {
    await service.start();
    service.dispose();
    expect(engine.cancelCalls, 1);
    engine.hear('too late');
    expect(service.transcript, isEmpty);
  });

  testWidgets('going to the background stops the microphone', (tester) async {
    await service.start();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    expect(service.state, SpeechInputState.processing);
    expect(engine.stopCalls, 1);
    service.dispose();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  });

  testWidgets('Live Results shows recognized words and can stop', (
    tester,
  ) async {
    await service.start();
    await tester.pumpWidget(
      MaterialApp(home: SpeechToTextLiveScreen(speech: service)),
    );
    engine.hear('good morning');
    await tester.pump();
    expect(find.text('good morning'), findsOneWidget);

    await tester.ensureVisible(find.text('Stop listening'));
    await tester.tap(find.text('Stop listening'));
    await tester.pump();
    expect(engine.stopCalls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    service.dispose();
  });
}
