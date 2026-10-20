import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../models/communication_profile.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/feature_card.dart';
import '../../shared/widgets/glass_icon_button.dart';
import '../../shared/widgets/robot_mascot.dart';
import '../../shared/widgets/signverse_logo.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final profile = appState.profile;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: SignVerseLogo(compact: true)),
                      GlassIconButton(
                        icon: Icons.notifications_active_outlined,
                        tooltip: 'Notifications',
                        highlight: true,
                        onPressed: () =>
                            context.push(RouteNames.notificationsCenter),
                      ),
                      const SizedBox(width: 8),
                      GlassIconButton(
                        icon: Icons.account_circle_outlined,
                        tooltip: 'Profile',
                        onPressed: () => context.push(RouteNames.profile),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _WelcomeBanner(userName: appState.userName, profile: profile),
                  const SizedBox(height: 16),
                  const _VoiceCaptureCard(),
                  const SizedBox(height: 24),
                  Row(
                        children: [
                          Icon(
                            Icons.auto_awesome,
                            color: AppColors.primaryBlue.withValues(alpha: 0.9),
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'How would you like to communicate?',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      )
                      .animate()
                      .fadeIn(delay: 200.ms)
                      .slideX(begin: -0.04, end: 0),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 120),
            sliver: SliverList(
              delegate: SliverChildListDelegate(
                _featuresForProfile(context, profile),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _featuresForProfile(
    BuildContext context,
    CommunicationProfile profile,
  ) {
    void go(String route) => context.push(route);
    var delayIndex = 0;
    Duration delay() => Duration(milliseconds: 120 + (delayIndex++ * 70));

    final all = <({bool show, Widget card})>[
      (
        show: true,
        card: FeatureCard(
          title: 'Two-way Communication',
          subtitle: 'Speech, text, and avatar in one session',
          icon: Icons.forum_rounded,
          trailingIcon: Icons.hub_outlined,
          animationDelay: delay(),
          onTap: () => go(RouteNames.communicationSession),
        ),
      ),
      (
        show: profile != CommunicationProfile.hearing,
        card: FeatureCard(
          title: 'Sign Recognition',
          subtitle: 'Camera-based sign detection (integration ready)',
          icon: Icons.camera_enhance_rounded,
          trailingIcon: Icons.center_focus_strong_rounded,
          animationDelay: delay(),
          onTap: () => go(RouteNames.signRecognitionCamera),
        ),
      ),
      (
        show: true,
        card: FeatureCard(
          title: '3D Sign Avatar',
          subtitle: 'Show phrases with sign-language avatar',
          icon: Icons.accessibility_new_rounded,
          trailingIcon: Icons.play_circle_outline_rounded,
          animationDelay: delay(),
          onTap: () => go(RouteNames.avatar),
        ),
      ),
      (
        show: profile != CommunicationProfile.deaf,
        card: FeatureCard(
          title: 'Type to Speak',
          subtitle: 'Type a message and speak it aloud',
          icon: Icons.keyboard_voice_rounded,
          trailingIcon: Icons.volume_up_rounded,
          animationDelay: delay(),
          onTap: () => go(RouteNames.typeToSpeech),
        ),
      ),
      (
        show: true,
        card: FeatureCard(
          title: 'Quick Phrases',
          subtitle: 'Ready-made phrases for daily communication',
          icon: Icons.format_quote_rounded,
          trailingIcon: Icons.bolt_rounded,
          animationDelay: delay(),
          onTap: () => context.go(RouteNames.phrases),
        ),
      ),
      (
        show: true,
        card: FeatureCard(
          title: 'Translation',
          subtitle: 'Translate between supported languages',
          icon: Icons.translate_rounded,
          trailingIcon: Icons.language_rounded,
          animationDelay: delay(),
          onTap: () => go(RouteNames.translationHome),
        ),
      ),
      (
        show: profile != CommunicationProfile.hearing,
        card: FeatureCard(
          title: 'Safety Mode',
          subtitle: 'Environmental hazard awareness',
          icon: Icons.shield_rounded,
          trailingIcon: Icons.radar_rounded,
          accentColor: AppColors.success,
          animationDelay: delay(),
          onTap: () => go(RouteNames.safetyMode),
        ),
      ),
      (
        show: true,
        card: FeatureCard(
          title: 'Emergency SOS',
          subtitle: 'Quick access to emergency assistance',
          icon: Icons.sos_rounded,
          trailingIcon: Icons.emergency_rounded,
          accentColor: AppColors.emergency,
          animationDelay: delay(),
          onTap: () => go(RouteNames.emergencyCenter),
        ),
      ),
      (
        show: profile == CommunicationProfile.hearing,
        card: FeatureCard(
          title: 'Speech to Text',
          subtitle: 'Capture spoken messages as text',
          icon: Icons.mic_rounded,
          trailingIcon: Icons.text_fields_rounded,
          animationDelay: delay(),
          onTap: () => go(RouteNames.speechToText),
        ),
      ),
    ];

    return all
        .where((e) => e.show)
        .map(
          (e) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: e.card,
          ),
        )
        .toList();
  }
}

class _WelcomeBanner extends StatelessWidget {
  const _WelcomeBanner({required this.userName, required this.profile});

  final String userName;
  final CommunicationProfile profile;

  IconData get _profileIcon => switch (profile) {
    CommunicationProfile.deaf => Icons.visibility_rounded,
    CommunicationProfile.nonSpeaking => Icons.chat_bubble_outline_rounded,
    CommunicationProfile.deafNonSpeaking => Icons.front_hand_rounded,
    CommunicationProfile.hearing => Icons.hearing_rounded,
  };

  Color get _profileColor => switch (profile) {
    CommunicationProfile.deaf => AppColors.softIndigo,
    CommunicationProfile.nonSpeaking => AppColors.success,
    CommunicationProfile.deafNonSpeaking => AppColors.primaryBlue,
    CommunicationProfile.hearing => AppColors.warning,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFEBF6FF), Color(0xFFF3EEFF), Color(0xFFFFFFFF)],
            ),
            border: Border.all(
              color: AppColors.primaryBlue.withValues(alpha: 0.15),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryBlue.withValues(alpha: 0.1),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primaryBlue.withValues(alpha: 0.2),
                      AppColors.lightLavender,
                    ],
                  ),
                ),
                child: Icon(
                  _profileIcon,
                  color: AppColors.primaryBlue,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, $userName!',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _profileColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _profileColor.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _profileIcon,
                                size: 15,
                                color: _profileColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                profile.label,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(
                                      color: AppColors.darkNavy,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const RobotMascot(
                size: 64,
                mood: RobotMood.waving,
                animate: false,
                showAura: false,
              ),
            ],
          ),
        )
        .animate()
        .fadeIn(duration: 500.ms)
        .slideY(begin: 0.1, end: 0, curve: Curves.easeOutCubic)
        .shimmer(
          delay: 600.ms,
          duration: 1200.ms,
          color: AppColors.white.withValues(alpha: 0.35),
        );
  }
}

