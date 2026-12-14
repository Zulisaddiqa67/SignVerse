import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../services/speech_recognition_service.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';
import '../../shared/widgets/speech_playback.dart';
import 'two_way_communication_screen.dart';

class SpeechToTextScreen extends StatefulWidget {
  const SpeechToTextScreen({super.key});

  @override
  State<SpeechToTextScreen> createState() => _SpeechToTextScreenState();
}

class _SpeechToTextScreenState extends State<SpeechToTextScreen> {
  final _speech = SpeechRecognitionService();

  @override
  void dispose() {
    _speech.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_speech.isListening) {
      await _speech.stop();
      return;
    }
    await _speech.start();
    if (!mounted) return;
    if (_speech.isListening || _speech.isBusy) {
      context.push(RouteNames.speechToTextLive, extra: _speech);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _speech,
      builder: (context, _) => SecondaryPage(
        title: 'Speech to Text',
        subtitle: 'Hearing person speaks → recognized text appears here.',
        children: [
          IntegrationNotice(
            message: _speech.transcript.isNotEmpty
                ? _speech.transcript
                : _speechStatusText(_speech),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _speech.isBusy ? null : _toggleListening,
            icon: Icon(_speech.isListening ? Icons.stop : Icons.mic),
            label: Text(
              _speech.isListening ? 'Stop listening' : 'Start listening',
            ),
          ),
        ],
      ),
    );
  }
}

String _speechStatusText(SpeechRecognitionService speech) =>
    switch (speech.state) {
      SpeechInputState.idle => 'Tap Start listening and speak.',
      SpeechInputState.starting => 'Getting the microphone ready…',
      SpeechInputState.listening => 'Listening. Speak now.',
      SpeechInputState.processing => 'Processing speech…',
      SpeechInputState.success => 'Speech recognized.',
      SpeechInputState.error =>
        speech.errorMessage ?? 'Speech recognition failed.',
    };

class SpeechToTextLiveScreen extends StatefulWidget {
  const SpeechToTextLiveScreen({super.key, this.speech});

  /// The session started on [SpeechToTextScreen], which also disposes it.
  final SpeechRecognitionService? speech;

  @override
  State<SpeechToTextLiveScreen> createState() => _SpeechToTextLiveScreenState();
}

class _SpeechToTextLiveScreenState extends State<SpeechToTextLiveScreen> {
  late final _speech = widget.speech ?? SpeechRecognitionService();

  @override
  void dispose() {
    if (widget.speech == null) _speech.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _speech,
      builder: (context, _) => SecondaryPage(
        title: 'Live Results',
        subtitle: 'Recognized words appear here as you speak.',
        children: [
          OutputPanel(label: 'Live transcript', text: _speech.transcript),
          const SizedBox(height: 16),
          IntegrationNotice(message: _speechStatusText(_speech)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _speech.isBusy ? null : _speech.toggle,
            icon: Icon(_speech.isListening ? Icons.stop : Icons.mic),
            label: Text(
              _speech.isListening ? 'Stop listening' : 'Start listening',
            ),
          ),
        ],
      ),
    );
  }
}

class SpeechToAvatarScreen extends StatefulWidget {
  const SpeechToAvatarScreen({super.key});

  @override
  State<SpeechToAvatarScreen> createState() => _SpeechToAvatarScreenState();
}

class _SpeechToAvatarScreenState extends State<SpeechToAvatarScreen>
    with SpeechPlayback {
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
          secondaryLabel: isSpeaking ? 'Stop' : 'Speak text',
          onPrimary: () => context.push(
            RouteNames.avatarPlayback,
            extra: 'Hello, nice to meet you.',
          ),
          onSecondary: () {
            if (isSpeaking) {
              stopSpeaking();
            } else {
              speakText('Hello, nice to meet you.');
            }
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

class _TypeToSpeechScreenState extends State<TypeToSpeechScreen>
    with SpeechPlayback {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _speakMessage() async {
    if (isSpeaking) return stopSpeaking();
    final message = _controller.text;
    final started = await speakText(message);
    if (started && mounted) {
      context.push(RouteNames.typeToSpeechResult, extra: message);
    }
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
          primaryLabel: isSpeaking ? 'Stop' : 'Speak',
          secondaryLabel: 'Clear',
          onPrimary: _speakMessage,
          onSecondary: () {
            stopSpeaking();
            _controller.clear();
          },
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
          message: 'Speech playback was requested for this message.',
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
    return const TwoWayCommunicationScreen();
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

class _TypeToSpeakEditorScreenState extends State<TypeToSpeakEditorScreen>
    with SpeechPlayback {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _speakMessage() async {
    if (isSpeaking) return stopSpeaking();
    await speakText(_controller.text);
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
          primaryLabel: isSpeaking ? 'Stop' : 'Speak',
          secondaryLabel: 'Save phrase',
          onPrimary: _speakMessage,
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
