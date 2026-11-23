import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/feature_card.dart';
import '../../shared/widgets/page_heading.dart';
import '../../shared/widgets/settings_widgets.dart';
import '../../shared/widgets/signverse_logo.dart';

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    var i = 0;
    Duration d() => Duration(milliseconds: 100 + (i++ * 80));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 120),
        children: [
          const SignVerseLogo(),
          const SizedBox(height: 28),
          const PageHeading(
            title: 'Notifications & Alerts',
            subtitle:
                'Safety controls, emergency updates, and notification history.',
            leadingIcon: Icons.notifications_active_rounded,
          ),
          const SizedBox(height: 20),
          FeatureCard(
            title: 'Safety Mode',
            subtitle: 'Manage environmental safety monitoring',
            icon: Icons.shield_rounded,
            trailingIcon: Icons.radar_rounded,
            accentColor: AppColors.success,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.safetyMode),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Notifications & History',
            subtitle: 'Review calls, reminders, and recent alerts',
            icon: Icons.notifications_rounded,
            trailingIcon: Icons.inbox_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.notificationsCenter),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Emergency Activity',
            subtitle: 'View confirmed SOS events and emergency updates',
            icon: Icons.emergency_rounded,
            trailingIcon: Icons.history_rounded,
            accentColor: AppColors.emergency,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.emergencyHistory),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Emergency Alert Categories',
            subtitle: 'Explore hazard and environmental alert types',
            icon: Icons.warning_amber_rounded,
            trailingIcon: Icons.radar_rounded,
            accentColor: AppColors.warning,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.hazardDetection),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Notification Settings',
            subtitle: 'Customize call, reminder, and emergency alerts',
            icon: Icons.tune_rounded,
            trailingIcon: Icons.settings_suggest_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.alertPreferences),
          ),
          const SizedBox(height: 20),
          const EmptyStateView(
            title: 'No new alerts',
            message: 'When you receive calls, reminders, or safety notifications, they will appear here.',
            icon: Icons.notifications_off_rounded,
          ).animate().fadeIn(delay: 400.ms),
        ],
      ),
    );
  }
}
