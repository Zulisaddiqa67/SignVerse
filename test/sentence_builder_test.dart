import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sentence/sentence_builder.dart';

int _nextId = 0;

SignToken letter(String urdu, {String session = 's1', int? id}) => SignToken(
  sessionId: session,
  eventId: id ?? ++_nextId,
  type: SignTokenType.letter,
  urdu: urdu,
  english: urdu,
);

SignToken word(String urdu, String english, {String session = 's1', int? id}) => SignToken(
  sessionId: session,
  eventId: id ?? ++_nextId,
  type: SignTokenType.word,
  urdu: urdu,
  english: english,
);

SentenceTemplates loadProjectTemplates() =>
    SentenceTemplates.fromJson(File('assets/psl/sentence_templates.json').readAsStringSync());

List<Map<String, dynamic>> loadDeployedWordLabels() {
  final json = jsonDecode(
    File('android/app/src/main/assets/word_labels.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return (json['classes'] as List<dynamic>).cast<Map<String, dynamic>>();
}

SignToken deployedWord(String english) {
  final label = loadDeployedWordLabels().firstWhere((c) => c['english_label'] == english);
  return word(label['urdu_label'] as String, english);
}

void main() {
  group('SentenceBuilder ordering and grouping', () {
    test('consecutive letters form one spelled word; a word sign closes it', () {
      final builder = SentenceBuilder()
        ..add(letter('ا'))
        ..add(letter('ح'))
        ..add(letter('م'))
        ..add(letter('د'))
        ..add(word('شکریہ', 'thanks'))
        ..add(letter('ب'));
      expect(builder.units.map((u) => u.type).toList(), [
        SentenceUnitType.spelled,
        SentenceUnitType.word,
        SentenceUnitType.spelled,
      ]);
      expect(builder.units.first.urdu, 'احمد');
      expect(builder.units.first.open, isFalse);
      expect(builder.units.last.open, isTrue);
    });

    test('End Word starts a new spelled word', () {
      final builder = SentenceBuilder()..add(letter('ب'));
      expect(builder.endWord(), isTrue);
      expect(builder.endWord(), isFalse);
      builder.add(letter('ا'));
      expect(builder.units.map((u) => u.urdu).toList(), ['ب', 'ا']);
    });

    test('keeps arrival order across alphabet and word signs', () {
      final builder = SentenceBuilder()
        ..add(word('میرا', 'my'))
        ..add(word('نام', 'name'))
        ..add(letter('ع'))
        ..add(letter('ل'))
        ..add(letter('ی'));
      expect(builder.units.map((u) => u.urdu).toList(), ['میرا', 'نام', 'علی']);
    });
  });

  group('duplicate prevention', () {
    test('the same native event is added once', () {
      final builder = SentenceBuilder();
      expect(builder.add(word('فون', 'phone', id: 7)), isTrue);
      expect(builder.add(word('فون', 'phone', id: 7)), isFalse);
      expect(builder.units, hasLength(1));
    });

    test('a new native session may reuse event ids', () {
      final builder = SentenceBuilder()
        ..add(word('فون', 'phone', session: 'a', id: 1));
      expect(builder.add(word('اچھا', 'good', session: 'b', id: 1)), isTrue);
      expect(builder.units, hasLength(2));
    });

    test('a cleared sign delivered again is not re-added', () {
      final builder = SentenceBuilder()..add(word('فون', 'phone', id: 50));
      builder.clear();
      expect(builder.add(word('فون', 'phone', id: 50)), isFalse);
      expect(builder.isEmpty, isTrue);
    });

    test('empty labels are ignored', () {
      expect(SentenceBuilder().add(word(' ', 'x')), isFalse);
    });
  });

  group('Undo and Clear', () {
    test('Undo removes the last letter and re-opens the spelled word', () {
      final builder = SentenceBuilder()
        ..add(letter('ع'))
        ..add(letter('ل'))
        ..endWord();
      expect(builder.undo(), isTrue);
      expect(builder.units.single.urdu, 'ع');
      expect(builder.units.single.open, isTrue);
      builder.add(letter('ی'));
      expect(builder.units.single.urdu, 'عی');
    });

    test('Undo removes a whole word sign, then a single-letter word', () {
      final builder = SentenceBuilder()
        ..add(letter('ب'))
        ..add(word('شکریہ', 'thanks'));
      expect(builder.undo(), isTrue);
      expect(builder.units.single.urdu, 'ب');
      expect(builder.undo(), isTrue);
      expect(builder.isEmpty, isTrue);
      expect(builder.undo(), isFalse);
    });

    test('Clear empties the sentence', () {
      final builder = SentenceBuilder()
        ..add(word('میں', 'me'))
        ..add(letter('ا'));
      builder.clear();
      expect(builder.isEmpty, isTrue);
      expect(builder.build(SentenceTemplates.empty).isEmpty, isTrue);
    });

    test('maxUnits caps the sentence length', () {
      final builder = SentenceBuilder(maxUnits: 2)
        ..add(word('میں', 'me'))
        ..add(word('نام', 'name'));
      expect(builder.add(word('فون', 'phone')), isFalse);
    });
  });

  group('rendering', () {
    test('generated template with a fingerspelled name', () {
      final builder = SentenceBuilder()
        ..add(deployedWord('my'))
        ..add(deployedWord('name'))
        ..add(letter('ا'))
        ..add(letter('ح'))
        ..add(letter('م'))
        ..add(letter('د'));
      final output = builder.build(loadProjectTemplates());
      expect(output.parts, hasLength(1));
      final part = output.parts.single;
      expect(part.kind, SentencePartKind.generated);
      expect(part.templateId, 'my_name_is');
      expect(output.urdu, 'میرا نام احمد ہے۔');
      expect(output.english, 'My name is Ahmd.');
      expect(output.needsExpertReview, isTrue);
      expect(output.hasApproximateRomanization, isTrue);
      expect(output.hasGloss, isFalse);
    });

    test('question template matches the deployed label for "what" (Arabic yeh)', () {
      final builder = SentenceBuilder()
        ..add(deployedWord('your'))
        ..add(deployedWord('name'))
        ..add(deployedWord('what'));
      final output = builder.build(loadProjectTemplates());
      expect(output.parts.single.templateId, 'what_is_your_name');
      expect(output.english, 'What is your name?');
    });

    test('unmatched signs become a word-by-word gloss, never a generated sentence', () {
      final builder = SentenceBuilder()
        ..add(deployedWord('eat'))
        ..add(deployedWord('little'))
        ..add(deployedWord('what'));
      final output = builder.build(loadProjectTemplates());
      expect(output.parts.single.kind, SentencePartKind.gloss);
      expect(output.hasGenerated, isFalse);
      expect(output.english, 'eat little what');
      // Display uses the Urdu yeh even though the model label has Arabic yeh.
      expect(output.urdu, 'کھانا کم کیا');
      expect(output.parts.single.needsExpertReview, isFalse);
    });

    test('generated parts and gloss parts are kept separate and in order', () {
      final builder = SentenceBuilder()
        ..add(deployedWord('thanks'))
        ..add(deployedWord('little'))
        ..add(deployedWord('my'))
        ..add(deployedWord('phone'));
      final output = builder.build(loadProjectTemplates());
      expect(output.parts.map((p) => p.kind).toList(), [
        SentencePartKind.generated,
        SentencePartKind.gloss,
        SentencePartKind.generated,
      ]);
      expect(output.parts.map((p) => p.templateId).toList(), ['thank_you', null, 'my_phone']);
      expect(output.english, 'Thank you. little My phone');
    });

    test('the longest matching template wins', () {
      final builder = SentenceBuilder()
        ..add(deployedWord('you'))
        ..add(deployedWord('know'))
        ..add(deployedWord('what'));
      expect(builder.build(loadProjectTemplates()).parts.single.templateId, 'do_you_know');
    });

    test('a spelled word alone is a gloss with approximate romanization', () {
      final builder = SentenceBuilder()
        ..add(letter('ع'))
        ..add(letter('ل'))
        ..add(letter('ی'));
      final output = builder.build(loadProjectTemplates());
      expect(output.parts.single.kind, SentencePartKind.gloss);
      expect(output.urdu, 'علی');
      expect(output.english, 'Aly');
      expect(output.hasApproximateRomanization, isTrue);
    });
  });

  group('project template file', () {
    test('parses, and every template is marked as needing PSL expert review', () {
      final source = File('assets/psl/sentence_templates.json').readAsStringSync();
      final templates = SentenceTemplates.fromJson(source);
      expect(templates.templates, isNotEmpty);
      for (final template in templates.templates) {
        expect(template.reviewStatus, 'needs_psl_expert_review', reason: template.id);
      }
      expect(
        (jsonDecode(source) as Map<String, dynamic>)['review_notice'],
        contains('None has been verified by a PSL expert'),
      );
    });

    test('every word slot exists in the deployed word model labels', () {
      final known = loadDeployedWordLabels().map((c) => c['english_label']).toSet();
      for (final template in loadProjectTemplates().templates) {
        for (final label in template.wordLabels) {
          expect(known, contains(label), reason: '${template.id} uses unknown word "$label"');
        }
      }
    });

    test('invalid templates are rejected', () {
      expect(
        () => SentenceTemplate(id: 'x', pattern: const [], urdu: 'a', english: 'b', reviewStatus: 'r'),
        throwsFormatException,
      );
      expect(
        () => SentenceTemplate(
          id: 'x',
          pattern: const ['spelled'],
          urdu: 'a',
          english: '{spelled}',
          reviewStatus: 'r',
        ),
        throwsFormatException,
      );
      expect(
        () => SentenceTemplate(id: 'x', pattern: const ['letter:a'], urdu: 'a', english: 'b', reviewStatus: 'r'),
        throwsFormatException,
      );
      expect(
        () => SentenceTemplates.fromJson(
          '{"templates":[{"id":"a","pattern":["word:my"],"urdu":"x","english":"y"},'
          '{"id":"a","pattern":["word:name"],"urdu":"x","english":"y"}]}',
        ),
        throwsFormatException,
      );
    });
  });
}
