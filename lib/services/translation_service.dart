import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class TranslationException implements Exception {
  const TranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TranslationService {
  TranslationService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const int maxInputBytes = 500;
  static const _timeout = Duration(seconds: 15);

  final http.Client _client;
  final bool _ownsClient;

  Future<String> translate({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    if (text.trim().isEmpty) {
      throw const TranslationException('Enter text to translate.');
    }
    if (utf8.encode(text).length > maxInputBytes) {
      throw const TranslationException(
        'Text exceeds MyMemory’s 500-byte input limit. Shorten it and try again.',
      );
    }
    if (!const {'en|ur', 'ur|en'}.contains('$sourceLanguage|$targetLanguage')) {
      throw const TranslationException(
        'Only English ↔ Urdu translation is currently supported.',
      );
    }

    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': '$sourceLanguage|$targetLanguage',
    });

    late final http.Response response;
    try {
      response = await _client.get(uri).timeout(_timeout);
    } on TimeoutException {
      throw const TranslationException(
        'Translation timed out. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const TranslationException(
        'Could not connect to the translation service. Check your internet connection.',
      );
    }

    if (response.statusCode == 429) {
      throw const TranslationException(
        'The translation service limit has been reached. Please try again later.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode >= 500) {
        throw const TranslationException(
          'The translation service is temporarily unavailable. Please try again later.',
        );
      }
      throw TranslationException(
        'The translation service returned an HTTP error (${response.statusCode}).',
      );
    }

    late final dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const TranslationException(
        'The translation service returned an invalid response.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const TranslationException(
        'The translation service returned an invalid response.',
      );
    }

    final apiStatus = decoded['responseStatus'];
    final apiStatusCode = switch (apiStatus) {
      int status => status,
      String status => int.tryParse(status),
      _ => null,
    };
    if (apiStatusCode != 200) {
      final details = decoded['responseDetails']?.toString() ?? '';
      final normalizedDetails = details.toLowerCase();
      if (decoded['quotaFinished'] == true ||
          apiStatusCode == 429 ||
          normalizedDetails.contains('quota') ||
          normalizedDetails.contains('limit') ||
          normalizedDetails.contains('available free translations')) {
        throw const TranslationException(
          'The translation service limit has been reached. Please try again later.',
        );
      }
      if (apiStatusCode != null && apiStatusCode >= 500) {
        throw const TranslationException(
          'The translation service is temporarily unavailable. Please try again later.',
        );
      }
      if (apiStatusCode == 403) {
        throw const TranslationException(
          'The translation service rejected this language pair or request.',
        );
      }
      throw TranslationException(
        details.isEmpty
            ? 'The translation service could not translate this text.'
            : 'Translation failed: $details',
      );
    }

    final responseData = decoded['responseData'];
    final translatedText = responseData is Map<String, dynamic>
        ? responseData['translatedText']
        : null;
    if (translatedText is! String || translatedText.trim().isEmpty) {
      throw const TranslationException(
        'The translation service returned no translated text.',
      );
    }
    if (translatedText.trim() == text.trim()) {
      throw const TranslationException(
        'The service did not provide a translated result. Please try again.',
      );
    }
    return translatedText;
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
