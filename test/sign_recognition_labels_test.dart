import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/features/sign_recognition/sign_screens.dart';

void main() {
  testWidgets('supported sign library uses the trained word label mapping', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SupportedSignsLibraryScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('میرا'), findsOneWidget);
    expect(find.text('my'), findsOneWidget);
    expect(find.text('Help'), findsNothing);
  });
}
