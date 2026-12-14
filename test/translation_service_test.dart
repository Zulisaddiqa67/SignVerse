import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/features/translation/translation_screens.dart';
import 'package:signverse/services/translation_history_service.dart';
import 'package:signverse/services/translation_service.dart';

http.Response _success(String translatedText) => http.Response.bytes(
  utf8.encode(
    jsonEncode({
      'responseStatus': 200,
      'responseData': {'translatedText': translatedText},
    }),
  ),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('translates English to Urdu and encodes the request query', () async {
    late Uri requestUri;
    final service = TranslationService(
      client: MockClient((request) async {
        requestUri = request.url;
        return _success('ہیلو');
      }),
    );

    final result = await service.translate(
      text: 'Hello & welcome',
      sourceLanguage: 'en',
      targetLanguage: 'ur',
    );

    expect(result, 'ہیلو');
    expect(requestUri.scheme, 'https');
    expect(requestUri.queryParameters['q'], 'Hello & welcome');
    expect(requestUri.queryParameters['langpair'], 'en|ur');
    service.close();
  });

  test('translates Urdu to English', () async {
    final service = TranslationService(
      client: MockClient((_) async => _success('How are you?')),
    );

    expect(
      await service.translate(
        text: 'آپ کیسے ہیں؟',
        sourceLanguage: 'ur',
        targetLanguage: 'en',
      ),
      'How are you?',
    );
    service.close();
  });

  test('rejects empty and over-limit UTF-8 input without a request', () async {
    var requests = 0;
    final service = TranslationService(
      client: MockClient((_) async {
        requests++;
        return _success('translated');
      }),
    );

    await expectLater(
      service.translate(text: '  ', sourceLanguage: 'en', targetLanguage: 'ur'),
      throwsA(isA<TranslationException>()),
    );
    await expectLater(
      service.translate(
        text: 'ا' * 251,
        sourceLanguage: 'ur',
        targetLanguage: 'en',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('500-byte'),
        ),
      ),
    );
    await expectLater(
      service.translate(
        text: 'Hello',
        sourceLanguage: 'en',
        targetLanguage: 'es',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('English ↔ Urdu'),
        ),
      ),
    );
    expect(requests, 0);
    service.close();
  });

  test('reports API quota, HTTP server and connectivity errors', () async {
    final quotaService = TranslationService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'responseStatus': 403,
            'quotaFinished': true,
            'responseDetails':
                'You used all available free translations for today.',
          }),
          200,
        ),
      ),
    );
    await expectLater(
      quotaService.translate(
        text: 'Hello',
        sourceLanguage: 'en',
        targetLanguage: 'ur',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('limit'),
        ),
      ),
    );
    quotaService.close();

    final serverErrorService = TranslationService(
      client: MockClient((_) async => http.Response('', 503)),
    );
    await expectLater(
      serverErrorService.translate(
        text: 'Hello',
        sourceLanguage: 'en',
        targetLanguage: 'ur',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('temporarily unavailable'),
        ),
      ),
    );
    serverErrorService.close();

    final apiServerErrorService = TranslationService(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'responseStatus': 500,
            'responseDetails': 'Temporary server error',
          }),
          200,
        ),
      ),
    );
    await expectLater(
      apiServerErrorService.translate(
        text: 'Hello',
        sourceLanguage: 'en',
        targetLanguage: 'ur',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('temporarily unavailable'),
        ),
      ),
    );
    apiServerErrorService.close();

    final offlineService = TranslationService(
      client: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      offlineService.translate(
        text: 'Hello',
        sourceLanguage: 'en',
        targetLanguage: 'ur',
      ),
      throwsA(
        isA<TranslationException>().having(
          (error) => error.message,
          'message',
          contains('internet connection'),
        ),
      ),
    );
    offlineService.close();
  });

  test('history persists entries and supports individual deletion', () async {
    SharedPreferences.setMockInitialValues({});
    final history = TranslationHistoryService();
    final entry = TranslationHistoryEntry(
      id: 'translation-1',
      originalText: 'Hello',
      translatedText: 'ہیلو',
      sourceLanguage: 'English',
      targetLanguage: 'Urdu',
      translatedAt: DateTime.utc(2026, 12, 4),
    );

    await history.save(entry);
    final reloaded = await TranslationHistoryService().getEntries();

    expect(reloaded.single.toJson(), entry.toJson());
    await history.delete(entry.id);
    expect(await history.getEntries(), isEmpty);
  });

  testWidgets('shows validation, loading, then the real translated result', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final responseCompleter = Completer<http.Response>();
    final service = TranslationService(
      client: MockClient((_) => responseCompleter.future),
    );
    final history = TranslationHistoryService();
    final router = GoRouter(
      initialLocation: RouteNames.translationHome,
      routes: [
        GoRoute(
          path: RouteNames.translationHome,
          builder: (_, _) => TranslationHomeScreen(
            translationService: service,
            historyService: history,
          ),
        ),
        GoRoute(
          path: RouteNames.translationResults,
          builder: (_, state) => TranslationResultsScreen(
            entry: state.extra! as TranslationHistoryEntry,
          ),
        ),
        GoRoute(
          path: RouteNames.languageSelection,
          builder: (_, _) => const LanguageSelectionScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Translate'));
    await tester.pump();
    expect(find.text('Enter text to translate.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.text('Translate'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    responseCompleter.complete(_success('ہیلو'));
    await tester.pumpAndSettle();
    expect(find.text('Translation (Urdu)'), findsOneWidget);
    expect(find.text('ہیلو'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(await history.getEntries(), hasLength(1));
    service.close();
  });

  testWidgets('ends loading after API failure and permits retry', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var requestCount = 0;
    final service = TranslationService(
      client: MockClient((_) async {
        requestCount++;
        if (requestCount == 1) return http.Response('', 503);
        return _success('ہیلو');
      }),
    );
    final router = GoRouter(
      initialLocation: RouteNames.translationHome,
      routes: [
        GoRoute(
          path: RouteNames.translationHome,
          builder: (_, _) => TranslationHomeScreen(
            translationService: service,
            historyService: TranslationHistoryService(),
          ),
        ),
        GoRoute(
          path: RouteNames.translationResults,
          builder: (_, state) => TranslationResultsScreen(
            entry: state.extra! as TranslationHistoryEntry,
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.enterText(find.byType(TextField), 'Hello');
    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The translation service is temporarily unavailable. Please try again later.',
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNotNull,
    );

    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    expect(find.text('Translation (Urdu)'), findsOneWidget);
    expect(requestCount, 2);
    service.close();
  });
}
