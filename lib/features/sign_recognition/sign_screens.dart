import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../models/hand_landmark_frame.dart';
import '../../services/tts_service.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';
import 'sentence/sentence_panel.dart';
import 'sign_recognition_controller.dart';

class SignRecognitionCameraScreen extends StatefulWidget {
  const SignRecognitionCameraScreen({super.key});

  @override
  State<SignRecognitionCameraScreen> createState() =>
      _SignRecognitionCameraScreenState();
}

class _SignRecognitionCameraScreenState
    extends State<SignRecognitionCameraScreen>
    with WidgetsBindingObserver {
  bool _permissionChecked = false;
  bool _restartAfterForeground = false;

  /// Cached in initState: looking up providers in dispose() is not allowed,
  /// and previously made the camera keep "running" after leaving the screen.
  late final SignRecognitionController _controller;

  @override
  void initState() {
    super.initState();
    _controller = context.read<SignRecognitionController>();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _requestPermission();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    // 'inactive' also fires for the notification shade and permission dialogs,
    // so the camera is only released when the app is really in the background.
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      if (controller.isRunning || controller.isStarting) {
        _restartAfterForeground = true;
        unawaited(controller.stop());
      }
    } else if (state == AppLifecycleState.resumed &&
        _restartAfterForeground &&
        mounted) {
      _restartAfterForeground = false;
      unawaited(
        controller.requestCameraPermission().then((granted) {
          if (granted && mounted) return controller.start();
        }),
      );
    }
  }

  Future<void> _requestPermission() async {
    final granted = await _controller.requestCameraPermission();
    if (!mounted) return;
    setState(() => _permissionChecked = true);
    if (!granted) return;
  }

  Future<void> _toggleCamera() async {
    final controller = _controller;
    if (controller.isRunning) {
      await controller.stop();
    } else if (await controller.requestCameraPermission()) {
      await controller.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.onCameraViewDisposed());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<SignRecognitionController>(
      builder: (context, controller, _) {
        final prediction = controller.recognition;
        final result = controller.displayedResult;
        final isSentenceMode = controller.isSentenceMode;
        final isWordMode = controller.nativeMode == RecognitionMode.word.name;
        final recognitionStatus = switch (prediction?.status) {
          'no_hand_detected' =>
            isWordMode
                ? 'No hand detected. Raise your hands and perform one word sign, then lower them.'
                : 'No hand detected. Show one alphabet sign to the camera.',
          'analyzing' => prediction?.message ?? 'Analyzing sign...',
          'collecting' =>
            'Recording sign (${((prediction?.elapsedMs ?? 0) / 1000).toStringAsFixed(1)} s)... '
                '${isSentenceMode ? 'hold still or lower your hands' : 'lower your hands'} when finished.',
          'not_recognized' =>
            prediction?.message ?? 'Sign not recognized. Please try again.',
          'model_error' =>
            'Recognition model unavailable: ${prediction?.message ?? 'unknown error'}',
          'recognized' => 'Sign recognized',
          _ =>
            controller.handCount == 0
                ? 'No hand detected'
                : 'Hand detected — waiting for recognition',
        };
        final statusText =
            controller.errorMessage ??
            (controller.handCount == 0 ? 'No hand detected' : 'Hand detected');
        return SecondaryPage(
          title: 'Sign Recognition',
          subtitle: 'Live hand landmark detection',
          children: [
            // The page is a ListView, which destroys children scrolled off
            // screen. Without keep-alive, scrolling down closed the camera.
            _KeepAlive(
              child: SizedBox(
                height: 360,
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: controller.isPermissionGranted
                      ? AndroidView(
                          viewType: 'signverse/hand_camera',
                          hitTestBehavior: PlatformViewHitTestBehavior.opaque,
                          creationParamsCodec: StandardMessageCodec(),
                          onPlatformViewCreated: (_) =>
                              controller.onCameraViewCreated(),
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
            ),
            const SizedBox(height: 12),
            DemoActionBar(
              primaryLabel: !controller.isViewReady
                  ? 'Preparing camera...'
                  : controller.isStarting
                  ? 'Starting camera...'
                  : controller.isStopping
                  ? 'Stopping camera...'
                  : controller.isRunning
                  ? 'Stop camera'
                  : 'Start camera',
              secondaryLabel: controller.isSwitching
                  ? 'Switching camera...'
                  : 'Switch camera',
              onPrimary: controller.isCameraBusy || !controller.isViewReady
                  ? null
                  : () => unawaited(_toggleCamera()),
              onSecondary: controller.isCameraBusy || !controller.isRunning
                  ? null
                  : () => unawaited(controller.switchCamera()),
            ),
            const SizedBox(height: 12),
            OutputPanel(label: 'Camera status', text: statusText),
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
                ButtonSegment(
                  value: RecognitionMode.sentence,
                  label: Text('Sentence'),
                  icon: Icon(Icons.notes),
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
            if (result != null) ...[
              const SizedBox(height: 8),
              _RecognizedSignCard(result: result),
            ],
            if (isSentenceMode) ...[
              const SizedBox(height: 8),
              SentencePanel(
                output: controller.sentenceOutput,
                input: controller.sentenceInput,
                onInputChanged: (input) =>
                    unawaited(controller.setSentenceInput(input)),
                canEndWord: controller.sentence.hasOpenSpelledWord,
                canUndo: !controller.sentence.isEmpty,
                onUndo: controller.undoSentence,
                onClear: controller.clearSentence,
                onEndWord: controller.endWord,
                onSpeakUrdu: () =>
                    unawaited(controller.speakSentence(SpeechLanguage.urdu)),
                onSpeakEnglish: () =>
                    unawaited(controller.speakSentence(SpeechLanguage.english)),
                onSend: () {
                  final output = controller.sentenceOutput;
                  context.push(
                    RouteNames.signToSpeech,
                    extra: '${output.urdu}\n${output.english}',
                  );
                },
                isSpeaking: controller.isSpeaking,
                speechMessage: controller.speechMessage,
                templatesError: controller.templatesError,
              ),
            ],
            const SizedBox(height: 8),
            ExpansionTile(
              key: const Key('data-collection-tile'),
              title: const Text('Collect training data'),
              subtitle: Text(
                controller.isRecording
                    ? 'Recording...'
                    : 'Record labelled landmarks with this camera',
              ),
              leading: Icon(
                Icons.fiber_manual_record,
                color: controller.isRecording ? Colors.red : null,
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [DataCollectionPanel(controller: controller)],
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

/// Keeps [child] alive inside a lazily built list (see the camera preview).
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _RecognizedSignCard extends StatelessWidget {
  const _RecognizedSignCard({required this.result});

  final RecognitionPrediction result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              result.mode == 'word'
                  ? 'Recognized PSL word'
                  : 'Recognized PSL letter',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Text(
              result.urduLabel ?? '',
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall,
            ),
            const SizedBox(height: 4),
            Text(
              result.englishLabel ?? '',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          ],
        ),
      ),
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

class SignToSpeechResultScreen extends StatefulWidget {
  const SignToSpeechResultScreen({super.key, required this.phrase, this.tts});

  final String phrase;

  /// Injected in tests; the app uses the device text-to-speech engine.
  final TtsService? tts;

  @override
  State<SignToSpeechResultScreen> createState() =>
      _SignToSpeechResultScreenState();
}

class _SignToSpeechResultScreenState extends State<SignToSpeechResultScreen> {
  late final TtsService _tts = widget.tts ?? TtsService();
  bool _speaking = false;
  String? _message;

  /// A sentence arrives as 'Urdu\nEnglish'; each line is spoken in its own script.
  List<String> get _lines => widget.phrase
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  String get _urdu => _lines.where(containsUrduScript).join(' ');
  String get _english =>
      _lines.where((line) => !containsUrduScript(line)).join(' ');

  Future<void> _speak(String text, SpeechLanguage language) async {
    setState(() {
      _speaking = true;
      _message = null;
    });
    final outcome = await _tts.speak(text, language);
    if (!mounted) return;
    setState(() {
      _speaking = false;
      _message = TtsService.describe(outcome, language);
    });
  }

  @override
  void dispose() {
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urdu = _urdu;
    final english = _english;
    return SecondaryPage(
      title: 'Sign to Speech',
      children: [
        if (urdu.isNotEmpty) ...[
          Text('Urdu', style: Theme.of(context).textTheme.labelLarge),
          Text(
            urdu,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
        ],
        if (english.isNotEmpty) OutputPanel(label: 'English', text: english),
        if (urdu.isEmpty && english.isEmpty)
          const OutputPanel(label: 'Recognized phrase', text: ''),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('speak-urdu'),
              onPressed: urdu.isEmpty || _speaking
                  ? null
                  : () => _speak(urdu, SpeechLanguage.urdu),
              icon: const Icon(Icons.volume_up),
              label: const Text('Speak Urdu'),
            ),
            FilledButton.tonalIcon(
              key: const Key('speak-english'),
              onPressed: english.isEmpty || _speaking
                  ? null
                  : () => _speak(english, SpeechLanguage.english),
              icon: const Icon(Icons.volume_up_outlined),
              label: const Text('Speak English'),
            ),
          ],
        ),
        if (_message != null) ...[
          const SizedBox(height: 12),
          IntegrationNotice(message: _message!),
        ],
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
