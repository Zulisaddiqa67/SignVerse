import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/app_colors.dart';
import 'robot_mascot.dart';

class SignVerseLogo extends StatelessWidget {
  const SignVerseLogo({super.key, this.compact = true, this.animate = true});

  final bool compact;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    if (!compact) {
      Widget column = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const RobotMascot(
            size: 220,
            mood: RobotMood.waving,
            accentColor: AppColors.primaryLavender,
            animate: true,
            showAura: true,
          ),
          const SizedBox(height: 8),
          RichText(
            text: TextSpan(
              style: Theme.of(context).textTheme.displaySmall
                  ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -2),
              children: const [
                TextSpan(
                  text: 'Sign',
                  style: TextStyle(color: AppColors.primaryLavender),
                ),
                TextSpan(
                  text: 'Verse',
                  style: TextStyle(color: AppColors.darkText),
                ),
              ],
            ),
          ),
        ],
      );

      if (animate) {
        column = column
            .animate()
            .fadeIn(duration: 500.ms)
            .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic);
      }
      return column;
    }

    final textStyle = Theme.of(context).textTheme.titleLarge
        ?.copyWith(fontWeight: FontWeight.w700, fontSize: 20);

    Widget row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 44,
          height: 44,
          child: RobotMascot(
            size: 44,
            mood: RobotMood.waving,
            animate: false,
            showAura: false,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: RichText(
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            text: TextSpan(
              style: textStyle,
              children: const [
                TextSpan(
                  text: 'Sign',
                  style: TextStyle(color: AppColors.primaryLavender),
                ),
                TextSpan(
                  text: 'Verse',
                  style: TextStyle(color: AppColors.darkText),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    if (animate) {
      row = row
          .animate()
          .fadeIn(duration: 450.ms)
          .slideX(begin: -0.06, end: 0, curve: Curves.easeOutCubic);
    }
    return row;
  }
}
