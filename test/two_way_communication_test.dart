import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/communication/two_way_communication_screen.dart';
import 'package:signverse/services/text_to_speech_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TTS language detection supports English and Urdu script', () {
    final service = TextToSpeechService();
    expect(service.requestedLanguageForText('Hello from SignVerse'), 'English');
    expect(service.requestedLanguageForText('سلام، کیسے ہیں؟'), 'Urdu');
  });

  test('English playback does not require voices to be enumerated', () async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('flutter_tts');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'getVoices') return <Map<String, String>>[];
          return 1;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );

    final service = TextToSpeechService();
    await service.initialize();
    await service.speak('Exact message from the text field.');

    expect(
      calls.any(
        (call) =>
            call.method == 'speak' &&
            call.arguments == 'Exact message from the text field.',
      ),
      isTrue,
    );
    expect(calls.any((call) => call.method == 'getVoices'), isFalse);
    expect(
      calls.any(
        (call) => call.method == 'setLanguage' && call.arguments == 'en-US',
      ),
      isTrue,
    );

    await service.dispose();
  });

  testWidgets('communication modes expose real input and honest placeholders', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: TwoWayCommunicationScreen()),
    );
    expect(find.text('Use microphone'), findsOneWidget);
    expect(find.text('Convert'), findsOneWidget);
    expect(find.text('3D sign avatar coming soon'), findsOneWidget);

    await tester.ensureVisible(find.text('Sign to Text / Speech'));
    await tester.tap(find.text('Sign to Text / Speech'));
    await tester.pump();

    expect(find.text('Start recognition'), findsOneWidget);
    expect(find.text('Stop recognition'), findsOneWidget);
    expect(find.text('Play speech'), findsOneWidget);
    expect(
      find.textContaining('No camera frames are processed'),
      findsOneWidget,
    );
    expect(find.text('Thank you'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
