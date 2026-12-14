import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../models/communication_profile.dart';
import '../../services/app_state.dart';
import '../../services/speech_recognition_service.dart';
import '../../shared/widgets/glass_card.dart';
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
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SignVerseLogo(compact: true),
                            const SizedBox(height: 2),
                            Text(
                              'Communication Without Barriers',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: AppColors.secondaryText,
                                    fontSize: 11,
                                  ),
                            ),
                          ],
                        ),
                      ),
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
                  _PersonalizedShortcuts(appState: appState),
                  if (appState.featureConfig.speechToText)
                    const Padding(
                      padding: EdgeInsets.only(top: 14),
                      child: _VoiceCaptureCard(),
                    ),
                  const SizedBox(height: 14),
                  if (appState.featureConfig.smartwatch)
                    _WearableSafetyCard(
                      onTap: () => context.push(RouteNames.smartwatchDashboard),
                    ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

class _PersonalizedShortcuts extends StatelessWidget {
  const _PersonalizedShortcuts({required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    final config = appState.featureConfig;
    final shortcuts = <_HomeShortcut>[
      if (config.signRecognition)
        _HomeShortcut(
          'Sign Recognition',
          Icons.sign_language_rounded,
          RouteNames.signRecognitionCamera,
        ),
      if (config.textToSign)
        _HomeShortcut(
          'Text-to-Sign Avatar',
          Icons.accessibility_new_rounded,
          RouteNames.avatar,
        ),
      if (config.textToSpeech)
        _HomeShortcut(
          'Text to Speak',
          Icons.volume_up_rounded,
          RouteNames.typeToSpeech,
        ),
      if (config.speechToText)
        _HomeShortcut(
          'Speech to Text',
          Icons.mic_rounded,
          RouteNames.speechToText,
        ),
      if (config.quickPhrases)
        _HomeShortcut(
          'Quick Phrases',
          Icons.format_quote_rounded,
          RouteNames.phrases,
        ),
      if (config.twoWayCommunication)
        _HomeShortcut(
          'Two-way Communication',
          Icons.podcasts_rounded,
          RouteNames.communicationSession,
        ),
      _HomeShortcut(
        'Translation',
        Icons.translate_rounded,
        RouteNames.translationHome,
        subtitle: 'English ↔ Urdu',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumns = constraints.maxWidth >= 360;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: shortcuts
              .map(
                (shortcut) => SizedBox(
                  width: twoColumns
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth,
                  child: GlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 13,
                    ),
                    borderRadius: 20,
                    accentColor: AppColors.primaryLavender,
                    onTap: () => context.push(shortcut.route),
                    child: Row(
                      children: [
                        Icon(
                          shortcut.icon,
                          color: AppColors.deepPurple,
                          size: 22,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                shortcut.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: AppColors.darkText,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                              ),
                              if (shortcut.subtitle != null)
                                Text(
                                  shortcut.subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(
                                        color: AppColors.secondaryText,
                                      ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _HomeShortcut {
  const _HomeShortcut(this.title, this.icon, this.route, {this.subtitle});

  final String title;
  final IconData icon;
  final String route;
  final String? subtitle;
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
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF0E9FF), Color(0xFFFFF0F6), Color(0xFFFFFFFF)],
            ),
            border: Border.all(
              color: AppColors.primaryLavender.withValues(alpha: 0.2),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryLavender.withValues(alpha: 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      AppColors.softPurple.withValues(alpha: 0.5),
                      AppColors.blushPink.withValues(alpha: 0.28),
                    ],
                  ),
                ),
                child: Icon(
                  _profileIcon,
                  color: AppColors.deepPurple,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, $userName!',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Your world. Your voice. Your connection.',
                      maxLines: 2,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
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
                                  size: 13,
                                  color: _profileColor,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    profile.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: AppColors.darkText,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const RobotMascot(
                size: 50,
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

class _WearableSafetyCard extends StatelessWidget {
  const _WearableSafetyCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      borderRadius: 24,
      accentColor: AppColors.deepPurple,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.primaryGradient,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryLavender.withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: const Icon(
              Icons.watch_rounded,
              color: AppColors.white,
              size: 25,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Wearable Safety',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.darkText,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Your safety, connected.',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.secondaryText, fontSize: 12),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.secondaryText,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        'Not connected',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.secondaryText,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.deepPurple,
                size: 21,
              ),
              const SizedBox(height: 2),
              Text(
                'Manage',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.deepPurple,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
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
  final SpeechRecognitionService _speech = SpeechRecognitionService();
  late final AnimationController _waveController;
  SpeechInputState _lastSpeechState = SpeechInputState.idle;
  String _statusText = 'Tap the microphone and start speaking';

  bool get _isListening => _speech.isListening;
  bool get _isStarting => _speech.isBusy;
  String get _transcript => _speech.transcript;
  double get _soundLevel => _speech.soundLevel;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _speech.addListener(_onSpeechChanged);
  }

  @override
  void dispose() {
    _waveController.dispose();
    _speech.removeListener(_onSpeechChanged);
    _speech.dispose();
    super.dispose();
  }

  void _onSpeechChanged() {
    if (!mounted) return;
    final state = _speech.state;
    final changed = state != _lastSpeechState;
    _lastSpeechState = state;
    setState(() {
      _statusText = switch (state) {
        SpeechInputState.starting => 'Getting the microphone ready…',
        SpeechInputState.listening => 'Listening now — speak naturally',
        SpeechInputState.processing => 'Processing speech…',
        SpeechInputState.error => 'Speech recognition stopped',
        _ =>
          _transcript.isEmpty
              ? 'Tap the microphone and start speaking'
              : 'Tap to speak another message',
      };
    });
    if (changed && state == SpeechInputState.error) {
      _showMessage(_speech.errorMessage ?? 'Speech recognition failed.');
    }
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF1ECFF), Color(0xFFFFF1F6)],
        ),
        border: Border.all(
          color: AppColors.primaryLavender.withValues(alpha: 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryLavender.withValues(alpha: 0.14),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryLavender.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.graphic_eq_rounded,
                  color: AppColors.deepPurple,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Speak with SIGNVERSE',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.darkText,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Convert your speech into text',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.secondaryText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (_isListening)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.emergency.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppColors.emergency.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Text(
                    'LIVE',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.emergency,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (_isStarting || _isListening || _transcript.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              _statusText,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: _isListening
                    ? AppColors.deepPurple
                    : AppColors.secondaryText,
                fontSize: 11,
              ),
            ),
          ],
          if (_transcript.isNotEmpty) ...[
            const SizedBox(height: 9),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primaryLavender.withValues(alpha: 0.15),
                ),
              ),
              child: Text(
                _transcript,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.darkText,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ),
          ],
          const SizedBox(height: 5),
          SizedBox(
            width: double.infinity,
            height: 30,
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
          const SizedBox(height: 3),
          Center(
            child: _SpeakButton(
              isListening: _isListening,
              isStarting: _isStarting,
              onPressed: _speech.toggle,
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
                fontSize: 10,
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
        width: 88,
        height: 88,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: isListening ? 86 : 78,
              height: isListening ? 86 : 78,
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
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isListening
                        ? const LinearGradient(
                            colors: [
                              AppColors.deepPurple,
                              AppColors.primaryLavender,
                            ],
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
                            size: 30,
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
