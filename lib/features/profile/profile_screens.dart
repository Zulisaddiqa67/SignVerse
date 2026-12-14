import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../models/communication_profile.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'Profile',
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.primaryBlue.withValues(alpha: 0.15),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFF5CC8FF), Color(0xFF3898F5)],
                  ),
                ),
                child: const Icon(
                  Icons.smart_toy_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appState.userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 22,
                        color: Color(0xFF1F2942),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      appState.profile.label,
                      style: const TextStyle(color: Color(0xFF64708A)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SettingsRow(
          title: 'Profile details',
          onTap: () => context.push(RouteNames.profileDetails),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Settings',
          onTap: () => context.push(RouteNames.settings),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Help & guide',
          onTap: () => context.push(RouteNames.help),
        ),
        const SizedBox(height: 8),
        SettingsRow(
          title: 'Log out',
          icon: Icons.logout_rounded,
          onTap: () => _logout(context),
        ),
      ],
    );
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will return to the sign-in screen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<AppState>().logout();
      if (context.mounted) context.go(RouteNames.login);
    }
  }
}

class ProfileDetailsScreen extends StatelessWidget {
  const ProfileDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'Profile Details',
      children: [
        OutputPanel(label: 'Name', text: appState.userName),
        const SizedBox(height: 12),
        OutputPanel(
          label: 'Communication profile',
          text: appState.profile.label,
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.editProfile),
          child: const Text('Edit profile'),
        ),
      ],
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _name;
  late CommunicationProfile _profile;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _name = TextEditingController(text: appState.userName);
    _profile = appState.profile;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      _showMessage('Enter your name before saving.');
      return;
    }

    setState(() => _saving = true);
    try {
      await context.read<AppState>().updateUserProfile(
        name: _name.text,
        selected: _profile,
      );
      if (mounted) context.pop();
    } catch (error, stackTrace) {
      debugPrint('Profile edit save failed: $error\n$stackTrace');
      _showMessage(error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Edit Profile',
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Display name'),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<CommunicationProfile>(
          initialValue: _profile,
          decoration: const InputDecoration(
            labelText: 'Communication category',
          ),
          items: CommunicationProfile.values
              .map(
                (profile) => DropdownMenuItem(
                  value: profile,
                  child: Text(profile.label),
                ),
              )
              .toList(),
          onChanged: _saving
              ? null
              : (profile) {
                  if (profile != null) {
                    setState(() => _profile = profile);
                  }
                },
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'About SignVerse',
      children: [
        OutputPanel(label: 'Version', text: '1.0.0 (FYP build)'),
        SizedBox(height: 12),
        IntegrationNotice(
          message: 'SignVerse — AI-powered assistive communication for Deaf and non-speaking users.',
        ),
      ],
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Help & User Guide',
      children: [
        const SettingsSectionHeader('Getting started'),
        SettingsRow(
          title: 'Choose your communication profile',
          icon: Icons.info_outline,
        ),
        SettingsRow(title: 'Using Quick Phrases', icon: Icons.info_outline),
        SettingsRow(title: 'Emergency SOS', icon: Icons.info_outline),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.helpSupport),
          child: const Text('Contact support (UI)'),
        ),
      ],
    );
  }
}

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Help & Support',
      children: [
        OutputPanel(
          label: 'Email',
          text: 'support@signverse.app (placeholder)',
        ),
      ],
    );
  }
}
