import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../shared/widgets/app_scaffold.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});

  final Widget child;

  int _indexForLocation(String location) {
    if (location.startsWith('/chat')) return 1;
    if (location.startsWith('/phrases')) return 2;
    if (location.startsWith('/alerts')) return 3;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    return AppScaffold(
      showBottomNav: true,
      bottomNavIndex: _indexForLocation(location),
      body: child,
    );
  }
}
