import 'dart:collection';
import 'dart:convert';

/// Phase 1 sentence construction from individually recognized PSL signs.
///
/// Signs arrive one at a time from the native recognizer. Consecutive alphabet
/// signs form one fingerspelled word; a word sign or [SentenceBuilder.endWord]
/// closes it. The ordered units are rendered with reviewed-or-draft templates
/// where one matches, and as a clearly labelled word-by-word gloss otherwise.

enum SignTokenType { letter, word }

/// One recognized sign, as reported by the native recognizer.
class SignToken {
  const SignToken({
    required this.sessionId,
    required this.eventId,
    required this.type,
    required this.urdu,
    required this.english,
    this.confidence,
  });

  /// Identifies one native classifier instance; event ids restart per session.
  final String sessionId;
  final int eventId;
  final SignTokenType type;
  final String urdu;
  final String english;
  final double? confidence;

  String get dedupeKey => '$sessionId:$eventId';
}

enum SentenceUnitType { word, spelled }

/// A word sign, or a fingerspelled word made of letter signs.
class SentenceUnit {
  SentenceUnit._(this.type, List<SignToken> tokens, {required this.open})
    : _tokens = tokens;

  final SentenceUnitType type;
  final List<SignToken> _tokens;

  /// A spelled word stays open until a word sign or End Word closes it.
  bool open;

  List<SignToken> get tokens => List.unmodifiable(_tokens);

  String get urdu => type == SentenceUnitType.word
      ? normalizeUrduDisplay(_tokens.single.urdu)
      : _tokens.map((t) => normalizeUrduDisplay(t.urdu)).join();

  /// English label for a word; approximate romanization for a spelled word.
  String get english => type == SentenceUnitType.word
      ? _tokens.single.english
      : romanizeSpelling(_tokens.map((t) => t.urdu));
}

enum SentencePartKind { generated, gloss }

/// A rendered piece of the sentence.
class SentencePart {
  const SentencePart({
    required this.kind,
    required this.urdu,
    required this.english,
    this.templateId,
    this.reviewStatus,
    this.containsApproximateRomanization = false,
  });

  final SentencePartKind kind;
  final String urdu;
  final String english;
  final String? templateId;
  final String? reviewStatus;

  /// English contains a romanized fingerspelled word, which is approximate.
  final bool containsApproximateRomanization;

  bool get needsExpertReview =>
      kind == SentencePartKind.generated && reviewStatus != 'reviewed';
}

class SentenceOutput {
  const SentenceOutput(this.parts);

  final List<SentencePart> parts;

  bool get isEmpty => parts.isEmpty;
  String get urdu => parts.map((p) => p.urdu).join(' ');
  String get english => parts.map((p) => p.english).join(' ');
  bool get hasGloss => parts.any((p) => p.kind == SentencePartKind.gloss);
  bool get hasGenerated => parts.any((p) => p.kind == SentencePartKind.generated);
  bool get needsExpertReview => parts.any((p) => p.needsExpertReview);
  bool get hasApproximateRomanization =>
      parts.any((p) => p.containsApproximateRomanization);
}

class SentenceTemplate {
  SentenceTemplate({
    required this.id,
    required this.pattern,
    required this.urdu,
    required this.english,
    required this.reviewStatus,
  }) {
    if (pattern.isEmpty) {
      throw FormatException('Template $id has an empty pattern.');
    }
    final spelled = pattern.where((slot) => slot == 'spelled').length;
    if (spelled > 1) {
      throw FormatException('Template $id may contain at most one spelled slot.');
    }
    for (final slot in pattern) {
      if (slot != 'spelled' && !slot.startsWith('word:')) {
        throw FormatException('Template $id has an invalid slot "$slot".');
      }
    }
    final usesPlaceholder =
        urdu.contains('{spelled}') || english.contains('{spelled}');
    if (spelled == 1 && !(urdu.contains('{spelled}') && english.contains('{spelled}'))) {
      throw FormatException('Template $id must use {spelled} in both languages.');
    }
    if (spelled == 0 && usesPlaceholder) {
      throw FormatException('Template $id uses {spelled} without a spelled slot.');
    }
  }

