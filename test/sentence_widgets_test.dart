import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sentence/sentence_builder.dart';
import 'package:signverse/features/sign_recognition/sentence/sentence_panel.dart';
import 'package:signverse/features/sign_recognition/sign_recognition_controller.dart';
import 'package:signverse/features/sign_recognition/sign_screens.dart';
import 'package:signverse/services/tts_service.dart';

import 'sentence_controller_test.dart' show FakeTtsEngine;

SignToken _word(int id, String urdu, String english) => SignToken(
  sessionId: 's',
  eventId: id,
  type: SignTokenType.word,
  urdu: urdu,
  english: english,
);

SignToken _letter(int id, String urdu) => SignToken(
  sessionId: 's',
  eventId: id,
  type: SignTokenType.letter,
  urdu: urdu,
  english: urdu,
);

SentenceTemplates _templates() => SentenceTemplates.fromJson(
  File('assets/psl/sentence_templates.json').readAsStringSync(),
);

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('SentencePanel', () {
    late List<String> actions;
    late SentenceInput? changedTo;

    Widget panel(
      SentenceOutput output, {
      bool canEndWord = false,
      bool canUndo = true,
      String? speech,
    }) {
      return _host(
        SentencePanel(
          output: output,
          input: SentenceInput.word,
          onInputChanged: (input) => changedTo = input,
          canEndWord: canEndWord,
          canUndo: canUndo,
          onUndo: () => actions.add('undo'),
          onClear: () => actions.add('clear'),
          onEndWord: () => actions.add('end'),
          onSpeakUrdu: () => actions.add('urdu'),
          onSpeakEnglish: () => actions.add('english'),
          onSend: () => actions.add('send'),
          speechMessage: speech,
        ),
      );
    }

    setUp(() {
      actions = [];
      changedTo = null;
    });

    testWidgets('empty sentence disables sentence actions', (tester) async {
      await tester.pumpWidget(panel(const SentenceOutput([]), canUndo: false));
      expect(find.textContaining('No signs yet'), findsOneWidget);
      for (final key in [
        'sentence-undo',
        'sentence-clear',
        'sentence-end-word',
        'sentence-speak-urdu',
        'sentence-send',
      ]) {
        await tester.tap(find.byKey(Key(key)), warnIfMissed: false);
      }
      expect(actions, isEmpty);
    });

    testWidgets(
      'generated and gloss parts are labelled separately; Urdu is RTL',
      (tester) async {
        final builder = SentenceBuilder()
          ..add(_word(1, 'شکریہ', 'thanks'))
          ..add(_word(2, 'کم', 'little'));
        await tester.pumpWidget(panel(builder.build(_templates())));
        expect(find.byKey(const Key('chip-generated')), findsOneWidget);
        expect(find.byKey(const Key('chip-gloss')), findsOneWidget);
        expect(find.textContaining('needs PSL expert review'), findsOneWidget);
        final urdu = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('sentence-urdu')),
            matching: find.byType(Text),
          ),
        );
        expect(urdu.textDirection, TextDirection.rtl);
        expect(urdu.textSpan!.toPlainText(), 'شکریہ۔ کم');
        final english = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('sentence-english')),
            matching: find.byType(Text),
          ),
        );
        expect(english.textSpan!.toPlainText(), 'Thank you. little');
      },
    );

    testWidgets('gloss-only sentence has no generated chip', (tester) async {
      final builder = SentenceBuilder()..add(_word(1, 'کم', 'little'));
      await tester.pumpWidget(panel(builder.build(_templates())));
      expect(find.byKey(const Key('chip-generated')), findsNothing);
      expect(find.byKey(const Key('chip-gloss')), findsOneWidget);
    });

    testWidgets('spelled word shows the approximate romanization note', (
      tester,
    ) async {
      final builder = SentenceBuilder()
        ..add(_letter(1, 'ع'))
        ..add(_letter(2, 'ل'));
      await tester.pumpWidget(
        panel(builder.build(_templates()), canEndWord: true),
      );
      expect(find.textContaining('approximate'), findsOneWidget);
    });

    testWidgets(
      'buttons call their actions and the ABC/Word switch reports changes',
      (tester) async {
        final builder = SentenceBuilder()..add(_letter(1, 'ب'));
        await tester.pumpWidget(
          panel(
            builder.build(_templates()),
            canEndWord: true,
            speech: 'No Urdu voice',
          ),
        );
        for (final key in [
          'sentence-undo',
          'sentence-end-word',
          'sentence-clear',
          'sentence-speak-urdu',
          'sentence-speak-english',
          'sentence-send',
        ]) {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.tap(find.byKey(Key(key)));
        }
        expect(actions, ['undo', 'end', 'clear', 'urdu', 'english', 'send']);
        await tester.tap(find.text('ABC'));
        expect(changedTo, SentenceInput.alphabet);
        expect(find.byKey(const Key('speech-message')), findsOneWidget);
      },
    );
  });

  group('DataCollectionPanel', () {
    testWidgets(
      'lists labels from the deployed label files; start needs a choice',
      (tester) async {
        final controller = SignRecognitionController(
          tts: TtsService(engine: FakeTtsEngine()),
          assetLoader: (path) async => File(path).readAsString(),
        );
        await tester.runAsync(controller.loadLabels);
        await tester.pumpWidget(
          _host(
            ListenableBuilder(
              listenable: controller,
              builder: (_, _) => DataCollectionPanel(controller: controller),
            ),
          ),
        );
        await tester.pump();
        final start = tester.widget<FilledButton>(
          find.ancestor(
            of: find.text('Start recording'),
            matching: find.byWidgetPredicate((w) => w is FilledButton),
          ),
        );
        expect(start.onPressed, isNull);
        await tester.tap(find.byKey(const Key('recording-label')));
        await tester.pumpAndSettle();
        expect(find.textContaining('name'), findsWidgets);
        await tester.tap(find.textContaining('—  name').last);
        await tester.pumpAndSettle();
        expect(controller.recordingLabel?.english, 'name');
        // Switching to letters clears the word choice.
        await tester.tap(find.text('Letter'));
        await tester.pumpAndSettle();
        expect(controller.recordingLabel, isNull);
      },
    );
  });

  group('SignToSpeechResultScreen', () {
    testWidgets('speaks each language with its own voice', (tester) async {
      final engine = FakeTtsEngine();
      await tester.pumpWidget(
        MaterialApp(
          home: SignToSpeechResultScreen(
            phrase: 'شکریہ۔\nThank you.',
            tts: TtsService(engine: engine),
          ),
        ),
      );
      expect(find.text('شکریہ۔'), findsOneWidget);
      await tester.tap(find.byKey(const Key('speak-urdu')));
      await tester.pumpAndSettle();
      expect(engine.calls, contains('speak:ur-PK:شکریہ۔'));
      await tester.tap(find.byKey(const Key('speak-english')));
      await tester.pumpAndSettle();
      expect(engine.calls.last, 'speak:en-US:Thank you.');
    });

    testWidgets('explains a missing Urdu voice', (tester) async {
      final engine = FakeTtsEngine(available: {'en-US'});
      await tester.pumpWidget(
        MaterialApp(
          home: SignToSpeechResultScreen(
            phrase: 'شکریہ',
            tts: TtsService(engine: engine),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('speak-urdu')));
      await tester.pumpAndSettle();
      expect(find.textContaining('No Urdu voice is installed'), findsOneWidget);
      expect(engine.calls.where((c) => c.startsWith('speak')), isEmpty);
      // English button is disabled: there is no English text.
      final english = tester.widget<ButtonStyleButton>(
        find.ancestor(
          of: find.text('Speak English'),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(english.onPressed, isNull);
    });
  });

  group('TtsService', () {
    test('falls back from ur-PK to ur and caches only successes', () async {
      final engine = FakeTtsEngine(available: {'ur', 'en-GB'});
      final tts = TtsService(engine: engine);
      expect(await tts.resolveLocale(SpeechLanguage.urdu), 'ur');
      expect(await tts.resolveLocale(SpeechLanguage.english), 'en-GB');
      expect(
        await tts.speak('  ', SpeechLanguage.urdu),
        SpeakOutcome.nothingToSpeak,
      );
      expect(await tts.speak('سلام', SpeechLanguage.urdu), SpeakOutcome.spoken);
      expect(engine.calls.last, 'speak:ur:سلام');
    });

    test('script detection', () {
      expect(containsUrduScript('میرا نام'), isTrue);
      expect(containsUrduScript('My name'), isFalse);
    });
  });
}
