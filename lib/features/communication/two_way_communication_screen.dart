import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../services/speech_recognition_service.dart';
import '../../services/text_to_speech_service.dart';
import '../../shared/widgets/secondary_page.dart';
import '../../shared/widgets/settings_widgets.dart';

enum _CommunicationMode { textToSign, signToText }

class TwoWayCommunicationScreen extends StatefulWidget {
  const TwoWayCommunicationScreen({super.key});

  @override
  State<TwoWayCommunicationScreen> createState() =>
      _TwoWayCommunicationScreenState();
}

class _TwoWayCommunicationScreenState extends State<TwoWayCommunicationScreen> {
  final _messageController = TextEditingController();
  final _speech = SpeechRecognitionService();
  final _tts = TextToSpeechService();
  _CommunicationMode _mode = _CommunicationMode.textToSign;
  SpeechInputState _lastSpeechState = SpeechInputState.idle;
  bool _isSpeaking = false;
  String _speechStatus = 'Type a message or use the microphone.';

  bool get _isListening => _speech.isListening;
  bool get _isStarting => _speech.isBusy;

  @override
  void initState() {
    super.initState();
    _speech.addListener(_onSpeechChanged);
    unawaited(
      _tts.initialize().catchError((Object error) {
        debugPrint('Text-to-speech initialization failed: $error');
      }),
    );
    _tts.configureHandlers(
      onStart: () {
        if (!mounted) return;
        setState(() {
          _isSpeaking = true;
          _tts.markSpeaking(true);
          _speechStatus = 'Speaking message.';
        });
      },
      onComplete: () {
        if (!mounted) return;
        setState(() {
          _isSpeaking = false;
          _tts.markSpeaking(false);
          _speechStatus = 'Playback complete.';
        });
      },
      onError: (message) {
        if (!mounted) return;
        setState(() {
          _isSpeaking = false;
          _tts.markSpeaking(false);
          _speechStatus = 'Playback stopped because of an error.';
        });
        _showMessage('Text-to-speech error: $message');
      },
    );
  }

  Future<void> _selectMode(_CommunicationMode mode) async {
    if (_isStarting) return;
    if (_tts.isSpeaking) await _tts.stop();
    if (_isListening) await _speech.stop();
    if (!mounted) return;
    setState(() {
      _mode = mode;
      _isSpeaking = false;
    });
  }

  @override
  void dispose() {
    unawaited(_tts.dispose());
    _speech.removeListener(_onSpeechChanged);
    _messageController.dispose();
    _speech.dispose();
    super.dispose();
  }

  Future<void> _toggleSpeechInput() async {
    // Do not let the microphone record the app's own voice.
    if (!_isListening) await _tts.stop();
    if (!mounted) return;
    if (_isSpeaking) setState(() => _isSpeaking = false);
    await _speech.toggle();
  }

  void _onSpeechChanged() {
    if (!mounted) return;
    final state = _speech.state;
    final changed = state != _lastSpeechState;
    _lastSpeechState = state;
    final transcript = _speech.transcript;
    setState(() {
      if (transcript.isNotEmpty &&
          (_isListening ||
              _isStarting ||
              (changed && state == SpeechInputState.success)) &&
          transcript != _messageController.text) {
        _messageController.value = TextEditingValue(
          text: transcript,
          selection: TextSelection.collapsed(offset: transcript.length),
        );
      }
      if (changed) {
        _speechStatus = switch (state) {
          SpeechInputState.idle => 'Speech input stopped.',
          SpeechInputState.starting => 'Requesting microphone access…',
          SpeechInputState.listening => 'Listening. Speak your message.',
          SpeechInputState.processing => 'Processing speech…',
          SpeechInputState.success => 'Speech recognized.',
          SpeechInputState.error => 'Speech recognition stopped.',
        };
      }
    });
    if (changed && state == SpeechInputState.error) {
      _showMessage(_speech.errorMessage ?? 'Speech recognition failed.');
    }
  }

