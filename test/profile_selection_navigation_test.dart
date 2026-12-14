import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/features/onboarding/onboarding_screens.dart';
import 'package:signverse/models/communication_profile.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/preferences_service.dart';

class _ProfileSelectionAppState extends AppState {
  _ProfileSelectionAppState() : super(PreferencesService());

  @override
  Future<void> updateProfile(CommunicationProfile selected) async {
    profile = selected;
    featureConfig = UserFeatureConfig.forProfile(selected);
    onboardingComplete = true;
    notifyListeners();
  }

  @override
  Future<void> completeOnboarding(CommunicationProfile selected) async {
    await updateProfile(selected);
  }
}

void main() {
  testWidgets(
    'existing profile selection falls back to Home when there is no route to pop',
    (tester) async {
      final appState = _ProfileSelectionAppState()
        ..onboardingComplete = true
        ..profile = CommunicationProfile.hearing
        ..featureConfig = UserFeatureConfig.forProfile(
          CommunicationProfile.hearing,
        );
      final router = GoRouter(
        initialLocation: RouteNames.profileSelection,
        routes: [
          GoRoute(
            path: RouteNames.profileSelection,
            builder: (_, _) => const ProfileSelectionScreen(),
          ),
          GoRoute(
            path: RouteNames.home,
            builder: (_, _) => const Scaffold(body: Text('Home dashboard')),
          ),
          GoRoute(
            path: RouteNames.permissionsIntro,
            builder: (_, _) => const Scaffold(body: Text('Permissions setup')),
          ),
        ],
      );
      addTearDown(router.dispose);
      addTearDown(appState.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump(const Duration(seconds: 1));

      const categories = {
        CommunicationProfile.deaf: 'Deaf',
        CommunicationProfile.nonSpeaking: 'Non-speaking',
        CommunicationProfile.deafNonSpeaking: 'Deaf & non-Speaking',
        CommunicationProfile.hearing: 'Hearing / Normal',
      };

      for (final entry in categories.entries) {
        router.go(RouteNames.profileSelection);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.ensureVisible(find.text(entry.value));
        await tester.tap(find.text(entry.value));
        await tester.ensureVisible(find.text('Continue'));
        await tester.tap(find.text('Continue'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));

        expect(router.routeInformationProvider.value.uri.path, RouteNames.home);
        expect(appState.profile, entry.key);
        expect(find.text('Home dashboard'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
