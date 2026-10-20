import 'package:flutter/material.dart';

import 'animated_background.dart';
import 'signverse_bottom_nav.dart';

class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.bottomNavIndex,
    this.showBottomNav = false,
    this.appBar,
  });

  final Widget body;
  final int? bottomNavIndex;
  final bool showBottomNav;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    return AnimatedBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
        bottomNavigationBar: showBottomNav && bottomNavIndex != null
            ? SignVerseBottomNav(currentIndex: bottomNavIndex!)
            : null,
      ),
    );
  }
}
