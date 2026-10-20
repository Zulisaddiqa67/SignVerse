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
      color: highlight ? AppColors.paleBlue : AppColors.white.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: highlight ? AppColors.primaryBlue.withValues(alpha: 0.3) : AppColors.cardBorder),
      ),
      elevation: 0,
      shadowColor: AppColors.darkNavy.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, color: highlight ? AppColors.primaryBlue : AppColors.darkNavy, size: 22),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
