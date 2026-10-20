import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/app.dart';

void main() {
  testWidgets('SignVerse splash screen loads', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: SignVerseApp(),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}
