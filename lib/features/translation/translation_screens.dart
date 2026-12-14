import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../services/translation_history_service.dart';
import '../../services/translation_service.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class TranslationHomeScreen extends StatefulWidget {
  const TranslationHomeScreen({
    super.key,
    this.translationService,
    this.historyService,
  });

  final TranslationService? translationService;
  final TranslationHistoryService? historyService;

  @override
  State<TranslationHomeScreen> createState() => _TranslationHomeScreenState();
}

class _TranslationHomeScreenState extends State<TranslationHomeScreen> {
  final _sourceController = TextEditingController();
  late final TranslationService _translationService =
      widget.translationService ?? TranslationService();
  late final TranslationHistoryService _historyService =
      widget.historyService ?? TranslationHistoryService();
  String _sourceLang = 'English';
  String _targetLang = 'Urdu';
  bool _isTranslating = false;
  String? _errorMessage;
  TranslationHistoryEntry? _lastTranslation;

  static const _languageCodes = {'English': 'en', 'Urdu': 'ur'};

  @override
  void dispose() {
    _sourceController.dispose();
    if (widget.translationService == null) _translationService.close();
    super.dispose();
  }

  void _swap() {
    setState(() {
      final previousTranslation = _lastTranslation;
      if (previousTranslation != null) {
        _sourceController.text = previousTranslation.translatedText;
      }
      final tmp = _sourceLang;
      _sourceLang = _targetLang;
      _targetLang = tmp;
      _lastTranslation = null;
      _errorMessage = null;
    });
  }

  Future<void> _selectLanguage({required bool source}) async {
    final language = await context.push<String>(
      RouteNames.languageSelection,
      extra: const ['English', 'Urdu'],
    );
    if (!mounted || language == null) return;
    setState(() {
      if (source) {
        _sourceLang = language;
      } else {
        _targetLang = language;
      }
      _lastTranslation = null;
      _errorMessage = null;
    });
  }

  Future<void> _translate() async {
    if (_isTranslating) return;
    if (_sourceController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Enter text to translate.');
      return;
    }

    setState(() {
      _isTranslating = true;
      _errorMessage = null;
    });
    try {
      final translatedText = await _translationService.translate(
        text: _sourceController.text,
        sourceLanguage: _languageCodes[_sourceLang]!,
        targetLanguage: _languageCodes[_targetLang]!,
      );
      final entry = TranslationHistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        originalText: _sourceController.text,
        translatedText: translatedText,
        sourceLanguage: _sourceLang,
        targetLanguage: _targetLang,
        translatedAt: DateTime.now(),
      );
      setState(() => _lastTranslation = entry);
      try {
        await _historyService.save(entry);
      } on Exception catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Translation succeeded, but history could not be saved: $error',
              ),
            ),
          );
        }
      }
      if (mounted) {
        await context.push(RouteNames.translationResults, extra: entry);
      }
    } on TranslationException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Translation failed unexpectedly: $error';
        });
      }
    } finally {
      if (mounted) setState(() => _isTranslating = false);
    }
  }

  void _clear() {
    _sourceController.clear();
    setState(() {
      _lastTranslation = null;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Translation',
      subtitle: 'Translate between English and Urdu.',
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _isTranslating
                    ? null
                    : () => _selectLanguage(source: true),
                child: Text(_sourceLang),
              ),
            ),
            IconButton(
              onPressed: _isTranslating ? null : _swap,
              icon: const Icon(Icons.swap_horiz),
            ),
            Expanded(
              child: OutlinedButton(
                onPressed: _isTranslating
                    ? null
                    : () => _selectLanguage(source: false),
                child: Text(_targetLang),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _sourceController,
          maxLines: 4,
          enabled: !_isTranslating,
          decoration: const InputDecoration(
            hintText: 'Enter text to translate',
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 8),
          Text(
            _errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: _isTranslating ? null : _translate,
                child: _isTranslating
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Translate'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: _isTranslating ? null : _clear,
                child: const Text('Clear'),
              ),
            ),
          ],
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
  const LanguageSelectionScreen({
    super.key,
    this.languages = const ['English', 'Urdu', 'Arabic', 'Spanish', 'French'],
  });

  final List<String> languages;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Select Language',
      children: languages
          .map((l) => ListTile(title: Text(l), onTap: () => context.pop(l)))
          .toList(),
    );
  }
}

class TranslationResultsScreen extends StatelessWidget {
  const TranslationResultsScreen({super.key, required this.entry});

  final TranslationHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Translation Result',
      children: [
        OutputPanel(
          label: 'Source (${entry.sourceLanguage})',
          text: entry.originalText,
        ),
        const SizedBox(height: 12),
        OutputPanel(
          label: 'Translation (${entry.targetLanguage})',
          text: entry.translatedText,
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Copy',
          secondaryLabel: 'Show avatar',
          onPrimary: () =>
              Clipboard.setData(ClipboardData(text: entry.translatedText)),
          onSecondary: () => context.push(
            RouteNames.avatarPlayback,
            extra: entry.originalText,
          ),
        ),
      ],
    );
  }
}

class TranslationHistoryScreen extends StatefulWidget {
  const TranslationHistoryScreen({super.key, this.historyService});

  final TranslationHistoryService? historyService;

  @override
  State<TranslationHistoryScreen> createState() =>
      _TranslationHistoryScreenState();
}

class _TranslationHistoryScreenState extends State<TranslationHistoryScreen> {
  late final TranslationHistoryService _historyService =
      widget.historyService ?? TranslationHistoryService();
  late Future<List<TranslationHistoryEntry>> _entries = _historyService
      .getEntries();

  Future<void> _delete(String id) async {
    try {
      await _historyService.delete(id);
      if (mounted) setState(() => _entries = _historyService.getEntries());
    } on Exception catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete translation: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Translation History',
      children: [
        FutureBuilder<List<TranslationHistoryEntry>>(
          future: _entries,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Text(
                'Could not load translation history: ${snapshot.error}',
              );
            }
            final entries = snapshot.data ?? [];
            if (entries.isEmpty) {
              return const EmptyStateView(
                title: 'No translations yet',
                message: 'Your translation history will appear here.',
              );
            }
            return Column(
              children: entries
                  .map(
                    (entry) => Card(
                      child: ListTile(
                        title: Text(
                          '${entry.sourceLanguage} → ${entry.targetLanguage}',
                        ),
                        subtitle: Text(
                          '${entry.originalText}\n${entry.translatedText}\n'
                          '${entry.translatedAt.toLocal()}',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                        ),
                        isThreeLine: true,
                        onTap: () => context.push(
                          RouteNames.translationResults,
                          extra: entry,
                        ),
                        trailing: IconButton(
                          tooltip: 'Delete translation',
                          onPressed: () => _delete(entry.id),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}
