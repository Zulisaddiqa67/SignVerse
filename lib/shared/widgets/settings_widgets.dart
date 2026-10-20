import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'robot_mascot.dart';

class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: AppColors.secondaryText,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.chevron_right,
    this.leading,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  IconData get _leadingIcon {
    final normalizedTitle = title.toLowerCase();
    if (normalizedTitle.contains('profile') ||
        normalizedTitle.contains('name')) {
      return Icons.person_outline_rounded;
    }
    if (normalizedTitle.contains('accessibility') ||
        normalizedTitle.contains('text size')) {
      return Icons.accessibility_new_rounded;
    }
    if (normalizedTitle.contains('communication') ||
        normalizedTitle.contains('phrase')) {
      return Icons.forum_outlined;
    }
    if (normalizedTitle.contains('notification') ||
        normalizedTitle.contains('alert')) {
      return Icons.notifications_active_outlined;
    }
    if (normalizedTitle.contains('language') ||
        normalizedTitle.contains('translation')) {
      return Icons.translate_rounded;
    }
    if (normalizedTitle.contains('privacy') ||
        normalizedTitle.contains('permission')) {
      return Icons.shield_outlined;
    }
    if (normalizedTitle.contains('watch') ||
        normalizedTitle.contains('haptic')) {
      return Icons.watch_outlined;
    }
    if (normalizedTitle.contains('emergency') ||
        normalizedTitle.contains('contact')) {
      return Icons.emergency_outlined;
    }
    if (normalizedTitle.contains('help') ||
        normalizedTitle.contains('support')) {
      return Icons.help_outline_rounded;
    }
    if (normalizedTitle.contains('logout') ||
        normalizedTitle.contains('log out')) {
      return Icons.logout_rounded;
    }
    if (normalizedTitle.contains('camera')) return Icons.camera_alt_outlined;
    if (normalizedTitle.contains('location')) return Icons.location_on_outlined;
    if (normalizedTitle.contains('contrast')) return Icons.contrast_rounded;
    if (normalizedTitle.contains('saved') ||
        normalizedTitle.contains('favorite')) {
      return Icons.favorite_border_rounded;
    }
    return Icons.smart_toy_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final leadingWidget =
        leading ??
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primaryBlue.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(_leadingIcon, color: AppColors.primaryBlue, size: 20),
        );

    return Material(
      color: Colors.white.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: 0.12)),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: leadingWidget,
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.darkNavy,
          ),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle!,
                style: const TextStyle(color: AppColors.secondaryText),
              )
            : null,
        trailing: trailing ?? Icon(icon, color: AppColors.primaryBlue),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                const RobotMascot(
                  size: 112,
                  mood: RobotMood.listening,
                  animate: false,
                  showAura: false,
                ),
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: AppColors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 20, color: AppColors.primaryBlue),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    );
  }
}

class IntegrationNotice extends StatelessWidget {
  const IntegrationNotice({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paleBlue,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: AppColors.primaryBlue),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppColors.darkNavy),
            ),
          ),
        ],
      ),
    );
  }
}