  final String id;
  final List<String> pattern;
  final String urdu;
  final String english;
  final String reviewStatus;

  /// English labels of the word slots (used to validate against the model labels).
  Iterable<String> get wordLabels => pattern
      .where((slot) => slot.startsWith('word:'))
      .map((slot) => slot.substring(5));

  bool matches(List<SentenceUnit> units, int start) {
    if (start + pattern.length > units.length) return false;
    for (var i = 0; i < pattern.length; i++) {
      final unit = units[start + i];
      final slot = pattern[i];
      if (slot == 'spelled') {
        if (unit.type != SentenceUnitType.spelled) return false;
      } else {
        if (unit.type != SentenceUnitType.word) return false;
        if (unit.tokens.single.english.toLowerCase() != slot.substring(5).toLowerCase()) {
          return false;
        }
      }
    }
    return true;
  }
}

class SentenceTemplates {
  SentenceTemplates(List<SentenceTemplate> templates)
    : templates = List.unmodifiable(
        // Longest patterns first so the most specific template wins.
        [...templates]..sort((a, b) => b.pattern.length.compareTo(a.pattern.length)),
      );

  factory SentenceTemplates.fromJson(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final items = json['templates'] as List<dynamic>? ?? const [];
    final ids = <String>{};
    final templates = items.map((raw) {
      final item = raw as Map<String, dynamic>;
      final template = SentenceTemplate(
        id: item['id'] as String,
        pattern: (item['pattern'] as List<dynamic>).cast<String>(),
        urdu: item['urdu'] as String,
        english: item['english'] as String,
        reviewStatus: item['review_status'] as String? ?? 'needs_psl_expert_review',
      );
      if (!ids.add(template.id)) {
        throw FormatException('Duplicate template id ${template.id}.');
      }
      return template;
    }).toList();
    return SentenceTemplates(templates);
  }

  static final SentenceTemplates empty = SentenceTemplates(const []);

  final List<SentenceTemplate> templates;
}

class SentenceBuilder {
  SentenceBuilder({this.maxUnits = 60});

  final int maxUnits;
  final List<SentenceUnit> _units = [];
  final Set<String> _seen = HashSet<String>();

  UnmodifiableListView<SentenceUnit> get units => UnmodifiableListView(_units);
  bool get isEmpty => _units.isEmpty;
  bool get hasOpenSpelledWord =>
      _units.isNotEmpty && _units.last.type == SentenceUnitType.spelled && _units.last.open;

  /// Adds a recognized sign in arrival order. Returns false for duplicates
  /// (the same native event delivered twice) or when the sentence is full.
  bool add(SignToken token) {
    if (_seen.contains(token.dedupeKey)) return false;
    if (token.urdu.trim().isEmpty) return false;
    if (token.type == SignTokenType.letter && hasOpenSpelledWord) {
      _seen.add(token.dedupeKey);
      _units.last._tokens.add(token);
      return true;
    }
    if (_units.length >= maxUnits) return false;
    _seen.add(token.dedupeKey);
    if (hasOpenSpelledWord) _units.last.open = false;
    if (token.type == SignTokenType.letter) {
      _units.add(SentenceUnit._(SentenceUnitType.spelled, [token], open: true));
    } else {
      _units.add(SentenceUnit._(SentenceUnitType.word, [token], open: false));
    }
    return true;
  }

  /// Closes the current fingerspelled word so the next letter starts a new one.
  bool endWord() {
    if (!hasOpenSpelledWord) return false;
    _units.last.open = false;
    return true;
  }

