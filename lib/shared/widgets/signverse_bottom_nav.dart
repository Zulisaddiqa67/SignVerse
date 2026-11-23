import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';

class SignVerseBottomNav extends StatelessWidget {
  const SignVerseBottomNav({super.key, required this.currentIndex});

  final int currentIndex;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home', RouteNames.home),
    (
      Icons.chat_bubble_outline,
      Icons.chat_bubble_rounded,
      'Chat',
      RouteNames.chat,
    ),
    (
      Icons.format_quote_outlined,
      Icons.format_quote_rounded,
      'Phrases',
      RouteNames.phrases,
    ),
    (
      Icons.notifications_outlined,
      Icons.notifications_rounded,
      'Alerts',
      RouteNames.alerts,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: SizedBox(
        width: double.infinity,
        height: 68,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: AppColors.white.withValues(alpha: 0.9),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryLavender.withValues(alpha: 0.2),
                        blurRadius: 28,
                        offset: const Offset(0, 10),
                      ),
                      BoxShadow(
                        color: AppColors.blushPink.withValues(alpha: 0.08),
                        blurRadius: 18,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _buildItem(context, 0),
                      _buildItem(context, 1),
                      const Expanded(child: SizedBox()),
                      _buildItem(context, 2),
                      _buildItem(context, 3),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: -9,
              child: _SosNavButton(
                onTap: () => context.push(RouteNames.sosConfirmation),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItem(BuildContext context, int itemIndex) {
    final item = _items[itemIndex];
    final selected =
        currentIndex == itemIndex ||
        (itemIndex == 2 && currentIndex == 3) ||
        (itemIndex == 3 && currentIndex == 4);
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: item.$3,
        child: InkWell(
          onTap: () => context.go(item.$4),
          borderRadius: BorderRadius.circular(20),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppColors.softPurple.withValues(alpha: 0.38),
                        AppColors.primaryLavender.withValues(alpha: 0.16),
                      ],
                    )
                  : null,
              borderRadius: BorderRadius.circular(20),
              border: selected
                  ? Border.all(
                      color: AppColors.primaryLavender.withValues(alpha: 0.26),
                    )
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  selected ? item.$2 : item.$1,
                  color: selected
                      ? AppColors.deepPurple
                      : AppColors.secondaryText,
                  size: 22,
                ),
                const SizedBox(height: 2),
                Text(
                  item.$3,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? AppColors.deepPurple
                        : AppColors.secondaryText,
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SosNavButton extends StatelessWidget {
  const _SosNavButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'SOS emergency assistance',
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.emergency.withValues(alpha: 0.32),
              blurRadius: 18,
              spreadRadius: 1,
              offset: const Offset(0, 5),
            ),
            BoxShadow(
              color: AppColors.white.withValues(alpha: 0.95),
              blurRadius: 4,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Ink(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFFF647C), Color(0xFFE83F5B)],
                ),
              ),
              child: const Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.emergency_rounded,
                    color: AppColors.white,
                    size: 23,
                  ),
                  SizedBox(height: 1),
                  Text(
                    'SOS',
                    style: TextStyle(
                      color: AppColors.white,
                      fontSize: 10,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
