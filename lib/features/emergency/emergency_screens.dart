import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../models/emergency_contact.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class EmergencyCenterScreen extends StatelessWidget {
  const EmergencyCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Emergency Center',
      subtitle: 'SOS requires your confirmation. Nothing is sent silently.',
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emergency,
              padding: const EdgeInsets.symmetric(vertical: 18),
            ),
            onPressed: () => _confirmSos(context),
            icon: const Icon(Icons.sos),
            label: const Text('Trigger SOS'),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const EmergencyContactsScreen(),
            ),
          ),
          child: const Text('Emergency contacts'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const LocationSharingScreen(),
            ),
          ),
          child: const Text('Location & sharing'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const EmergencyHistoryScreen(),
            ),
          ),
          child: const Text('Emergency history'),
        ),
      ],
    );
  }

  Future<void> _confirmSos(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm SOS'),
        content: const Text(
          'This will open the SOS active screen. No contacts are notified until emergency services are integrated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const SosActiveScreen()));
    }
  }
}

class SosActiveScreen extends StatelessWidget {
  const SosActiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'SOS Active',
      showBack: true,
      children: const [
        IntegrationNotice(
          message: 'Demo state only. GPS sharing and contact notification require platform integrations.',
        ),
        SizedBox(height: 16),
        OutputPanel(
          label: 'Status',
          text: 'Awaiting integration — not broadcasting location',
        ),
      ],
    );
  }
}

class EmergencyContactsScreen extends StatelessWidget {
  const EmergencyContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'Emergency Contacts',
      children: [
        ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddEditEmergencyContactScreen(),
            ),
          ),
          child: const Text('Add contact'),
        ),
        const SizedBox(height: 16),
        if (appState.emergencyContacts.isEmpty)
          const EmptyStateView(
            title: 'No contacts',
            message: 'Add people who should be reachable in an emergency.',
          )
        else
          ...appState.emergencyContacts.map(
            (c) => Dismissible(
              key: ValueKey(c.id),
              onDismissed: (_) async {
                appState.emergencyContacts.removeWhere((x) => x.id == c.id);
                await appState.saveEmergencyContacts();
              },
              child: ListTile(
                title: Text(c.name),
                subtitle: Text(
                  '${c.phone}${c.relationship.isNotEmpty ? ' • ${c.relationship}' : ''}',
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AddEditEmergencyContactScreen(existing: c),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AddEditEmergencyContactScreen extends StatefulWidget {
  const AddEditEmergencyContactScreen({super.key, this.existing});

  final EmergencyContact? existing;

  @override
  State<AddEditEmergencyContactScreen> createState() =>
      _AddEditEmergencyContactScreenState();
}

class _AddEditEmergencyContactScreenState
    extends State<AddEditEmergencyContactScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _relationship;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.existing?.name ?? '');
    _phone = TextEditingController(text: widget.existing?.phone ?? '');
    _relationship = TextEditingController(
      text: widget.existing?.relationship ?? '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relationship.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final appState = context.read<AppState>();
    if (_name.text.trim().isEmpty || _phone.text.trim().isEmpty) return;
    if (widget.existing != null) {
      widget.existing!.name = _name.text.trim();
      widget.existing!.phone = _phone.text.trim();
      widget.existing!.relationship = _relationship.text.trim();
    } else {
      appState.emergencyContacts.add(
        EmergencyContact(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          relationship: _relationship.text.trim(),
        ),
      );
    }
    await appState.saveEmergencyContacts();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: widget.existing == null ? 'Add Contact' : 'Edit Contact',
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _relationship,
          decoration: const InputDecoration(labelText: 'Relationship'),
        ),
        const SizedBox(height: 20),
        ElevatedButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

class LocationSharingScreen extends StatelessWidget {
  const LocationSharingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Location & Sharing',
      children: [
        IntegrationNotice(
          message: 'Location permission has not been requested. GPS sharing status will appear when integrated.',
        ),
        SizedBox(height: 12),
        OutputPanel(label: 'Sharing status', text: 'Off (not configured)'),
      ],
    );
  }
}

class EmergencyHistoryScreen extends StatelessWidget {
  const EmergencyHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Emergency History',
      children: [
        EmptyStateView(
          title: 'No emergency events',
          message: 'Confirmed SOS events will be logged here.',
        ),
      ],
    );
  }
}
