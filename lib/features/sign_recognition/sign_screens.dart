import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';
import 'sign_recognition_controller.dart';

class SignRecognitionCameraScreen extends StatefulWidget {
  const SignRecognitionCameraScreen({super.key});

  @override
  State<SignRecognitionCameraScreen> createState() =>
      _SignRecognitionCameraScreenState();
}

class _SignRecognitionCameraScreenState
    extends State<SignRecognitionCameraScreen> {
  bool _permissionChecked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestPermission();
    });
  }

  Future<void> _requestPermission() async {
    final controller = context.read<SignRecognitionController>();
    final granted = await controller.requestCameraPermission();
    if (!mounted) return;
    setState(() => _permissionChecked = true);
    if (!granted) return;
  }

  @override
  void dispose() {
    final controller = context.read<SignRecognitionController>();
    controller.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SignRecognitionController>(
      builder: (context, controller, _) {
        final prediction = controller.recognition;
        final recognitionStatus = switch (prediction?.status) {
          'no_hand_detected' => 'No Sign Detected',
          'warming_up' =>
            'Collecting word sequence: '
                '${prediction?.collectedFrames ?? 0}/'
                '${prediction?.requiredFrames ?? 32} frames',
          'stabilizing' => 'Stabilizing prediction...',
          'unknown' => 'Unknown Sign',
          'model_error' =>
            'Recognition model unavailable: ${prediction?.message ?? 'unknown error'}',
          'recognized' => 'Sign recognized',
          _ =>
            controller.handCount == 0
                ? 'No Sign Detected'
                : 'Hand detected — waiting for recognition',
        };
        final recognizedLabel = [
          prediction?.urduLabel,
          prediction?.englishLabel,
        ].whereType<String>().where((label) => label.isNotEmpty).join(' — ');
        final statusText =
            controller.errorMessage ??
            (controller.handCount == 0
                ? 'No hand detected'
                : '${controller.handCount} hand${controller.handCount == 1 ? '' : 's'} detected');
        return SecondaryPage(
          title: 'Sign Recognition',
          subtitle: 'Live hand landmark detection',
          children: [
            SizedBox(
              height: 360,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: controller.isPermissionGranted
                    ? AndroidView(
                        viewType: 'signverse/hand_camera',
                        hitTestBehavior: PlatformViewHitTestBehavior.opaque,
                        creationParamsCodec: StandardMessageCodec(),
                        onPlatformViewCreated: (_) {
                          unawaited(controller.start());
                        },
                      )
                    : Container(
                        alignment: Alignment.center,
                        child: Text(
                          _permissionChecked
                              ? 'Camera access is required'
                              : 'Checking camera permission...',
                          textAlign: TextAlign.center,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            OutputPanel(label: 'Landmark status', text: statusText),
            const SizedBox(height: 16),
            SegmentedButton<RecognitionMode>(
              segments: const [
                ButtonSegment(
                  value: RecognitionMode.alphabet,
                  label: Text('Alphabet'),
                  icon: Icon(Icons.abc),
                ),
                ButtonSegment(
                  value: RecognitionMode.word,
                  label: Text('Word'),
                  icon: Icon(Icons.sign_language),
                ),
              ],
              selected: {controller.recognitionMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  unawaited(controller.setRecognitionMode(selection.first));
                }
              },
            ),
            const SizedBox(height: 12),
            OutputPanel(label: 'Recognition status', text: recognitionStatus),
            if (prediction?.status == 'recognized') ...[
              const SizedBox(height: 8),
              OutputPanel(label: 'Recognized PSL sign', text: recognizedLabel),
            ],
            if (prediction?.confidence case final confidence?) ...[
              const SizedBox(height: 8),
              OutputPanel(
                label: 'Confidence (model score)',
                text: '${(confidence * 100).toStringAsFixed(1)}%',
              ),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: controller.clearRecognition,
                icon: const Icon(Icons.clear),
                label: const Text('Clear prediction'),
              ),
            ),
            if (controller.latestFrame != null) ...[
              const SizedBox(height: 8),
              OutputPanel(
                label: 'Frame details',
                text:
                    'Hands: ${controller.handCount}\nInference: ${controller.latestFrame!.inferenceTimeMs} ms\nImage: ${controller.latestFrame!.imageWidth} x ${controller.latestFrame!.imageHeight}',
              ),
            ],
            const SizedBox(height: 16),
            DemoActionBar(
              primaryLabel: controller.isRunning
                  ? 'Stop camera'
                  : 'Start camera',
              secondaryLabel: 'Switch camera',
              onPrimary: controller.isRunning
                  ? controller.stop
                  : () async {
                      if (await controller.requestCameraPermission()) {
                        if (!controller.isRunning) {
                          await controller.start();
                        }
                      }
                    },
              onSecondary: controller.switchCamera,
            ),
            if (controller.errorMessage?.contains('permanently denied') ??
                false) ...[
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: controller.openSettings,
                child: const Text('Open app settings'),
              ),
            ],
          ],
        );
      },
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
        const IntegrationNotice(
          message: 'Predictions are produced only from live MediaPipe landmarks and the trained PSL models.',
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.signRecognitionCamera),
          child: const Text('Open live recognition'),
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
        const IntegrationNotice(
          message: 'No prediction is available on this screen. Start live recognition to see model output.',
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: () => context.push(RouteNames.signRecognitionCamera),
          child: const Text('Open live recognition'),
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

  static final Future<List<Map<String, String>>> _wordLabels =
      _loadWordLabels();

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Supported Signs',
      children: [
        FutureBuilder<List<Map<String, String>>>(
          future: _wordLabels,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return IntegrationNotice(
                message:
                    'Could not load the verified PSL labels: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return Column(
              children: snapshot.data!.map((entry) {
                final urdu = entry['urdu_label']!;
                final english = entry['english_label']!;
                return ListTile(
                  title: Text(urdu, textDirection: TextDirection.rtl),
                  subtitle: Text(english),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    RouteNames.signDetails,
                    extra: '$urdu — $english',
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

Future<List<Map<String, String>>> _loadWordLabels() async {
  final decoded = jsonDecode(
    await rootBundle.loadString('ai_model/models/word_labels.json'),
  );
  final classes = (decoded as Map<String, dynamic>)['classes'] as List<dynamic>;
  return classes
      .map(
        (entry) => (entry as Map<String, dynamic>).map(
          (key, value) => MapEntry(key, value as String),
        ),
      )
      .toList();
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
