import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class TranslationHomeScreen extends StatefulWidget {
  const TranslationHomeScreen({super.key});

  @override
  State<TranslationHomeScreen> createState() => _TranslationHomeScreenState();
}

class _TranslationHomeScreenState extends State<TranslationHomeScreen> {
  final _sourceController = TextEditingController();
  String _sourceLang = 'English';
  String _targetLang = 'Urdu';

  @override
  void dispose() {
    _sourceController.dispose();
    super.dispose();
  }

  void _swap() {
    setState(() {
      final tmp = _sourceLang;
      _sourceLang = _targetLang;
      _targetLang = tmp;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Translation',
      subtitle: 'UI placeholder — connect a translation API for live results.',
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => context.push(RouteNames.languageSelection),
                child: Text(_sourceLang),
              ),
            ),
            IconButton(onPressed: _swap, icon: const Icon(Icons.swap_horiz)),
            Expanded(
              child: OutlinedButton(
                onPressed: () => context.push(RouteNames.languageSelection),
                child: Text(_targetLang),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _sourceController,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Enter text to translate',
          ),
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Translate',
          secondaryLabel: 'Clear',
          onPrimary: () => context.push(
            RouteNames.translationResults,
            extra: _sourceController.text,
          ),
          onSecondary: () => _sourceController.clear(),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.translationHistory),
          child: const Text('History'),
        ),
      ],
    );
  }
}

class LanguageSelectionScreen extends StatelessWidget {
  const LanguageSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const langs = ['English', 'Urdu', 'Arabic', 'Spanish', 'French'];
    return SecondaryPage(
      title: 'Select Language',
      children: langs
          .map((l) => ListTile(title: Text(l), onTap: () => context.pop(l)))
          .toList(),
    );
  }
}

class TranslationResultsScreen extends StatelessWidget {
  const TranslationResultsScreen({super.key, required this.sourceText});

  final String sourceText;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Translation Result',
      children: [
        OutputPanel(
          label: 'Source',
          text: sourceText.isEmpty ? '(empty)' : sourceText,
        ),
        const SizedBox(height: 12),
        const OutputPanel(
          label: 'Translation (placeholder)',
          text: 'Translation engine not connected.',
        ),
        const SizedBox(height: 16),
        const IntegrationNotice(
          message: 'This is a UI-only placeholder. Connect Google Translate, ML Kit, or your preferred service.',
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Copy',
          secondaryLabel: 'Show avatar',
          onPrimary: () {},
          onSecondary: () =>
              context.push(RouteNames.avatarPlayback, extra: sourceText),
        ),
      ],
    );
  }
}

class TranslationHistoryScreen extends StatelessWidget {
  const TranslationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Translation History',
      children: [
        EmptyStateView(
          title: 'No translations yet',
          message: 'Your translation history will appear here.',
        ),
      ],
    );
  }
}
