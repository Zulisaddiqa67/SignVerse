import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.highlight = false,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: highlight
          ? AppColors.softPurple.withValues(alpha: 0.22)
          : AppColors.white.withValues(alpha: 0.80),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: highlight
              ? AppColors.primaryLavender.withValues(alpha: 0.40)
              : AppColors.cardBorder,
          width: 1.2,
        ),
      ),
      elevation: 0,
      shadowColor: AppColors.primaryLavender.withValues(alpha: 0.12),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        splashColor: AppColors.primaryLavender.withValues(alpha: 0.1),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            icon,
            color: highlight ? AppColors.deepPurple : AppColors.darkText,
            size: 22,
          ),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