  /// Removes the last sign: the last letter of a spelled word (re-opening it
  /// for more letters), or the last word sign.
  bool undo() {
    if (_units.isEmpty) return false;
    final last = _units.last;
    if (last.type == SentenceUnitType.spelled && last._tokens.length > 1) {
      last._tokens.removeLast();
      last.open = true;
      return true;
    }
    _units.removeLast();
    return true;
  }

  void clear() {
    _units.clear();
    // Seen ids are kept so a late duplicate of a cleared sign is not re-added.
  }

  SentenceOutput build(SentenceTemplates templates) {
    final parts = <SentencePart>[];
    final pendingGloss = <SentenceUnit>[];

    void flushGloss() {
      if (pendingGloss.isEmpty) return;
      parts.add(
        SentencePart(
          kind: SentencePartKind.gloss,
          urdu: pendingGloss.map((u) => u.urdu).join(' '),
          english: pendingGloss.map((u) => u.english).join(' '),
          containsApproximateRomanization: pendingGloss.any(
            (u) => u.type == SentenceUnitType.spelled,
          ),
        ),
      );
      pendingGloss.clear();
    }

    var index = 0;
    while (index < _units.length) {
      SentenceTemplate? match;
      for (final template in templates.templates) {
        if (template.matches(_units, index)) {
          match = template;
          break;
        }
      }
      if (match == null) {
        pendingGloss.add(_units[index]);
        index++;
        continue;
      }
      flushGloss();
      final slotUnits = _units.sublist(index, index + match.pattern.length);
      final spelledIndex = match.pattern.indexOf('spelled');
      final spelled = spelledIndex >= 0 ? slotUnits[spelledIndex] : null;
      parts.add(
        SentencePart(
          kind: SentencePartKind.generated,
          urdu: spelled == null ? match.urdu : match.urdu.replaceAll('{spelled}', spelled.urdu),
          english: spelled == null
              ? match.english
              : match.english.replaceAll('{spelled}', spelled.english),
          templateId: match.id,
          reviewStatus: match.reviewStatus,
          containsApproximateRomanization: spelled != null,
        ),
      );
      index += match.pattern.length;
    }
    flushGloss();
    return SentenceOutput(parts);
  }
}

/// Urdu display form of a model label: Arabic yeh/kaf become the Urdu letters.
/// (The dataset label for "what" is written with Arabic ي.)
String normalizeUrduDisplay(String text) =>
    text.replaceAll('ي', 'ی').replaceAll('ك', 'ک');

const Map<String, String> _romanization = {
  'ء': "'",
  'ا': 'a',
  'آ': 'aa',
  'ب': 'b',
  'پ': 'p',
  'ت': 't',
  'ٹ': 't',
  'ث': 's',
  'ج': 'j',
  'چ': 'ch',
  'ح': 'h',
  'خ': 'kh',
  'د': 'd',
  'ڈ': 'd',
  'ذ': 'z',
  'ر': 'r',
  'ڑ': 'r',
  'ز': 'z',
  'ژ': 'zh',
  'س': 's',
  'ش': 'sh',
  'ص': 's',
  'ض': 'z',
  'ط': 't',
  'ظ': 'z',
  'ع': 'a', // as in names: علی -> Aly (Ali), سعد -> Sad (Saad)
  'غ': 'gh',
  'ف': 'f',
  'ق': 'q',
  'ک': 'k',
  'گ': 'g',
  'ل': 'l',
  'م': 'm',
  'ن': 'n',
  'و': 'w',
  'ہ': 'h',
  'ی': 'y',
  'ے': 'e',
};

/// Letter-by-letter romanization of a fingerspelled Urdu word. Urdu spelling
/// usually omits short vowels, so the result is approximate (احمد -> "Ahmd").
String romanizeSpelling(Iterable<String> letters) {
  final text = letters
      .map((letter) => _romanization[normalizeUrduDisplay(letter)] ?? '?')
      .join();
  if (text.isEmpty) return text;
  return text[0].toUpperCase() + text.substring(1);
}
