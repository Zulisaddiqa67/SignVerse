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
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.primaryLavender, AppColors.deepPurple],
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppColors.deepPurple,
                  letterSpacing: 1.0,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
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
    if (normalizedTitle.contains('location')) {
      return Icons.location_on_outlined;
    }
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
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.softPurple.withValues(alpha: 0.28),
                AppColors.primaryLavender.withValues(alpha: 0.14),
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primaryLavender.withValues(alpha: 0.20),
            ),
          ),
          child: Icon(_leadingIcon, color: AppColors.deepPurple, size: 20),
        );

    return Material(
      color: Colors.white.withValues(alpha: 0.68),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: AppColors.primaryLavender.withValues(alpha: 0.14),
        ),
      ),
      child: ListTile(
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: leadingWidget,
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.darkText,
          ),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle!,
                style: const TextStyle(color: AppColors.secondaryText),
              )
            : null,
        trailing: trailing ??
            Icon(icon, color: AppColors.primaryLavender, size: 20),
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
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        AppColors.softPurple,
                        AppColors.primaryLavender,
                      ],
                    ),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryLavender.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(icon, size: 18, color: AppColors.white),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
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
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.softPurple.withValues(alpha: 0.14),
            AppColors.accentBlue.withValues(alpha: 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primaryLavender.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AppColors.deepPurple),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: AppColors.darkText),
            ),
          ),
        ],
      ),
    );
  }
}
