import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class SmartwatchDashboardScreen extends StatelessWidget {
  const SmartwatchDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Smartwatch',
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: const Row(
            children: [
              Icon(Icons.watch_off_outlined, color: AppColors.secondaryText),
              SizedBox(width: 12),
              Expanded(child: Text('Status: Not connected')),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const IntegrationNotice(
          message: 'No smartwatch is paired. Battery and device details appear only when a real connection exists.',
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.pairSmartwatch),
          child: const Text('Pair smartwatch'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.smartwatchNotifications),
          child: const Text('Notification settings'),
        ),
      ],
    );
  }
}

class PairSmartwatchScreen extends StatelessWidget {
  const PairSmartwatchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Pair Smartwatch',
      children: [
        IntegrationNotice(
          message: '1. Enable Bluetooth on your watch.\n2. Open SignVerse companion on the watch.\n3. Tap Pair when the device appears.',
        ),
        SizedBox(height: 16),
        EmptyStateView(
          title: 'Searching for devices...',
          message: 'Wearable SDK not connected — pairing UI only.',
          icon: Icons.bluetooth_searching,
        ),
      ],
    );
  }
}

class ConnectedDeviceScreen extends StatelessWidget {
  const ConnectedDeviceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Connected Device',
      children: [
        EmptyStateView(
          title: 'No device connected',
          message: 'Connect a smartwatch to view device information.',
        ),
      ],
    );
  }
}

class SmartwatchNotificationSettingsScreen extends StatefulWidget {
  const SmartwatchNotificationSettingsScreen({super.key});

  @override
  State<SmartwatchNotificationSettingsScreen> createState() =>
      _SmartwatchNotificationSettingsScreenState();
}

class _SmartwatchNotificationSettingsScreenState
    extends State<SmartwatchNotificationSettingsScreen> {
  bool calls = true;
  bool reminders = true;
  bool emergency = true;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Watch Notifications',
      children: [
        SwitchListTile(
          title: const Text('Incoming calls'),
          value: calls,
          onChanged: (v) => setState(() => calls = v),
        ),
        SwitchListTile(
          title: const Text('Reminders'),
          value: reminders,
          onChanged: (v) => setState(() => reminders = v),
        ),
        SwitchListTile(
          title: const Text('Emergency alerts'),
          value: emergency,
          onChanged: (v) => setState(() => emergency = v),
        ),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.hapticAlerts),
          child: const Text('Haptic patterns'),
        ),
      ],
    );
  }
}

class HapticAlertSettingsScreen extends StatelessWidget {
  const HapticAlertSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Haptic Alerts',
      children: const [
        IntegrationNotice(
          message: 'Vibration patterns require a connected wearable and platform haptic APIs.',
        ),
        ListTile(title: Text('Short pulse — calls')),
        ListTile(title: Text('Long pulse — emergency')),
      ],
    );
  }
}
