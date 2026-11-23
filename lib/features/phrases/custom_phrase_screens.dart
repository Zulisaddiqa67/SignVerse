import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/phrase.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class CustomPhrasesScreen extends StatelessWidget {
  const CustomPhrasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    return SecondaryPage(
      title: 'Custom Phrases',
      children: [
        ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const AddEditCustomPhraseScreen(),
            ),
          ),
          child: const Text('Add phrase'),
        ),
        const SizedBox(height: 16),
        if (appState.customPhrases.isEmpty)
          const EmptyStateView(
            title: 'No custom phrases',
            message: 'Create phrases you use often.',
          )
        else
          ...appState.customPhrases.map(
            (p) => ListTile(
              title: Text(p['title'] as String? ?? ''),
              subtitle: Text(p['category'] as String? ?? ''),
            ),
          ),
      ],
    );
  }
}

class AddEditCustomPhraseScreen extends StatefulWidget {
  const AddEditCustomPhraseScreen({super.key, this.existing});

  final Map<String, dynamic>? existing;

  @override
  State<AddEditCustomPhraseScreen> createState() =>
      _AddEditCustomPhraseScreenState();
}

class _AddEditCustomPhraseScreenState extends State<AddEditCustomPhraseScreen> {
  final _titleController = TextEditingController();
  PhraseCategory _category = PhraseCategory.needs;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _titleController.text = widget.existing!['title'] as String? ?? '';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) return;
    final appState = context.read<AppState>();
    appState.customPhrases.add({
      'id': DateTime.now().millisecondsSinceEpoch.toString(),
      'title': title,
      'category': _category.label,
    });
    await appState.saveCustomPhrases();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: widget.existing == null ? 'Add Phrase' : 'Edit Phrase',
      children: [
        TextField(
          controller: _titleController,
          decoration: const InputDecoration(labelText: 'Phrase'),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<PhraseCategory>(
          initialValue: _category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: PhraseCategory.values
              .map((c) => DropdownMenuItem(value: c, child: Text(c.label)))
              .toList(),
          onChanged: (v) =>
              setState(() => _category = v ?? PhraseCategory.needs),
        ),
        const SizedBox(height: 20),
        ElevatedButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

class SavedPhrasesScreen extends StatelessWidget {
  const SavedPhrasesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final favorites = context.watch<AppState>().favoritePhraseIds;
    return SecondaryPage(
      title: 'Saved Phrases',
      children: favorites.isEmpty
          ? const [
              EmptyStateView(
                title: 'No favorites yet',
                message: 'Star phrases on the Quick Phrases screen.',
              ),
            ]
          : favorites
                .map((id) => ListTile(title: Text(id.replaceAll('_', ' '))))
                .toList(),
    );
  }
}

class PhraseCategoriesScreen extends StatelessWidget {
  const PhraseCategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Phrase Categories',
      children: PhraseCategory.values
          .map((c) => ListTile(leading: Icon(c.icon), title: Text(c.label)))
          .toList(),
    );
  }
}
