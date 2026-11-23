import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';

class CategoryChip extends StatelessWidget {
  const CategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.index = 0,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Padding(
          padding: const EdgeInsets.only(right: 10),
          child: AnimatedScale(
            scale: selected ? 1.03 : 1,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            child: Material(
              elevation: selected ? 4 : 0,
              shadowColor: AppColors.primaryLavender.withValues(alpha: 0.28),
              color: selected
                  ? AppColors.deepPurple
                  : AppColors.white.withValues(alpha: 0.90),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(
                  color: selected
                      ? AppColors.primaryLavender
                      : AppColors.cardBorder,
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(22),
                splashColor: AppColors.primaryLavender.withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 18,
                          color: selected
                              ? AppColors.white
                              : AppColors.primaryLavender,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: selected
                              ? AppColors.white
                              : AppColors.deepPurple,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        )
        .animate(delay: (40 * index).ms)
        .fadeIn(duration: 350.ms)
        .slideX(begin: 0.15, end: 0, curve: Curves.easeOutCubic);
  }
}
