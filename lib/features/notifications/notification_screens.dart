import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/secondary_page.dart';

class NotificationsCenterScreen extends StatelessWidget {
  const NotificationsCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Notifications Center',
      children: [
        _alertCard(
          Icons.call,
          'Incoming call',
          'Demo call alert UI',
          AppColors.primaryBlue,
        ),
        const SizedBox(height: 10),
        _alertCard(
          Icons.alarm,
          'Medicine reminder',
          'Tap to view reminder details',
          AppColors.warning,
        ),
        const SizedBox(height: 10),
        _alertCard(
          Icons.warning_amber,
          'Possible hazard (demo)',
          'Environmental safety preview',
          AppColors.warning,
        ),
      ],
    );
  }

  Widget _alertCard(IconData icon, String title, String subtitle, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppColors.primaryBlue.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.darkNavy.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: color, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: AppColors.darkNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.primaryBlue),
        ],
      ),
    );
  }
}

class IncomingCallAlertScreen extends StatelessWidget {
  const IncomingCallAlertScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Incoming Call',
      children: [
        const OutputPanel(label: 'Caller', text: 'Unknown (demo)'),
        const SizedBox(height: 16),
        DemoActionBar(primaryLabel: 'Answer', secondaryLabel: 'Decline'),
      ],
    );
  }
}

class ReminderDetailsScreen extends StatelessWidget {
  const ReminderDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Reminder',
      children: [
        const OutputPanel(label: 'Title', text: 'Take medicine'),
        const SizedBox(height: 12),
        const OutputPanel(label: 'Time', text: '8:00 PM'),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddEditReminderScreen(),
            ),
          ),
          child: const Text('Edit reminder'),
        ),
      ],
    );
  }
}

class AddEditReminderScreen extends StatefulWidget {
  const AddEditReminderScreen({super.key});

  @override
  State<AddEditReminderScreen> createState() => _AddEditReminderScreenState();
}

class _AddEditReminderScreenState extends State<AddEditReminderScreen> {
  final _title = TextEditingController(text: 'Take medicine');

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Add / Edit Reminder',
      children: [
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Reminder title'),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class AlertPreferencesScreen extends StatefulWidget {
  const AlertPreferencesScreen({super.key});

  @override
  State<AlertPreferencesScreen> createState() => _AlertPreferencesScreenState();
}

class _AlertPreferencesScreenState extends State<AlertPreferencesScreen> {
  bool calls = true;
  bool reminders = true;
  bool hazards = true;
  bool emergency = true;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Alert Preferences',
      children: [
        SwitchListTile(
          title: const Text('Calls'),
          value: calls,
          onChanged: (v) => setState(() => calls = v),
        ),
        SwitchListTile(
          title: const Text('Reminders'),
          value: reminders,
          onChanged: (v) => setState(() => reminders = v),
        ),
        SwitchListTile(
          title: const Text('Hazards'),
          value: hazards,
          onChanged: (v) => setState(() => hazards = v),
        ),
        SwitchListTile(
          title: const Text('Emergency'),
          value: emergency,
          onChanged: (v) => setState(() => emergency = v),
        ),
      ],
    );
  }
}
