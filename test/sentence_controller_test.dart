import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sentence/sentence_builder.dart';
import 'package:signverse/features/sign_recognition/sign_recognition_controller.dart';
import 'package:signverse/services/tts_service.dart';

/// Records engine calls; voices listed in [available] are "installed".
class FakeTtsEngine implements TtsEngine {
  FakeTtsEngine({this.available = const {'ur-PK', 'en-US'}});

  final Set<String> available;
  final List<String> calls = [];
  String? language;

  @override
  Future<bool> isLanguageAvailable(String locale) async =>
      available.contains(locale);

  @override
  Future<bool> setLanguage(String locale) async {
    calls.add('setLanguage:$locale');
    language = locale;
    return available.contains(locale);
  }

  @override
  Future<bool> speak(String text) async {
    calls.add('speak:$language:$text');
    return true;
  }

  @override
  Future<void> stop() async => calls.add('stop');
}

const channel = MethodChannel('test/sign_recognition');

Future<String> projectAsset(String path) async => File(path).readAsString();

Map<Object?, Object?> event({
  required String mode,
  String status = 'recognized',
  String? urdu,
  String? english,
  bool isNew = true,
  bool sentence = true,
  String session = 'native-1',
  int? eventId,
  int? recordingFrames,
}) => {
  'hands': [
    {'handedness': 'Right', 'handednessScore': 0.9},
  ],
  'inferenceTimeMs': 10,
  'imageWidth': 480,
  'imageHeight': 640,
  'timestampMs': 1,
  'mirrored': true,
  'recordingFrames': ?recordingFrames,
  'recognition': {
    'mode': mode,
    'status': status,
    'urduLabel': ?urdu,
    'englishLabel': ?english,
    'confidence': 0.95,
    'isNew': isNew,
    'sentence': sentence,
    'sessionId': session,
    'eventId': ?eventId,
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<MethodCall> nativeCalls;
  late Object? Function(MethodCall call) nativeReply;
  late FakeTtsEngine engine;
  late SignRecognitionController controller;

  setUp(() {
    nativeCalls = [];
    nativeReply = (_) => null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          nativeCalls.add(call);
          return nativeReply(call);
        });
    engine = FakeTtsEngine();
    controller = SignRecognitionController(
      tts: TtsService(engine: engine),
      assetLoader: projectAsset,
      methodChannel: channel,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> enterSentenceMode() async {
    await controller.setRecognitionMode(RecognitionMode.sentence);
    await controller.loadTemplates();
  }

  test('sentence mode asks native for sentence timing and switches models manually', () async {
    await enterSentenceMode();
    expect(nativeCalls.last.method, 'setRecognitionMode');
    expect(nativeCalls.last.arguments, {'mode': 'word', 'sentence': true});
    await controller.setSentenceInput(SentenceInput.alphabet);
    expect(nativeCalls.last.arguments, {'mode': 'alphabet', 'sentence': true});
    expect(controller.nativeMode, 'alphabet');
    await controller.setRecognitionMode(RecognitionMode.word);
    expect(nativeCalls.last.arguments, {'mode': 'word', 'sentence': false});
  });

  test('alphabet and word mode are unchanged: no sentence is built', () async {
    controller.handleNativeEvent(
      event(
        mode: 'alphabet',
        urdu: 'ب',
        english: 'Bay',
        eventId: 1,
        sentence: false,
      ),
    );
    expect(controller.lastResult?.urduLabel, 'ب');
    expect(controller.recentResults, hasLength(1));
    expect(controller.sentence.isEmpty, isTrue);
  });

  test(
    'builds a mixed word + spelled sentence across the ABC/Word switch',
    () async {
      await enterSentenceMode();
      controller.handleNativeEvent(
        event(mode: 'word', urdu: 'میرا', english: 'my', eventId: 1),
      );
      controller.handleNativeEvent(
        event(mode: 'word', urdu: 'نام', english: 'name', eventId: 2),
      );
      await controller.setSentenceInput(SentenceInput.alphabet);
      for (final (i, letter) in ['ا', 'ح', 'م', 'د'].indexed) {
        controller.handleNativeEvent(
          event(
            mode: 'alphabet',
            urdu: letter,
            english: letter,
            eventId: 3 + i,
          ),
        );
        // The same letter still held (isNew false) is not added again.
        controller.handleNativeEvent(
          event(
            mode: 'alphabet',
            urdu: letter,
            english: letter,
            eventId: 3 + i,
            isNew: false,
          ),
        );
      }
      final output = controller.sentenceOutput;
      expect(output.urdu, 'میرا نام احمد ہے۔');
      expect(output.english, 'My name is Ahmd.');
      expect(output.parts.single.kind, SentencePartKind.generated);
      expect(output.needsExpertReview, isTrue);
    },
  );

  test('duplicate native events and stale-mode events are ignored', () async {
    await enterSentenceMode();
    controller.handleNativeEvent(
      event(mode: 'word', urdu: 'فون', english: 'phone', eventId: 5),
    );
    controller.handleNativeEvent(
      event(mode: 'word', urdu: 'فون', english: 'phone', eventId: 5),
    );
    // In flight from before the switch: alphabet result while the word model is active.
    controller.handleNativeEvent(
      event(mode: 'alphabet', urdu: 'ب', english: 'Bay', eventId: 6),
    );
    // Produced without sentence timing.
    controller.handleNativeEvent(
      event(
        mode: 'word',
        urdu: 'اچھا',
        english: 'good',
        eventId: 7,
        sentence: false,
      ),
    );
    // Missing event identity cannot be de-duplicated, so it is not added.
    controller.handleNativeEvent(
      event(mode: 'word', urdu: 'اچھا', english: 'good'),
    );
    expect(controller.sentence.units.map((u) => u.urdu).toList(), ['فون']);
  });

  test('Undo, End Word and Clear Sentence', () async {
    await enterSentenceMode();
    await controller.setSentenceInput(SentenceInput.alphabet);
    controller.handleNativeEvent(
      event(mode: 'alphabet', urdu: 'ع', english: 'Ain', eventId: 1),
    );
    controller.handleNativeEvent(
      event(mode: 'alphabet', urdu: 'ل', english: 'Laam', eventId: 2),
    );
    controller.endWord();
    controller.handleNativeEvent(
      event(mode: 'alphabet', urdu: 'ب', english: 'Bay', eventId: 3),
    );
    expect(controller.sentence.units.map((u) => u.urdu).toList(), ['عل', 'ب']);
    controller.undoSentence();
    expect(controller.sentence.units.map((u) => u.urdu).toList(), ['عل']);
    controller.clearSentence();
    expect(controller.sentence.isEmpty, isTrue);
    // Clear does not reset the native classifier, so a held sign is not re-added.
    expect(nativeCalls.where((c) => c.method == 'clearRecognition'), isEmpty);
  });

  test('a new native session (camera restarted) can reuse event ids', () async {
    await enterSentenceMode();
    controller.handleNativeEvent(
      event(
        mode: 'word',
        urdu: 'فون',
        english: 'phone',
        eventId: 1,
        session: 'a',
      ),
    );
    controller.handleNativeEvent(
      event(
        mode: 'word',
        urdu: 'اچھا',
        english: 'good',
        eventId: 1,
        session: 'b',
      ),
    );
    expect(controller.sentence.units, hasLength(2));
  });

  test(
    'Speak sentence uses the Urdu voice for Urdu and English for English',
    () async {
      await enterSentenceMode();
      controller.handleNativeEvent(
        event(mode: 'word', urdu: 'شکریہ', english: 'thanks', eventId: 1),
      );
      await controller.speakSentence(SpeechLanguage.urdu);
      expect(engine.calls.last, 'speak:ur-PK:شکریہ۔');
      await controller.speakSentence(SpeechLanguage.english);
      expect(engine.calls.last, 'speak:en-US:Thank you.');
      expect(controller.speechMessage, isNull);
    },
  );

  test(
    'missing Urdu voice is reported, never read with an English voice',
    () async {
      engine = FakeTtsEngine(available: {'en-US'});
      controller = SignRecognitionController(
        tts: TtsService(engine: engine),
        assetLoader: projectAsset,
        methodChannel: channel,
      );
      await enterSentenceMode();
      controller.handleNativeEvent(
        event(mode: 'word', urdu: 'شکریہ', english: 'thanks', eventId: 1),
      );
      await controller.speakSentence(SpeechLanguage.urdu);
      expect(engine.calls.where((c) => c.startsWith('speak')), isEmpty);
      expect(controller.speechMessage, contains('No Urdu voice'));
    },
  );

  test('template load failure falls back to a labelled gloss', () async {
    controller = SignRecognitionController(
      tts: TtsService(engine: engine),
      assetLoader: (_) async => throw const FormatException('broken'),
      methodChannel: channel,
    );
    await enterSentenceMode();
    controller.handleNativeEvent(
      event(mode: 'word', urdu: 'شکریہ', english: 'thanks', eventId: 1),
    );
    expect(controller.templatesError, contains('word-by-word gloss'));
    expect(controller.sentenceOutput.hasGenerated, isFalse);
    expect(controller.sentenceOutput.hasGloss, isTrue);
  });

  group('data collection', () {
    test('loads the deployed label files', () async {
      await controller.loadLabels();
      expect(controller.alphabetLabels, hasLength(37));
      expect(controller.wordLabels, hasLength(12));
      expect(controller.alphabetLabels.first.kind, 'letter');
      expect(controller.wordLabels.map((l) => l.english), contains('name'));
    });

    test('requires a running camera', () async {
      await controller.loadLabels();
      controller.selectRecordingLabel(controller.wordLabels.first);
      await controller.startRecording();
      expect(controller.isRecording, isFalse);
      expect(controller.recordingMessage, contains('Start the camera'));
      expect(nativeCalls.where((c) => c.method == 'startRecording'), isEmpty);
    });

    test('start and stop send the label and report the saved take', () async {
      await controller.loadLabels();
      controller.isRunning = true; // camera started natively
      final label = controller.wordLabels.firstWhere(
        (l) => l.english == 'name',
      );
      controller.selectRecordingLabel(label);
      nativeReply = (call) => switch (call.method) {
        'startRecording' => '/storage/psl_recordings',
        'stopRecording' => {
          'path': '/storage/psl_recordings/word/x.json',
          'frames': 90,
          'handFrames': 80,
          'durationMs': 3000,
          'truncated': false,
        },
        _ => null,
      };
      await controller.startRecording();
      expect(controller.isRecording, isTrue);
      expect(nativeCalls.last.arguments, {
        'kind': 'word',
        'classIndex': label.classIndex,
        'urduLabel': label.urdu,
        'englishLabel': 'name',
      });
      controller.handleNativeEvent(
        event(mode: 'alphabet', status: 'analyzing', recordingFrames: 42),
      );
      expect(controller.recordingFrames, 42);
      await controller.stopRecording();
      expect(controller.isRecording, isFalse);
      expect(
        controller.recordingMessage,
        contains('Saved 80 hand frames (3.0 s)'),
      );
    });

    test(
      'a take with no hand is reported as not saved; cancel discards',
      () async {
        await controller.loadLabels();
        controller.isRunning = true;
        controller.selectRecordingLabel(controller.alphabetLabels.first);
        await controller.startRecording();
        await controller.stopRecording();
        expect(controller.recordingMessage, contains('Nothing saved'));
        await controller.startRecording();
        await controller.cancelRecording();
        expect(nativeCalls.last.method, 'cancelRecording');
        expect(controller.isRecording, isFalse);
      },
    );

    test('native errors are shown', () async {
      await controller.loadLabels();
      controller.isRunning = true;
      controller.selectRecordingLabel(controller.alphabetLabels.first);
      nativeReply = (_) => throw PlatformException(
        code: 'RECORDING_UNAVAILABLE',
        message: 'Start the camera',
      );
      await controller.startRecording();
      expect(controller.isRecording, isFalse);
      expect(controller.recordingMessage, 'Start the camera');
    });
  });
}
