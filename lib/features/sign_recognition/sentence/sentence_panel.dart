import 'package:flutter/material.dart';

import '../sign_recognition_controller.dart';
import 'sentence_builder.dart';

/// Shows the sentence being built, in Urdu and English separately, and marks
/// which parts are template-generated (draft, needs PSL expert review) and
/// which are a plain word-by-word gloss.
class SentencePanel extends StatelessWidget {
  const SentencePanel({
    super.key,
    required this.output,
    required this.input,
    required this.onInputChanged,
    required this.canEndWord,
    required this.canUndo,
    required this.onUndo,
    required this.onClear,
    required this.onEndWord,
    required this.onSpeakUrdu,
    required this.onSpeakEnglish,
    required this.onSend,
    this.isSpeaking = false,
    this.speechMessage,
    this.templatesError,
  });

  final SentenceOutput output;
  final SentenceInput input;
  final ValueChanged<SentenceInput> onInputChanged;
  final bool canEndWord;
  final bool canUndo;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onEndWord;
  final VoidCallback onSpeakUrdu;
  final VoidCallback onSpeakEnglish;
  final VoidCallback onSend;
  final bool isSpeaking;
  final String? speechMessage;
  final String? templatesError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = output.isEmpty;
    return Card(
      key: const Key('sentence-panel'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sign type (manual switch)',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            SegmentedButton<SentenceInput>(
              segments: const [
                ButtonSegment(
                  value: SentenceInput.alphabet,
                  label: Text('ABC'),
                  icon: Icon(Icons.abc),
                ),
                ButtonSegment(
                  value: SentenceInput.word,
                  label: Text('Word'),
                  icon: Icon(Icons.sign_language),
                ),
              ],
              selected: {input},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) onInputChanged(selection.first);
              },
            ),
            const SizedBox(height: 8),
            Text(
              input == SentenceInput.alphabet
                  ? 'Hold each letter steady until it is added. Press End Word after a spelled word.'
                  : 'Sign one word, then hold your hands still or lower them before the next word.',
              style: theme.textTheme.bodySmall,
            ),
            const Divider(height: 24),
            if (empty)
              Text(
                'No signs yet. Recognized signs are added here in order.',
                style: theme.textTheme.bodyMedium,
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (output.hasGenerated)
                    _Chip(
                      key: const Key('chip-generated'),
                      icon: Icons.auto_awesome,
                      label:
                          'Generated sentence — draft, needs PSL expert review',
                      color: theme.colorScheme.tertiaryContainer,
                    ),
                  if (output.hasGloss)
                    _Chip(
                      key: const Key('chip-gloss'),
                      icon: Icons.format_list_bulleted,
                      label: 'Word-by-word gloss (not a sentence)',
                      color: theme.colorScheme.secondaryContainer,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text('Urdu', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              _PartsText(
                key: const Key('sentence-urdu'),
                parts: output.parts,
                urdu: true,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Text('English', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              _PartsText(
                key: const Key('sentence-english'),
                parts: output.parts,
                urdu: false,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Plain text: word-by-word gloss. Highlighted text: generated from an editable template '
                '(assets/psl/sentence_templates.json); it is not verified PSL grammar.',
                style: theme.textTheme.bodySmall,
              ),
              if (output.hasApproximateRomanization)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Spelled names are romanized letter by letter, so the English spelling is approximate.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
            if (templatesError != null) ...[
              const SizedBox(height: 8),
              Text(
                templatesError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('sentence-undo'),
                  onPressed: canUndo ? onUndo : null,
                  icon: const Icon(Icons.undo),
                  label: const Text('Undo'),
                ),
                OutlinedButton.icon(
                  key: const Key('sentence-end-word'),
                  onPressed: canEndWord ? onEndWord : null,
                  icon: const Icon(Icons.space_bar),
                  label: const Text('End Word'),
                ),
                OutlinedButton.icon(
                  key: const Key('sentence-clear'),
                  onPressed: empty ? null : onClear,
                  icon: const Icon(Icons.delete_sweep_outlined),
                  label: const Text('Clear Sentence'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const Key('sentence-speak-urdu'),
                  onPressed: empty || isSpeaking ? null : onSpeakUrdu,
                  icon: const Icon(Icons.volume_up),
                  label: const Text('Speak Urdu'),
                ),
                FilledButton.tonalIcon(
                  key: const Key('sentence-speak-english'),
                  onPressed: empty || isSpeaking ? null : onSpeakEnglish,
                  icon: const Icon(Icons.volume_up_outlined),
                  label: const Text('Speak English'),
                ),
                TextButton.icon(
                  key: const Key('sentence-send'),
                  onPressed: empty ? null : onSend,
                  icon: const Icon(Icons.send),
                  label: const Text('Send to Sign to Speech'),
                ),
              ],
            ),
            if (speechMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                speechMessage!,
                key: const Key('speech-message'),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      backgroundColor: color,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// One language of the sentence; generated parts are highlighted.
class _PartsText extends StatelessWidget {
  const _PartsText({
    super.key,
    required this.parts,
    required this.urdu,
    this.style,
  });

  final List<SentencePart> parts;
  final bool urdu;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final highlight = Theme.of(context).colorScheme.tertiaryContainer;
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) spans.add(const TextSpan(text: ' '));
      final part = parts[i];
      spans.add(
        TextSpan(
          text: urdu ? part.urdu : part.english,
          style: part.kind == SentencePartKind.generated
              ? TextStyle(
                  backgroundColor: highlight,
                  fontWeight: FontWeight.w600,
                )
              : null,
        ),
      );
    }
    return Text.rich(
      TextSpan(style: style, children: spans),
      textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
      textAlign: urdu ? TextAlign.right : TextAlign.left,
    );
  }
}

/// Records labelled landmark takes through the live MediaPipe pipeline.
class DataCollectionPanel extends StatefulWidget {
  const DataCollectionPanel({super.key, required this.controller});

  final SignRecognitionController controller;

  @override
  State<DataCollectionPanel> createState() => _DataCollectionPanelState();
}

class _DataCollectionPanelState extends State<DataCollectionPanel> {
  String _kind = 'word';

  @override
  void initState() {
    super.initState();
    widget.controller.loadLabels();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final options = _kind == 'word'
        ? controller.wordLabels
        : controller.alphabetLabels;
    final selected = controller.recordingLabel?.kind == _kind
        ? controller.recordingLabel
        : null;
    return Column(
      key: const Key('data-collection-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Records hand landmarks only (no images) to this phone\'s app storage, for training. '
          'Choose the sign first, then perform it while recording.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'letter', label: Text('Letter')),
            ButtonSegment(value: 'word', label: Text('Word')),
          ],
          selected: {_kind},
          onSelectionChanged: controller.isRecording
              ? null
              : (selection) {
                  setState(() => _kind = selection.first);
                  controller.selectRecordingLabel(null);
                },
        ),
        const SizedBox(height: 8),
        DropdownButton<SignLabelOption>(
          key: const Key('recording-label'),
          isExpanded: true,
          hint: const Text('Choose the sign to record'),
          value: selected,
          items: [
            for (final option in options)
              DropdownMenuItem(
                value: option,
                child: Text('${option.urdu}  —  ${option.english}'),
              ),
          ],
          onChanged: controller.isRecording
              ? null
              : controller.selectRecordingLabel,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!controller.isRecording)
              FilledButton.icon(
                key: const Key('recording-start'),
                onPressed: selected == null ? null : controller.startRecording,
                icon: const Icon(Icons.fiber_manual_record),
                label: const Text('Start recording'),
              )
            else ...[
              FilledButton.icon(
                key: const Key('recording-stop'),
                onPressed: controller.stopRecording,
                icon: const Icon(Icons.stop),
                label: Text(
                  'Stop & save (${controller.recordingFrames ?? 0} frames)',
                ),
              ),
              OutlinedButton(
                key: const Key('recording-cancel'),
                onPressed: controller.cancelRecording,
                child: const Text('Discard'),
              ),
            ],
          ],
        ),
        if (controller.recordingMessage != null) ...[
          const SizedBox(height: 8),
          SelectableText(
            controller.recordingMessage!,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }
}
