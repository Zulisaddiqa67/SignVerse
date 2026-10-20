import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';

class SignVerseBottomNav extends StatelessWidget {
  const SignVerseBottomNav({super.key, required this.currentIndex});

  final int currentIndex;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home', RouteNames.home),
    (Icons.chat_bubble_outline, Icons.chat_bubble_rounded, 'Chat', RouteNames.chat),
    (Icons.format_quote_outlined, Icons.format_quote_rounded, 'Phrases', RouteNames.phrases),
    (Icons.notifications_outlined, Icons.notifications_rounded, 'Alerts', RouteNames.alerts),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: AppColors.cardBorder),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryBlue.withValues(alpha: 0.12),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: List.generate(_items.length, (index) {
            final item = _items[index];
            final selected = currentIndex == index;
            return Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                label: item.$3,
                child: InkWell(
                  onTap: () => context.go(item.$4),
                  borderRadius: BorderRadius.circular(22),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    decoration: BoxDecoration(
                      gradient: selected
                          ? const LinearGradient(
                              colors: [Color(0xFFEAF5FF), Color(0xFFD6EBFF)],
                            )
                          : null,
                      borderRadius: BorderRadius.circular(22),
                      border: selected ? Border.all(color: AppColors.primaryBlue.withValues(alpha: 0.2)) : null,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedScale(
                          scale: selected ? 1.12 : 1,
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutBack,
                          child: Icon(
                            selected ? item.$2 : item.$1,
                            color: selected ? AppColors.primaryBlue : AppColors.secondaryText,
                            size: 25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: Theme.of(context).textTheme.labelSmall!.copyWith(
                                color: selected ? AppColors.primaryBlue : AppColors.secondaryText,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                          child: Text(item.$3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    ).animate().fadeIn(duration: 500.ms).slideY(begin: 0.25, end: 0, curve: Curves.easeOutCubic);
  }
}
