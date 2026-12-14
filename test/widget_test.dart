import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signverse/app.dart';
import 'package:signverse/features/onboarding/onboarding_screens.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/auth_service.dart';
import 'package:signverse/services/preferences_service.dart';

void main() {
  testWidgets('SignVerse splash screen loads', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: SignVerseApp(authService: _TestAuthService()),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('profile selection fits a small viewport and stays scrollable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final appState = AppState(
      PreferencesService(),
      authService: _TestAuthService(),
    );
    addTearDown(appState.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: appState,
        child: const MaterialApp(home: ProfileSelectionScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('Deaf'), findsOneWidget);
    expect(find.text('Non-speaking'), findsOneWidget);
    expect(find.text('Deaf & non-Speaking'), findsOneWidget);
    expect(find.text('Hearing / Normal'), findsOneWidget);
    await tester.ensureVisible(find.text('Continue'));
    expect(find.text('Continue'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}

class _TestAuthService extends AuthService {
  @override
  User? get currentUser => null;

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();
}
