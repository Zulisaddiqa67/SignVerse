import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class SafetyModeScreen extends StatefulWidget {
  const SafetyModeScreen({super.key});

  @override
  State<SafetyModeScreen> createState() => _SafetyModeScreenState();
}

class _SafetyModeScreenState extends State<SafetyModeScreen> {
  bool _enabled = false;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Safety Mode',
      children: [
        SwitchListTile(
          title: const Text('Enable safety monitoring'),
          subtitle: const Text('Uses camera/mic when engines are connected'),
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.hazardDetection),
          child: const Text('Hazard detection'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.cameraSafetyStatus),
          child: const Text('Camera status'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.soundAlertSettings),
          child: const Text('Sound alerts'),
        ),
      ],
    );
  }
}

class HazardDetectionScreen extends StatelessWidget {
  const HazardDetectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Hazard Detection',
      children: [
        const IntegrationNotice(
          message: 'Demo UI state. Real detections appear only when the hazard engine supplies events.',
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.hazardAlert),
          child: const Text('Preview demo hazard alert'),
        ),
      ],
    );
  }
}

class HazardAlertScreen extends StatelessWidget {
  const HazardAlertScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Hazard Alert (Demo)',
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.warning),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Possible alarm detected',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              Text('Move to a safe location'),
              SizedBox(height: 8),
              Text(
                'Demo state — not a live detection',
                style: TextStyle(color: AppColors.secondaryText),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.emergencyCenter),
          child: const Text('Emergency assistance'),
        ),
      ],
    );
  }
}

class CameraSafetyStatusScreen extends StatelessWidget {
  const CameraSafetyStatusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Camera Safety Status',
      children: [
        IntegrationNotice(
          message: 'Camera permission: not requested in this demo build.',
        ),
        SizedBox(height: 12),
        CameraPlaceholder(message: 'Safety camera feed placeholder'),
      ],
    );
  }
}

class SoundAlertSettingsScreen extends StatefulWidget {
  const SoundAlertSettingsScreen({super.key});

  @override
  State<SoundAlertSettingsScreen> createState() =>
      _SoundAlertSettingsScreenState();
}

class _SoundAlertSettingsScreenState extends State<SoundAlertSettingsScreen> {
  bool alarms = true;
  bool vehicles = true;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Sound Alert Settings',
      children: [
        SwitchListTile(
          title: const Text('Alarm sounds'),
          value: alarms,
          onChanged: (v) => setState(() => alarms = v),
        ),
        SwitchListTile(
          title: const Text('Vehicle sounds'),
          value: vehicles,
          onChanged: (v) => setState(() => vehicles = v),
        ),
      ],
    );
  }
}
