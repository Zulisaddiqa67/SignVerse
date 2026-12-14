import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class TranslationHistoryEntry {
  const TranslationHistoryEntry({
    required this.id,
    required this.originalText,
    required this.translatedText,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.translatedAt,
  });

  final String id;
  final String originalText;
  final String translatedText;
  final String sourceLanguage;
  final String targetLanguage;
  final DateTime translatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'originalText': originalText,
    'translatedText': translatedText,
    'sourceLanguage': sourceLanguage,
    'targetLanguage': targetLanguage,
    'translatedAt': translatedAt.toIso8601String(),
  };

  factory TranslationHistoryEntry.fromJson(Map<String, dynamic> json) {
    return TranslationHistoryEntry(
      id: json['id'] as String,
      originalText: json['originalText'] as String,
      translatedText: json['translatedText'] as String,
      sourceLanguage: json['sourceLanguage'] as String,
      targetLanguage: json['targetLanguage'] as String,
      translatedAt: DateTime.parse(json['translatedAt'] as String),
    );
  }
}

class TranslationHistoryService {
  static const _historyKey = 'translation_history';

  Future<List<TranslationHistoryEntry>> getEntries() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_historyKey);
    if (raw == null || raw.isEmpty) return [];

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      throw const FormatException('Saved translation history is invalid.');
    }
    return decoded
        .map(
          (entry) => TranslationHistoryEntry.fromJson(
            Map<String, dynamic>.from(entry as Map),
          ),
        )
        .toList();
  }

  Future<void> save(TranslationHistoryEntry entry) async {
    final entries = await getEntries();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _historyKey,
      jsonEncode([entry.toJson(), ...entries.map((item) => item.toJson())]),
    );
  }

  Future<void> delete(String id) async {
    final entries = await getEntries();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _historyKey,
      jsonEncode(
        entries
            .where((entry) => entry.id != id)
            .map((entry) => entry.toJson())
            .toList(),
      ),
    );
  }
}
