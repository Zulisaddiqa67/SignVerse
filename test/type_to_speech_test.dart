import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/features/communication/communication_screens.dart';
import 'package:signverse/features/communication/two_way_communication_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<MethodCall> mockTtsChannel() {
    final calls = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return 1;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    return calls;
  }

  testWidgets('Type to Speech Speak reads the entered message', (tester) async {
    final calls = mockTtsChannel();
    const message = 'Please call my family.';
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const TypeToSpeechScreen(),
        ),
        GoRoute(
          path: RouteNames.typeToSpeechResult,
          builder: (context, state) =>
              TypeToSpeechResultScreen(message: state.extra as String? ?? ''),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.enterText(find.byType(TextField), message);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Speak'));
    await tester.pumpAndSettle();

    expect(
      calls.any((call) => call.method == 'speak' && call.arguments == message),
      isTrue,
    );
    expect(find.text(message), findsOneWidget);
    expect(find.text('Message was not spoken.'), findsNothing);
  });

  testWidgets('Two-Way Communication still speaks the entered message', (
    tester,
  ) async {
    final calls = mockTtsChannel();
    const message = 'I need water.';

    await tester.pumpWidget(
      const MaterialApp(home: TwoWayCommunicationScreen()),
    );
    await tester.enterText(find.byType(TextField), message);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Playback'));
    await tester.pumpAndSettle();

    expect(
      calls.any((call) => call.method == 'speak' && call.arguments == message),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });
}
