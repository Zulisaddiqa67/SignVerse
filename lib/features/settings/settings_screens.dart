import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../models/communication_profile.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Settings',
      children: [
        SettingsRow(
          title: 'Accessibility',
          onTap: () => context.push(RouteNames.accessibilitySettings),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Communication preferences',
          onTap: () => context.push(RouteNames.communicationPreferences),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Notifications',
          onTap: () => context.push(RouteNames.notificationSettings),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Language',
          onTap: () => context.push(RouteNames.languageSettings),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Privacy & permissions',
          onTap: () => context.push(RouteNames.privacyPermissions),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Smartwatch',
          onTap: () => context.push(RouteNames.smartwatchPreferences),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Emergency preferences',
          onTap: () => context.push(RouteNames.emergencyPreferences),
        ),
      ],
    );
  }
}

class AccessibilitySettingsScreen extends StatelessWidget {
  const AccessibilitySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Accessibility',
      children: [
        SettingsRow(
          title: 'Text size',
          onTap: () => context.push(RouteNames.textSize),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'High contrast',
          onTap: () => context.push(RouteNames.highContrast),
        ),
      ],
    );
  }
}

class TextSizeScreen extends StatelessWidget {
  const TextSizeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'Text Size',
      children: [
        Slider(
          value: appState.textScale,
          min: 0.9,
          max: 1.4,
          divisions: 5,
          label: appState.textScale.toStringAsFixed(1),
          onChanged: appState.setTextScale,
        ),
      ],
    );
  }
}

class HighContrastScreen extends StatelessWidget {
  const HighContrastScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'High Contrast',
      children: [
        SwitchListTile(
          title: const Text('Enable high contrast mode'),
          value: appState.highContrast,
          onChanged: appState.setHighContrast,
        ),
      ],
    );
  }
}

class CommunicationPreferencesScreen extends StatelessWidget {
  const CommunicationPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final config = appState.featureConfig;
    return SecondaryPage(
      title: 'Personalize My Experience',
      children: [
        Text('Profile', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...CommunicationProfile.values.map(
          (profile) => RadioListTile<CommunicationProfile>(
            value: profile,
            groupValue: appState.profile,
            title: Text(profile.label),
            subtitle: Text(profile.description),
            onChanged: appState.profileSaving
                ? null
                : (value) {
                    if (value != null) {
                      unawaited(
                        _saveCommunicationProfile(context, appState, value),
                      );
                    }
                  },
          ),
        ),
        const SizedBox(height: 12),
        _modulePreference(
          context,
          appState,
          'Sign Recognition',
          'signRecognition',
          config.signRecognition,
        ),
        _modulePreference(
          context,
          appState,
          'Text-to-Sign Avatar',
          'textToSign',
          config.textToSign,
        ),
        _modulePreference(
          context,
          appState,
          'Text-to-Speech',
          'textToSpeech',
          config.textToSpeech,
        ),
        _modulePreference(
          context,
          appState,
          'Speech-to-Text',
          'speechToText',
          config.speechToText,
        ),
        _modulePreference(
          context,
          appState,
          'Quick Phrases',
          'quickPhrases',
          config.quickPhrases,
        ),
        _modulePreference(
          context,
          appState,
          'Two-Way Communication',
          'twoWayCommunication',
          config.twoWayCommunication,
        ),
        _modulePreference(
          context,
          appState,
          'Smartwatch',
          'smartwatch',
          config.smartwatch,
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.profileSelection),
          child: const Text('Change communication profile'),
        ),
        const SizedBox(height: 12),
        SettingsRow(
          title: 'Custom phrases',
          onTap: () => context.push(RouteNames.customPhrases),
        ),
        SettingsRow(
          title: 'Saved favorites',
          onTap: () => context.push(RouteNames.savedPhrases),
        ),
      ],
    );
  }
}

Widget _modulePreference(
  BuildContext context,
  AppState appState,
  String label,
  String module,
  bool value,
) {
  final canChange =
      !appState.profileSaving &&
      UserFeatureConfig.isOptionalModule(appState.profile, module);
  return SwitchListTile(
    title: Text(label),
    value: value,
    onChanged: canChange
        ? (selected) => unawaited(
            _saveModulePreference(context, appState, module, selected),
          )
        : null,
  );
}

Future<void> _saveModulePreference(
  BuildContext context,
  AppState appState,
  String module,
  bool value,
) async {
  try {
    await appState.setFeaturePreference(module, value);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not save $module: $error')),
        );
    }
  }
}

Future<void> _saveCommunicationProfile(
  BuildContext context,
  AppState appState,
  CommunicationProfile profile,
) async {
  try {
    await appState.updateProfile(profile);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not save profile: $error')),
        );
    }
  }
}

class LanguageSettingsScreen extends StatelessWidget {
  const LanguageSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Language Settings',
      children: [
        SettingsRow(
          title: 'App language',
          subtitle: 'English',
          onTap: () => context.push(RouteNames.languageSelection),
        ),
        SettingsRow(
          title: 'Translation',
          onTap: () => context.push(RouteNames.translationHome),
        ),
      ],
    );
  }
}

class PrivacyPermissionsScreen extends StatelessWidget {
  const PrivacyPermissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Privacy & Permissions',
      children: [
        SettingsRow(
          title: 'Camera & microphone',
          onTap: () => context.push(RouteNames.cameraMicPermissions),
        ),
        SettingsRow(
          title: 'Location',
          onTap: () => context.push(RouteNames.locationSettings),
        ),
        SettingsRow(
          title: 'Privacy settings',
          onTap: () => context.push(RouteNames.privacySettings),
        ),
      ],
    );
  }
}

class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Notification Settings',
      children: [
        SettingsRow(
          title: 'Alert preferences',
          onTap: () => context.push(RouteNames.alertPreferences),
        ),
      ],
    );
  }
}

class CameraMicPermissionsScreen extends StatelessWidget {
  const CameraMicPermissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Camera & Microphone',
      children: [
        IntegrationNotice(
          message: 'Permission status will reflect the real OS state when permission_handler is integrated.',
        ),
        ListTile(title: Text('Camera'), subtitle: Text('Not requested')),
        ListTile(title: Text('Microphone'), subtitle: Text('Not requested')),
      ],
    );
  }
}

class LocationSettingsScreen extends StatelessWidget {
  const LocationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Location Settings',
      children: [
        SettingsRow(
          title: 'Location sharing',
          onTap: () => context.push(RouteNames.locationSharing),
        ),
      ],
    );
  }
}

class SmartwatchPreferencesScreen extends StatelessWidget {
  const SmartwatchPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Smartwatch Preferences',
      children: [
        SettingsRow(
          title: 'Smartwatch dashboard',
          onTap: () => context.push(RouteNames.smartwatchDashboard),
        ),
        SettingsRow(
          title: 'Haptic alerts',
          onTap: () => context.push(RouteNames.hapticAlerts),
        ),
      ],
    );
  }
}

class EmergencyPreferencesScreen extends StatelessWidget {
  const EmergencyPreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Emergency Preferences',
      children: [
        SettingsRow(
          title: 'Emergency contacts',
          onTap: () => context.push(RouteNames.emergencyContacts),
        ),
        SettingsRow(
          title: 'Emergency center',
          onTap: () => context.push(RouteNames.emergencyCenter),
        ),
      ],
    );
  }
}

class PrivacySettingsScreen extends StatelessWidget {
  const PrivacySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Privacy Settings',
      children: const [
        SwitchListTile(
          title: Text('Analytics (off)'),
          subtitle: Text('No analytics SDK connected'),
          value: false,
          onChanged: null,
        ),
      ],
    );
  }
}
