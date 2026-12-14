import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../models/communication_profile.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/animated_background.dart';
import '../../shared/widgets/robot_mascot.dart';
import '../../shared/widgets/signverse_logo.dart';

const _onboardingBackground = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.5, 1.0],
    colors: [Color(0xFFE9DEFF), Color(0xFFFCEAF2), Color(0xFFE5EEFF)],
  ),
);

Widget _gradientBtn({
  required String label,
  required VoidCallback? onPressed,
  double height = 60,
}) {
  return Container(
    width: double.infinity,
    height: height,
    decoration: BoxDecoration(
      gradient: onPressed == null
          ? null
          : const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8B6CF7), Color(0xFFA78BFA), Color(0xFFC4B5FD)],
            ),
      color: onPressed == null
          ? AppColors.softPurple.withValues(alpha: 0.4)
          : null,
      borderRadius: BorderRadius.circular(20),
      boxShadow: onPressed == null
          ? null
          : [
              BoxShadow(
                color: AppColors.deepPurple.withValues(alpha: 0.36),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.white.withValues(alpha: 0.2),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ),
      ),
    ),
  );
}

// ─── SplashScreen ────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _navigateNext());
  }

  Future<void> _navigateNext() async {
    final appState = context.read<AppState>();
    await Future<void>.delayed(const Duration(milliseconds: 1800));
    await appState.ready;
    if (!mounted) return;
    final startupMessage = appState.startupError ?? appState.profileLoadError;
    if (appState.loggedIn && !appState.canAccessApp) {
      context.go(RouteNames.emailVerification);
    } else if (appState.loggedIn) {
      if (!appState.onboardingComplete) {
        context.go(RouteNames.profileSelection);
      } else {
        context.go(RouteNames.home);
      }
    } else if (appState.onboardingComplete) {
      context.go(RouteNames.login);
    } else {
      context.go(RouteNames.welcome);
    }
    if (startupMessage != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(startupMessage)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SignVerseLogo(
                        compact: constraints.maxWidth < 420,
                        animate: false,
                      ),
                      const SizedBox(height: 24),
                      Text(
                            'Assistive communication for everyone',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(color: AppColors.secondaryText),
                          )
                          .animate()
                          .fadeIn(delay: 300.ms)
                          .slideY(begin: 0.1, end: 0),
                      const SizedBox(height: 32),
                      const SizedBox(
                        width: 36,
                        height: 36,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.primaryLavender,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── WelcomeScreen ───────────────────────────────────────────────────────────

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _onboardingBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SignVerseLogo(compact: true),
                  const SizedBox(height: 16),
                  const RobotMascot(
                    size: 230,
                    mood: RobotMood.waving,
                    accentColor: AppColors.primaryLavender,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Welcome to SignVerse',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.darkText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'A calm, accessible space for Deaf and non-speaking users to communicate with confidence.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(color: AppColors.secondaryText, height: 1.5),
                  ),
                  const SizedBox(height: 28),
                  _gradientBtn(
                    label: 'Create Account',
                    onPressed: () => context.push(RouteNames.signUp),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    height: 58,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.primaryLavender.withValues(
                          alpha: 0.45,
                        ),
                        width: 1.5,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        onTap: () => context.push(RouteNames.login),
                        borderRadius: BorderRadius.circular(18),
                        splashColor: AppColors.primaryLavender.withValues(
                          alpha: 0.08,
                        ),
                        child: Center(
                          child: Text(
                            'I already have an account',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: AppColors.deepPurple,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── ProfileSelectionScreen ───────────────────────────────────────────────────

class ProfileSelectionScreen extends StatefulWidget {
  const ProfileSelectionScreen({super.key});

  @override
  State<ProfileSelectionScreen> createState() => _ProfileSelectionScreenState();
}

class _ProfileSelectionScreenState extends State<ProfileSelectionScreen> {
  late CommunicationProfile _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final appState = context.read<AppState>();
    _selected = appState.onboardingComplete
        ? appState.profile
        : CommunicationProfile.deafNonSpeaking;
  }

  Future<void> _continue() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final appState = context.read<AppState>();
      final updatingExistingProfile = appState.onboardingComplete;
      try {
        if (updatingExistingProfile) {
          await appState.updateProfile(_selected);
        } else {
          await appState.completeOnboarding(_selected);
        }
      } on TimeoutException {
        _showMessage(
          'Saving your profile timed out. Check your connection and try again.',
        );
        return;
      } on FirebaseException catch (error, stackTrace) {
        debugPrint(
          'Profile selection save failed '
          '(code: ${error.code}, plugin: ${error.plugin}, '
          'message: ${error.message})\n$stackTrace',
        );
        final message = switch (error.code) {
          'unavailable' => 'Could not reach SignVerse. Check your internet connection and try again.',
          'permission-denied' => 'Your profile could not be saved. Please contact support or try again later.',
          'unauthenticated' =>
            'Your session has expired. Please sign in again and retry.',
          _ => 'Your profile could not be saved. Please try again.',
        };
        _showMessage(message);
        return;
      } catch (error, stackTrace) {
        debugPrint('Profile selection save failed: $error\n$stackTrace');
        _showMessage('Your profile could not be saved. Please try again.');
        return;
      }

      if (!mounted) return;
      try {
        if (updatingExistingProfile) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(RouteNames.home);
          }
        } else {
          context.go(RouteNames.permissionsIntro);
        }
      } catch (error, stackTrace) {
        debugPrint('Profile saved, but navigation failed: $error\n$stackTrace');
        _showMessage(
          'Profile saved, but navigation failed. Please return to Home.',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _onboardingBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SignVerseLogo(compact: true),
                          const SizedBox(height: 12),
                          const RobotMascot(
                            size: 160,
                            mood: RobotMood.waving,
                            accentColor: AppColors.primaryLavender,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'How do you prefer to communicate?',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.darkText,
                                  height: 1.1,
                                ),
                          ),
                          const SizedBox(height: 24),
                          ...CommunicationProfile.values.asMap().entries.map((
                            entry,
                          ) {
                            final profile = entry.value;
                            final selected = _selected == profile;
                            final icon = switch (profile) {
                              CommunicationProfile.deaf =>
                                Icons.visibility_rounded,
                              CommunicationProfile.nonSpeaking =>
                                Icons.chat_bubble_outline_rounded,
                              CommunicationProfile.deafNonSpeaking =>
                                Icons.front_hand_rounded,
                              CommunicationProfile.hearing =>
                                Icons.hearing_rounded,
                            };

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.softPurple.withValues(
                                          alpha: 0.18,
                                        )
                                      : Colors.white.withValues(alpha: 0.58),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: selected
                                        ? AppColors.primaryLavender
                                        : AppColors.cardBorder,
                                    width: selected ? 2 : 1,
                                  ),
                                  boxShadow: selected
                                      ? [
                                          BoxShadow(
                                            color: AppColors.primaryLavender
                                                .withValues(alpha: 0.18),
                                            blurRadius: 24,
                                            offset: const Offset(0, 10),
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: _saving
                                        ? null
                                        : () => setState(
                                            () => _selected = profile,
                                          ),
                                    borderRadius: BorderRadius.circular(24),
                                    splashColor: AppColors.primaryLavender
                                        .withValues(alpha: 0.08),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 18,
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 58,
                                            height: 58,
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: selected
                                                    ? [
                                                        AppColors.softPurple,
                                                        AppColors
                                                            .primaryLavender,
                                                      ]
                                                    : [
                                                        AppColors.softPurple
                                                            .withValues(
                                                              alpha: 0.22,
                                                            ),
                                                        AppColors.lightLavender,
                                                      ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                            ),
                                            child: Icon(
                                              icon,
                                              size: 30,
                                              color: selected
                                                  ? AppColors.white
                                                  : AppColors.deepPurple,
                                            ),
                                          ),
                                          const SizedBox(width: 18),
                                          Expanded(
                                            child: Text(
                                              switch (profile) {
                                                CommunicationProfile.deaf =>
                                                  'Deaf',
                                                CommunicationProfile
                                                    .nonSpeaking =>
                                                  'Non-speaking',
                                                CommunicationProfile
                                                    .deafNonSpeaking =>
                                                  'Deaf & non-Speaking',
                                                CommunicationProfile.hearing =>
                                                  'Hearing / Normal',
                                              },
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.darkText,
                                                  ),
                                            ),
                                          ),
                                          if (selected)
                                            Container(
                                              width: 34,
                                              height: 34,
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [
                                                    AppColors.softPurple,
                                                    AppColors.primaryLavender,
                                                  ],
                                                ),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.check_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                            )
                                          else
                                            const SizedBox(width: 34),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 18),
                          const RobotMascot(
                            size: 120,
                            mood: RobotMood.celebrating,
                            accentColor: AppColors.primaryLavender,
                          ),
                          const SizedBox(height: 14),
                          _gradientBtn(
                            label: _saving ? 'Saving profile...' : 'Continue',
                            onPressed: _saving ? null : _continue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── PermissionsIntroScreen ───────────────────────────────────────────────────

class PermissionsIntroScreen extends StatelessWidget {
  const PermissionsIntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _onboardingBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Permissions & accessibility'),
          foregroundColor: AppColors.deepPurple,
        ),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Center(
              child: RobotMascot(
                size: 150,
                mood: RobotMood.listening,
                accentColor: AppColors.primaryLavender,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Your choices stay in your control',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.darkText,
              ),
            ),
            const SizedBox(height: 20),
            _permTile(
              Icons.mic_none,
              'Microphone',
              'For speech-to-text and spoken replies.',
            ),
            _permTile(
              Icons.camera_alt_outlined,
              'Camera',
              'For sign recognition and safety monitoring.',
            ),
            _permTile(
              Icons.location_on_outlined,
              'Location',
              'For emergency sharing when you choose SOS.',
            ),
            _permTile(
              Icons.notifications_outlined,
              'Notifications',
              'For calls, reminders, and hazard alerts.',
            ),
            const SizedBox(height: 24),
            _gradientBtn(
              label: 'Continue',
              onPressed: () => context.go(RouteNames.setupComplete),
            ),
          ],
        ),
      ),
    );
  }

  Widget _permTile(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primaryLavender.withValues(alpha: 0.22),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryLavender.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.softPurple.withValues(alpha: 0.28),
                  AppColors.primaryLavender.withValues(alpha: 0.14),
                ],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.deepPurple),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.darkText,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── SetupCompleteScreen ──────────────────────────────────────────────────────

class SetupCompleteScreen extends StatelessWidget {
  const SetupCompleteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _onboardingBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Spacer(),
                const RobotMascot(
                  size: 210,
                  mood: RobotMood.celebrating,
                  accentColor: AppColors.success,
                ),
                const SizedBox(height: 20),
                Text(
                  "You're all set!",
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.darkText,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'SignVerse is ready. Your profile and preferences are saved on this device.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: AppColors.secondaryText, height: 1.5),
                ),
                const Spacer(),
                _gradientBtn(
                  label: 'Go to Home',
                  onPressed: () => context.go(RouteNames.home),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
