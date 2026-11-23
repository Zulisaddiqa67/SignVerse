import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';
import '../../models/communication_profile.dart';

class ProfileSelectionCard extends StatelessWidget {
  const ProfileSelectionCard({
    super.key,
    required this.profile,
    required this.selected,
    required this.onTap,
    this.index = 0,
  });

  final CommunicationProfile profile;
  final bool selected;
  final VoidCallback onTap;
  final int index;

  IconData get _icon => switch (profile) {
        CommunicationProfile.deaf => Icons.visibility_rounded,
        CommunicationProfile.nonSpeaking =>
          Icons.chat_bubble_outline_rounded,
        CommunicationProfile.deafNonSpeaking => Icons.front_hand_rounded,
        CommunicationProfile.hearing => Icons.hearing_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AnimatedScale(
            scale: selected ? 1.015 : 1,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutBack,
            child: Material(
              color: selected
                  ? AppColors.softPurple.withValues(alpha: 0.15)
                  : AppColors.white.withValues(alpha: 0.92),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(
                  color: selected
                      ? AppColors.primaryLavender
                      : AppColors.cardBorder,
                  width: selected ? 2 : 1,
                ),
              ),
              elevation: selected ? 4 : 0,
              shadowColor: AppColors.primaryLavender.withValues(alpha: 0.25),
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(24),
                splashColor: AppColors.primaryLavender.withValues(alpha: 0.1),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: selected
                                ? [
                                    AppColors.softPurple,
                                    AppColors.primaryLavender,
                                  ]
                                : [
                                    AppColors.softPurple.withValues(alpha: 0.3),
                                    AppColors.lightLavender,
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(
                          _icon,
                          color: selected
                              ? AppColors.white
                              : AppColors.deepPurple,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.label,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              profile.description,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.secondaryText),
                            ),
                          ],
                        ),
                      ),
                      if (selected)
                        const Icon(
                          Icons.check_circle_rounded,
                          color: AppColors.primaryLavender,
                          size: 28,
                        )
                      else
                        Icon(
                          Icons.circle_outlined,
                          color: AppColors.secondaryText.withValues(alpha: 0.5),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        )
        .animate(delay: (70 * index).ms)
        .fadeIn(duration: 400.ms)
        .slideX(begin: 0.08, end: 0, curve: Curves.easeOutCubic);
  }
}