class _VoiceCaptureCard extends StatefulWidget {
  const _VoiceCaptureCard();

  @override
  State<_VoiceCaptureCard> createState() => _VoiceCaptureCardState();
}

class _VoiceCaptureCardState extends State<_VoiceCaptureCard>
    with SingleTickerProviderStateMixin {
  final stt.SpeechToText _speech = stt.SpeechToText();
  late final AnimationController _waveController;
  bool _speechInitialized = false;
  bool _isListening = false;
  bool _isStarting = false;
  String _transcript = '';
  String _statusText = 'Tap the microphone and start speaking';
  double _soundLevel = 0;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    if (_speech.isListening) {
      _speech.cancel();
    }
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_isStarting) return;
    if (_speech.isListening) {
      await _speech.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
          _statusText = _transcript.isEmpty
              ? 'Tap the microphone and start speaking'
              : 'Tap to speak another message';
        });
      }
      return;
    }

    setState(() {
      _isStarting = true;
      _transcript = '';
      _statusText = 'Getting the microphone ready…';
    });

    try {
      if (!_speechInitialized) {
        final available = await _speech.initialize(
          onStatus: _onSpeechStatus,
          onError: _onSpeechError,
        );
        if (!mounted) return;
        if (!available) {
          setState(() {
            _isStarting = false;
            _statusText = 'Speech recognition is unavailable on this device';
          });
          _showMessage(
            'Speech recognition is unavailable. Check your device speech services and microphone permission.',
          );
          return;
        }
        _speechInitialized = true;
      }

      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          setState(() => _transcript = result.recognizedWords);
        },
        onSoundLevelChange: (level) {
          if (!mounted) return;
          setState(() => _soundLevel = level);
        },
        listenOptions: stt.SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: stt.ListenMode.dictation,
        ),
      );
      if (mounted) {
        setState(() {
          _isStarting = false;
          _isListening = _speech.isListening;
          _statusText = _isListening
              ? 'Listening now — speak naturally'
              : 'Tap the microphone and start speaking';
        });
      }
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        _isStarting = false;
        _isListening = false;
        _statusText = 'Could not start speech recognition';
      });
      _showMessage('Could not start speech recognition: $error');
    }
  }

  void _onSpeechStatus(String status) {
    if (!mounted) return;
    if (status == 'listening') {
      setState(() {
        _isListening = true;
        _isStarting = false;
        _statusText = 'Listening now — speak naturally';
      });
    } else if (status == 'done' || status == 'notListening') {
      setState(() {
        _isListening = false;
        _isStarting = false;
        _statusText = _transcript.isEmpty
            ? 'Tap the microphone and start speaking'
            : 'Tap to speak another message';
      });
    }
  }

  void _onSpeechError(SpeechRecognitionError error) {
    if (!mounted) return;
    setState(() {
      _isListening = false;
      _isStarting = false;
      _statusText = 'Speech recognition stopped';
    });
    _showMessage('Speech recognition error: ${error.errorMsg}');
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final waveStrength = _isListening
        ? ((_soundLevel.abs() + 1) / 10).clamp(0.18, 1.0)
        : 0.12;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFEAF5FF), Color(0xFFF2EEFF)],
        ),
        border: Border.all(
          color: AppColors.primaryBlue.withValues(alpha: 0.18),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryBlue.withValues(alpha: 0.1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.graphic_eq_rounded,
                  color: AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Speak with SignVerse',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.darkNavy,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _statusText,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _isListening
                            ? AppColors.primaryBlue
                            : AppColors.secondaryText,
                        fontWeight: _isListening ? FontWeight.w600 : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isListening)
                Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(
                    color: AppColors.emergency,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: 0.1),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.format_quote_rounded,
                  color: AppColors.primaryBlue.withValues(alpha: 0.75),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _transcript.isEmpty
                        ? 'Your spoken words will appear here'
                        : _transcript,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: _transcript.isEmpty
                          ? AppColors.secondaryText
                          : AppColors.darkNavy,
                      fontWeight: _transcript.isEmpty
                          ? FontWeight.w400
                          : FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 38,
            child: AnimatedBuilder(
              animation: _waveController,
              builder: (context, child) => CustomPaint(
                painter: _VoiceWavePainter(
                  phase: _waveController.value * math.pi * 2,
                  strength: waveStrength,
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: _SpeakButton(
              isListening: _isListening,
              isStarting: _isStarting,
              onPressed: _toggleListening,
            ),
          ),
          const SizedBox(height: 3),
          Center(
            child: Text(
              _isListening ? 'TAP TO STOP' : 'TAP TO SPEAK',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: AppColors.secondaryText,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeakButton extends StatelessWidget {
  const _SpeakButton({
    required this.isListening,
    required this.isStarting,
    required this.onPressed,
  });

  final bool isListening;
  final bool isStarting;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final actionLabel = isListening ? 'Stop listening' : 'Start speaking';
    return Semantics(
      button: true,
      label: actionLabel,
      child: SizedBox(
        width: 104,
        height: 104,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: isListening ? 100 : 88,
              height: isListening ? 100 : 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.55),
                border: Border.all(
                  color: AppColors.primaryBlue.withValues(
                    alpha: isListening ? 0.3 : 0.16,
                  ),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(
                      alpha: isListening ? 0.2 : 0.1,
                    ),
                    blurRadius: isListening ? 24 : 16,
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: isStarting ? null : onPressed,
                customBorder: const CircleBorder(),
                child: Ink(
                  width: 74,
                  height: 74,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isListening
                        ? const LinearGradient(
                            colors: [Color(0xFF6485F6), Color(0xFF3898F5)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : AppColors.primaryGradient,
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primaryBlue.withValues(alpha: 0.38),
                        blurRadius: 20,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Center(
                    child: isStarting
                        ? const SizedBox(
                            width: 23,
                            height: 23,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isListening
                                ? Icons.stop_rounded
                                : Icons.mic_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceWavePainter extends CustomPainter {
  const _VoiceWavePainter({required this.phase, required this.strength});

  final double phase;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [
      AppColors.primaryBlue.withValues(alpha: 0.4),
      AppColors.softIndigo.withValues(alpha: 0.3),
      AppColors.electricCyan.withValues(alpha: 0.5),
    ];
    final amplitudes = [0.29, 0.2, 0.13];
    final frequencies = [1.7, 2.4, 3.1];
    final center = size.height / 2;

    for (var index = 0; index < colors.length; index++) {
      final path = Path();
      for (var step = 0; step <= 48; step++) {
        final x = size.width * step / 48;
        final progress = x / size.width;
        final envelope = math.sin(progress * math.pi);
        final y =
            center +
            math.sin(progress * frequencies[index] * math.pi * 2 + phase) *
                size.height *
                amplitudes[index] *
                strength *
                envelope;
        if (step == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[index]
          ..strokeWidth = index == 0 ? 2.8 : 2
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceWavePainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.strength != strength;
}
