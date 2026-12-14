import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/app_scaffold.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/signverse_bottom_nav.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  int _indexForLocation(String location, AppState appState) {
    final items = SignVerseBottomNav.itemsFor(
      appState.profile,
      appState.featureConfig,
    );
    if (location.startsWith(RouteNames.communicationSession)) {
      final index = items.indexWhere(
        (item) => item.route == RouteNames.communicationSession,
      );
      return index < 0 ? 0 : index;
    }
    for (var index = 0; index < items.length; index++) {
      if (location.startsWith(items[index].route)) {
        return index;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final location = GoRouterState.of(context).uri.toString();
    return AppScaffold(
      showBottomNav: true,
      bottomNavIndex: _indexForLocation(location, appState),
      body: child,
    );
  }
}
