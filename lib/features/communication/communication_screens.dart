import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class SpeechToTextScreen extends StatefulWidget {
  const SpeechToTextScreen({super.key});

  @override
  State<SpeechToTextScreen> createState() => _SpeechToTextScreenState();
}

class _SpeechToTextScreenState extends State<SpeechToTextScreen> {
  bool _listening = false;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Speech to Text',
      subtitle: 'Hearing person speaks → recognized text appears here.',
      children: [
        const IntegrationNotice(
          message: 'Speech recognition engine not connected. Use demo controls to preview the UI flow.',
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: () {
            setState(() => _listening = !_listening);
            if (_listening) context.push(RouteNames.speechToTextLive);
          },
          icon: Icon(_listening ? Icons.stop : Icons.mic),
          label: Text(_listening ? 'Stop listening' : 'Start listening'),
        ),
      ],
    );
  }
}

class SpeechToTextLiveScreen extends StatelessWidget {
  const SpeechToTextLiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Live Results',
      subtitle:
          'Partial transcripts will stream here when the engine is connected.',
      children: const [
        OutputPanel(label: 'Live transcript', text: ''),
        SizedBox(height: 16),
        IntegrationNotice(
          message: 'No audio pipeline active. Connect speech_to_text or your preferred STT service.',
        ),
      ],
    );
  }
}

class SpeechToAvatarScreen extends StatelessWidget {
  const SpeechToAvatarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Speech to Avatar',
      subtitle: 'Supported recognized text can be shown with the sign avatar.',
      children: [
        const OutputPanel(
          label: 'Recognized text',
          text: 'Hello, nice to meet you.',
        ),
        const SizedBox(height: 16),
        const AvatarPlaceholder(phrase: 'Hello, nice to meet you.'),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Show avatar',
          secondaryLabel: 'Speak text',
          onPrimary: () => context.push(
            RouteNames.avatarPlayback,
            extra: 'Hello, nice to meet you.',
          ),
          onSecondary: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('TTS engine not connected.')),
            );
          },
        ),
      ],
    );
  }
}

class TypeToSpeechScreen extends StatefulWidget {
  const TypeToSpeechScreen({super.key});

  @override
  State<TypeToSpeechScreen> createState() => _TypeToSpeechScreenState();
}

class _TypeToSpeechScreenState extends State<TypeToSpeechScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Type to Speech',
      subtitle: 'Type a message for spoken output.',
      children: [
        TextField(
          controller: _controller,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'Type your message...'),
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Speak',
          secondaryLabel: 'Clear',
          onPrimary: () => context.push(
            RouteNames.typeToSpeechResult,
            extra: _controller.text,
          ),
          onSecondary: () => _controller.clear(),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => context.push(RouteNames.typeToSpeakEditor),
          child: const Text('Open editor'),
        ),
      ],
    );
  }
}

class TypeToSpeechResultScreen extends StatelessWidget {
  const TypeToSpeechResultScreen({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Speech Result',
      children: [
        OutputPanel(
          label: 'Message',
          text: message.isEmpty ? '(empty)' : message,
        ),
        const SizedBox(height: 16),
        const IntegrationNotice(
          message: 'Text-to-speech playback requires a TTS engine. Message was not spoken.',
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.pop(),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class CommunicationSessionScreen extends StatelessWidget {
  const CommunicationSessionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Communication Session',
      subtitle: 'Combine speech, text, and avatar in one place.',
      children: [
        const OutputPanel(label: 'Incoming speech (STT)', text: ''),
        const SizedBox(height: 12),
        const OutputPanel(label: 'Your typed reply', text: ''),
        const SizedBox(height: 12),
        const AvatarPlaceholder(),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Start session',
          secondaryLabel: 'End',
          onPrimary: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Session UI ready — connect STT/TTS/avatar engines to go live.',
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class CommunicationHistoryScreen extends StatelessWidget {
  const CommunicationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Communication History',
      children: [
        ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2EBF8)),
          ),
          title: const Text('Campus conversation'),
          subtitle: const Text('Demo entry • Tap to view details'),
          onTap: () => context.push(RouteNames.messageDetails),
        ),
        const SizedBox(height: 12),
        const EmptyStateView(
          title: 'No more history',
          message: 'Past sessions will appear here when logging is enabled.',
        ),
      ],
    );
  }
}

class MessageDetailsScreen extends StatelessWidget {
  const MessageDetailsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Message Details',
      children: [
        OutputPanel(label: 'Transcript', text: 'Thank you for waiting.'),
        SizedBox(height: 12),
        OutputPanel(label: 'Avatar phrase', text: 'Thank you'),
      ],
    );
  }
}

class TypeToSpeakEditorScreen extends StatefulWidget {
  const TypeToSpeakEditorScreen({super.key});

  @override
  State<TypeToSpeakEditorScreen> createState() =>
      _TypeToSpeakEditorScreenState();
}

class _TypeToSpeakEditorScreenState extends State<TypeToSpeakEditorScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Type to Speak Editor',
      children: [
        TextField(
          controller: _controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Write a longer message...',
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            '${_controller.text.length} characters',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Speak',
          secondaryLabel: 'Save phrase',
          onPrimary: () {},
          onSecondary: () {},
        ),
      ],
    );
  }
}

class QuickCommunicationScreen extends StatelessWidget {
  const QuickCommunicationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final phrases = [
      'I need help',
      'Please wait',
      'Call my family',
      'I need water',
    ];
    return SecondaryPage(
      title: 'Quick Communication',
      children: [
        ...phrases.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(onPressed: () {}, child: Text(p)),
            ),
          ),
        ),
      ],
    );
  }
}
