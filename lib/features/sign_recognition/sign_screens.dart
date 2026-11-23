import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

class SignRecognitionCameraScreen extends StatelessWidget {
  const SignRecognitionCameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Sign Recognition',
      subtitle: 'Integration-ready camera UI for MediaPipe / TFLite models.',
      children: [
        const CameraPlaceholder(
          message: 'Camera preview will appear here when permissions and pipeline are connected.',
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Start recognition',
          secondaryLabel: 'Library',
          onPrimary: () => context.push(RouteNames.recognitionProgress),
          onSecondary: () => context.push(RouteNames.supportedSigns),
        ),
      ],
    );
  }
}

class CameraPermissionScreen extends StatelessWidget {
  const CameraPermissionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Camera Permission',
      children: [
        IntegrationNotice(
          message: 'Grant camera access to use sign recognition and safety monitoring features.',
        ),
        SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Request permission',
          secondaryLabel: 'Not now',
        ),
      ],
    );
  }
}

class RecognitionProgressScreen extends StatelessWidget {
  const RecognitionProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Recognition in Progress',
      children: [
        const LinearProgressIndicator(),
        const SizedBox(height: 20),
        const CameraPlaceholder(),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.recognitionResult),
          child: const Text('Simulate demo result (UI only)'),
        ),
      ],
    );
  }
}

class RecognitionResultScreen extends StatelessWidget {
  const RecognitionResultScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Recognition Result',
      children: [
        const OutputPanel(label: 'Recognized sign (demo)', text: 'Thank you'),
        const SizedBox(height: 12),
        const IntegrationNotice(
          message:
              'Confidence scores are hidden because no model is connected.',
        ),
        const SizedBox(height: 16),
        DemoActionBar(
          primaryLabel: 'Sign to speech',
          secondaryLabel: 'Retry',
          onPrimary: () =>
              context.push(RouteNames.signToSpeech, extra: 'Thank you'),
          onSecondary: () => context.pop(),
        ),
      ],
    );
  }
}

class SignToSpeechResultScreen extends StatelessWidget {
  const SignToSpeechResultScreen({super.key, required this.phrase});

  final String phrase;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Sign to Speech',
      children: [
        OutputPanel(label: 'Recognized phrase', text: phrase),
        const SizedBox(height: 16),
        const IntegrationNotice(
          message: 'TTS engine not connected — phrase was not spoken.',
        ),
      ],
    );
  }
}

class SupportedSignsLibraryScreen extends StatelessWidget {
  const SupportedSignsLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const signs = ['Hello', 'Thank you', 'Help', 'Water', 'Yes', 'No'];
    return SecondaryPage(
      title: 'Supported Signs',
      children: signs
          .map(
            (s) => ListTile(
              title: Text(s),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push(RouteNames.signDetails, extra: s),
            ),
          )
          .toList(),
    );
  }
}

class SignDetailsScreen extends StatelessWidget {
  const SignDetailsScreen({super.key, required this.sign});

  final String sign;

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Sign Details',
      children: [
        AvatarPlaceholder(phrase: sign),
        const SizedBox(height: 16),
        OutputPanel(label: 'Label', text: sign),
      ],
    );
  }
}

class RecognitionHistoryScreen extends StatelessWidget {
  const RecognitionHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const SecondaryPage(
      title: 'Recognition History',
      children: [
        EmptyStateView(
          title: 'No recognition history',
          message: 'Completed recognitions will be listed here.',
        ),
      ],
    );
  }
}
