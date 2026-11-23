import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/core/routing/app_router.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/auth_service.dart';
import 'package:signverse/services/preferences_service.dart';

void main() {
  test('remembered email is saved and can be cleared', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = PreferencesService();

    await preferences.setRememberedEmail(' user@example.com ');
    expect(await preferences.getRememberedEmail(), 'user@example.com');

    await preferences.setRememberedEmail(null);
    expect(await preferences.getRememberedEmail(), isNull);
  });

  testWidgets('logged-out users are redirected from protected routes', (
    tester,
  ) async {
    final appState = await _createAppState();
    final router = createAppRouter(appState);
    addTearDown(() {
      router.dispose();
      appState.dispose();
    });

    await _pumpRouter(tester, appState, router);
    router.go(RouteNames.home);
    await _pumpRouteChange(tester);

    expect(find.text('Welcome to SignVerse'), findsOneWidget);
    await _cleanup(tester);
  });

  testWidgets(
    'authenticated users without onboarding go to profile selection',
    (tester) async {
      final appState = await _createAppState();
      appState.loggedIn = true;
      appState.emailVerificationChecked = true;
      appState.emailVerified = true;
      final router = createAppRouter(appState);
      addTearDown(() {
        router.dispose();
        appState.dispose();
      });

      await _pumpRouter(tester, appState, router);
      router.go(RouteNames.home);
      await _pumpRouteChange(tester);

      expect(find.text('How do you prefer to communicate?'), findsOneWidget);
      await _cleanup(tester);
    },
  );

  testWidgets('unverified users are redirected to email verification', (
    tester,
  ) async {
    final appState = await _createAppState();
    appState.loggedIn = true;
    appState.emailVerificationChecked = true;
    appState.emailVerified = false;
    appState.userEmail = 'pending@example.com';
    final router = createAppRouter(appState);
    addTearDown(() {
      router.dispose();
      appState.dispose();
    });

    await _pumpRouter(tester, appState, router);
    router.go(RouteNames.home);
    await _pumpRouteChange(tester);

    expect(
      find.text(
        'Please verify your email address to activate your SIGNVERSE account.',
      ),
      findsOneWidget,
    );
    await _cleanup(tester);
  });

  testWidgets('verification screen waits for the sign-in check to finish', (
    tester,
  ) async {
    final appState = await _createAppState();
    appState.loggedIn = true;
    appState.onboardingComplete = true;
    final router = createAppRouter(appState);
    addTearDown(() {
      router.dispose();
      appState.dispose();
    });

    await _pumpRouter(tester, appState, router);
    router.go(RouteNames.login);
    await _pumpRouteChange(tester);

    expect(router.routeInformationProvider.value.uri.path, RouteNames.login);
    expect(
      find.text(
        'Please verify your email address to activate your SIGNVERSE account.',
      ),
      findsNothing,
    );

    appState.emailVerificationChecked = true;
    appState.emailVerified = true;
    appState.notifyListeners();
    await _pumpRouteChange(tester);

    expect(router.routeInformationProvider.value.uri.path, RouteNames.home);
    await _cleanup(tester);
  });

  testWidgets('authenticated users who completed onboarding can open home', (
    tester,
  ) async {
    final appState = await _createAppState();
    appState.loggedIn = true;
    appState.emailVerificationChecked = true;
    appState.emailVerified = true;
    appState.onboardingComplete = true;
    final router = createAppRouter(appState);
    addTearDown(() {
      router.dispose();
      appState.dispose();
    });

    await _pumpRouter(tester, appState, router);
    router.go(RouteNames.login);
    await _pumpRouteChange(tester);

    expect(find.text('Speak with SIGNVERSE'), findsOneWidget);
    await _cleanup(tester);
  });
}

Future<AppState> _createAppState() async {
  SharedPreferences.setMockInitialValues({});
  final appState = AppState(
    PreferencesService(),
    authService: _TestAuthService(),
  );
  await appState.initialize();
  return appState;
}

Future<void> _pumpRouter(
  WidgetTester tester,
  AppState appState,
  GoRouter router,
) async {
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: appState,
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pump();
}

Future<void> _pumpRouteChange(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _cleanup(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}

class _TestAuthService extends AuthService {
  @override
  User? get currentUser => null;

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();
}