  Future<void> _togglePlayback() async {
    if (_isSpeaking || _tts.isSpeaking) {
      await _tts.stop();
      if (!mounted) return;
      setState(() {
        _isSpeaking = false;
        _speechStatus = 'Playback stopped.';
      });
      return;
    }

    final text = _messageController.text;
    if (text.trim().isEmpty) {
      _showMessage('Enter text before using playback.');
      return;
    }

    if (_isListening || _isStarting) await _speech.cancel();
    if (!mounted) return;
    setState(() => _speechStatus = 'Preparing playback…');
    try {
      await _tts.speak(text);
      if (mounted) {
        setState(() {
          _speechStatus = 'Playback requested.';
        });
      }
    } on TextToSpeechVoiceUnavailableException catch (error) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
          _speechStatus = '${error.language} voice unavailable.';
        });
      }
      _showMessage(error.toString());
    } on TextToSpeechEngineUnavailableException catch (error) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
          _speechStatus = 'Text-to-speech is unavailable.';
        });
      }
      _showMessage(error.toString());
    } on ArgumentError {
      _showMessage('Enter text before using playback.');
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _isSpeaking = false;
          _speechStatus = 'Playback failed.';
        });
      }
      _showMessage(error.toString());
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return SecondaryPage(
      title: 'Two-way Communication',
      subtitle: 'Choose a direction to communicate.',
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    _modeChip(
                      label: 'Text / Speech to Sign',
                      mode: _CommunicationMode.textToSign,
                    ),
                    _modeChip(
                      label: 'Sign to Text / Speech',
                      mode: _CommunicationMode.signToText,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (_mode == _CommunicationMode.textToSign)
                  _buildTextToSignMode(context)
                else
                  _buildSignToTextMode(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _modeChip({required String label, required _CommunicationMode mode}) {
    final selected = _mode == mode;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: true,
      selectedColor: AppColors.softPurple.withValues(alpha: 0.45),
      labelStyle: TextStyle(
        color: selected ? AppColors.deepPurple : AppColors.darkText,
        fontWeight: FontWeight.w600,
      ),
      onSelected: _isStarting
          ? null
          : (value) {
              if (value) unawaited(_selectMode(mode));
            },
    );
  }

  Widget _buildTextToSignMode(BuildContext context) {
    final hasMessage = _messageController.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _messageController,
          minLines: 3,
          maxLines: 5,
          textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            labelText: 'Your message',
            hintText: 'Type a message to prepare for signing...',
            alignLabelWithHint: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        Text(
          _speechStatus,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppColors.secondaryText),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.tonalIcon(
              onPressed: _isStarting ? null : _toggleSpeechInput,
              icon: _isStarting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(_isListening ? Icons.stop_rounded : Icons.mic_rounded),
              label: Text(_isListening ? 'Stop microphone' : 'Use microphone'),
            ),
            OutlinedButton.icon(
              onPressed: hasMessage
                  ? () {
                      unawaited(_speech.cancel());
                      unawaited(_tts.stop());
                      _messageController.clear();
                      setState(() {
                        _isSpeaking = false;
                        _speechStatus = 'Message cleared.';
                      });
                    }
                  : null,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Clear'),
            ),
            OutlinedButton.icon(
              onPressed: _togglePlayback,
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('Playback'),
            ),
            FilledButton.icon(
              onPressed: null,
              icon: const Icon(Icons.sign_language_rounded),
              label: const Text('Convert'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const AvatarPlaceholder(),
        const SizedBox(height: 12),
        const IntegrationNotice(
          message: 'The signing avatar is not connected yet. No animation is simulated.',
        ),
      ],
    );
  }

  Widget _buildSignToTextMode(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CameraPlaceholder(
          message: 'Camera preview will be available when camera access and a recognition engine are connected.',
        ),
        const SizedBox(height: 12),
        const IntegrationNotice(
          message: 'Sign recognition is not connected. No camera frames are processed and no sample transcript is generated.',
        ),
        const SizedBox(height: 16),
        const OutputPanel(label: 'Recognized text', text: ''),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start recognition'),
            ),
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.stop_rounded),
              label: const Text('Stop recognition'),
            ),
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.volume_up_rounded),
              label: const Text('Play speech'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const IntegrationNotice(
          message: 'Camera access and the sign-recognition model are not available in this project yet.',
        ),
      ],
    );
  }
}
