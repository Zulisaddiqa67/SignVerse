import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:signverse/features/profile/profile_screens.dart';
import 'package:signverse/models/communication_profile.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/preferences_service.dart';

class _FakeAppState extends AppState {
  _FakeAppState() : super(PreferencesService());

  @override
  Future<void> updateUserProfile({
    required String name,
    required CommunicationProfile selected,
  }) async {
    userName = name.trim();
    profile = selected;
    featureConfig = UserFeatureConfig.forProfile(selected);
    notifyListeners();
  }
}

void main() {
  testWidgets('Edit Profile saves the name and any communication category', (
    tester,
  ) async {
    final appState = _FakeAppState()
      ..userName = 'Sam'
      ..profile = CommunicationProfile.hearing
      ..featureConfig = UserFeatureConfig.forProfile(
        CommunicationProfile.hearing,
      );
    final router = GoRouter(
      initialLocation: '/profile/edit',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (context, state) => const ProfileDetailsScreen(),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (context, state) => const EditProfileScreen(),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: appState,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Sam Example');
    await tester.tap(
      find.byType(DropdownButtonFormField<CommunicationProfile>),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deaf').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();

    expect(appState.userName, 'Sam Example');
    expect(appState.profile, CommunicationProfile.deaf);
    expect(find.text('Sam Example'), findsOneWidget);
    expect(find.text('Deaf'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    appState.dispose();
  });
}
