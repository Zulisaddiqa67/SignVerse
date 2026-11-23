import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/features/emergency/emergency_screens.dart';
import 'package:signverse/features/home/home_screen.dart';
import 'package:signverse/features/alerts/alerts_screen.dart';
import 'package:signverse/features/chat/chat_screen.dart';
import 'package:signverse/features/quick_phrases/quick_phrases_screen.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/preferences_service.dart';
import 'package:signverse/shared/widgets/signverse_bottom_nav.dart';

void main() {
  testWidgets(
    'Home fits a compact Android screen without duplicate feature cards',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: AppState(PreferencesService()),
          child: const MaterialApp(home: Scaffold(body: HomeScreen())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.text('Speak with SIGNVERSE'), findsOneWidget);
      expect(find.text('Wearable Safety'), findsOneWidget);
      expect(find.text('Two-way Communication'), findsNothing);
      expect(find.text('Sign Recognition'), findsNothing);
      final homeLayoutException = tester.takeException();
      expect(homeLayoutException, isNull, reason: 'Compact Home layout');

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets('Chat, Phrases, and Alerts fit a compact Android screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ChatScreen())),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Two-way Communication'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Type to Speak'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Sign Recognition'), findsOneWidget);
    expect(find.text('3D Sign Avatar'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'Chat compact layout');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));

    await _expectCompactLayout(
      tester,
      'Phrases',
      ChangeNotifierProvider.value(
        value: AppState(PreferencesService()),
        child: const MaterialApp(home: Scaffold(body: QuickPhrasesScreen())),
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AlertsScreen())),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Safety Mode'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Notifications & History'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Emergency Alert Categories'), findsOneWidget);
    expect(find.text('Smartwatch Dashboard'), findsNothing);
    expect(tester.takeException(), isNull, reason: 'Alerts compact layout');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('main navigation includes five items and SOS can be cancelled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: RouteNames.home,
      routes: [
        GoRoute(
          path: RouteNames.home,
          builder: (context, state) => _tabPage('Home screen', 0),
        ),
        GoRoute(
          path: RouteNames.chat,
          builder: (context, state) => _tabPage('Chat screen', 1),
        ),
        GoRoute(
          path: RouteNames.phrases,
          builder: (context, state) => _tabPage('Phrases screen', 3),
        ),
        GoRoute(
          path: RouteNames.alerts,
          builder: (context, state) => _tabPage('Alerts screen', 4),
        ),
        GoRoute(
          path: RouteNames.sosConfirmation,
          builder: (context, state) => const EmergencyCenterScreen(),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
    expect(find.text('SOS'), findsOneWidget);
    expect(find.text('Phrases'), findsOneWidget);
    expect(find.text('Alerts'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Chat'));
    await tester.pumpAndSettle();
    expect(find.text('Chat screen'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'Chat tab layout');

    await tester.tap(find.text('Phrases'));
    await tester.pumpAndSettle();
    expect(find.text('Phrases screen'), findsOneWidget);

    await tester.tap(find.text('Alerts'));
    await tester.pumpAndSettle();
    expect(find.text('Alerts screen'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Home screen'), findsOneWidget);

    await tester.tap(find.text('SOS'));
    await tester.pumpAndSettle();
    expect(find.text('Emergency Center'), findsOneWidget);
    final emergencyLayoutException = tester.takeException();
    expect(emergencyLayoutException, isNull, reason: 'Emergency center layout');

    await tester.tap(find.text('Trigger SOS'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm SOS'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'SOS confirmation layout');

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Emergency Center'), findsOneWidget);
    expect(find.text('SOS Active'), findsNothing);
    expect(tester.takeException(), isNull, reason: 'Cancelled SOS layout');
  });
}

Widget _tabPage(String title, int selectedIndex) {
  return Scaffold(
    body: Center(child: Text(title)),
    bottomNavigationBar: SignVerseBottomNav(currentIndex: selectedIndex),
  );
}

Future<void> _expectCompactLayout(
  WidgetTester tester,
  String label,
  Widget app,
) async {
  await tester.pumpWidget(app);
  await tester.pump(const Duration(milliseconds: 700));
  expect(tester.takeException(), isNull, reason: '$label compact layout');
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 2));
}
