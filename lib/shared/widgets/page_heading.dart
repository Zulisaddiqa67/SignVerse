import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
  });

  final String title;
  final String? subtitle;
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leadingIcon != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.softPurple.withValues(alpha: 0.30),
                          AppColors.primaryLavender.withValues(alpha: 0.15),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.primaryLavender.withValues(
                          alpha: 0.25,
                        ),
                      ),
                    ),
                    child: Icon(leadingIcon, color: AppColors.deepPurple),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: theme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkText,
                      fontSize: 24,
                      height: 1.15,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                style: theme.bodyLarge?.copyWith(
                  color: AppColors.secondaryText,
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ],
        )
        .animate()
        .fadeIn(duration: 450.ms, delay: 80.ms)
        .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic);
  }
}
