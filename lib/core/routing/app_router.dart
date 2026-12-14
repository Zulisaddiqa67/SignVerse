import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/alerts/alerts_screen.dart';
import '../../features/auth/auth_screens.dart';
import '../../features/avatar/avatar_screens.dart';
import '../../features/chat/chat_screen.dart';
import '../../features/communication/communication_screens.dart';
import '../../features/emergency/emergency_screens.dart';
import '../../features/home/home_screen.dart';
import '../../features/notifications/notification_screens.dart';
import '../../features/onboarding/onboarding_screens.dart';
import '../../features/phrases/custom_phrase_screens.dart';
import '../../features/profile/profile_screens.dart';
import '../../features/quick_phrases/quick_phrases_screen.dart';
import '../../features/safety/safety_screens.dart';
import '../../features/settings/settings_screens.dart';
import '../../features/shell/main_shell.dart';
import '../../features/sign_recognition/sign_screens.dart';
import '../../features/smartwatch/smartwatch_screens.dart';
import '../../features/translation/translation_screens.dart';
import '../../services/app_state.dart';
import '../../services/speech_recognition_service.dart';
import '../../services/translation_history_service.dart';
import '../constants/route_names.dart';

GoRouter createAppRouter(AppState appState) {
  return GoRouter(
    initialLocation: RouteNames.splash,
    refreshListenable: appState,
    redirect: (context, state) {
      final location = state.matchedLocation;
      const publicRoutes = {
        RouteNames.splash,
        RouteNames.welcome,
        RouteNames.login,
        RouteNames.signUp,
        RouteNames.forgotPassword,
      };
      const onboardingRoutes = {
        RouteNames.profileSelection,
        RouteNames.permissionsIntro,
        RouteNames.setupComplete,
      };

      if (!appState.initialized) {
        return location == RouteNames.splash ? null : RouteNames.splash;
      }
      if (location == RouteNames.splash) return null;

      if (appState.loggedIn &&
          !appState.emailVerificationChecked &&
          appState.emailVerificationErrorCode == null) {
        if (appState.registrationInProgress && location == RouteNames.signUp) {
          return null;
        }
        return location == RouteNames.login ? null : RouteNames.login;
      }

      if (appState.loggedIn && !appState.canAccessApp) {
        if (appState.registrationInProgress && location == RouteNames.signUp) {
          return null;
        }
        return location == RouteNames.emailVerification
            ? null
            : RouteNames.emailVerification;
      }

      if (!appState.loggedIn) {
        if (publicRoutes.contains(location)) return null;
        return appState.onboardingComplete
            ? RouteNames.login
            : RouteNames.welcome;
      }

      if (location == RouteNames.emailVerification) {
        return appState.onboardingComplete
            ? RouteNames.home
            : RouteNames.profileSelection;
      }

      if (publicRoutes.contains(location)) {
        return appState.onboardingComplete
            ? RouteNames.home
            : RouteNames.profileSelection;
      }
      if (!appState.onboardingComplete &&
          !onboardingRoutes.contains(location)) {
        return RouteNames.profileSelection;
      }
      return null;
    },
    routes: [
      GoRoute(path: RouteNames.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(
        path: RouteNames.welcome,
        builder: (_, _) => const WelcomeScreen(),
      ),
      GoRoute(path: RouteNames.login, builder: (_, _) => const LoginScreen()),
      GoRoute(path: RouteNames.signUp, builder: (_, _) => const SignUpScreen()),
      GoRoute(
        path: RouteNames.forgotPassword,
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: RouteNames.emailVerification,
        builder: (_, _) => const EmailVerificationScreen(),
      ),
      GoRoute(
        path: RouteNames.profileSelection,
        builder: (_, _) => const ProfileSelectionScreen(),
      ),
      GoRoute(
        path: RouteNames.permissionsIntro,
        builder: (_, _) => const PermissionsIntroScreen(),
      ),
      GoRoute(
        path: RouteNames.setupComplete,
        builder: (_, _) => const SetupCompleteScreen(),
      ),

      ShellRoute(
        builder: (_, _, child) => MainShell(child: child),
        routes: [
          GoRoute(path: RouteNames.home, builder: (_, _) => const HomeScreen()),
          GoRoute(path: RouteNames.chat, builder: (_, _) => const ChatScreen()),
          GoRoute(
            path: RouteNames.communicationSession,
            builder: (_, _) => const CommunicationSessionScreen(),
          ),
          GoRoute(
            path: RouteNames.phrases,
            builder: (_, _) => const QuickPhrasesScreen(),
          ),
          GoRoute(
            path: RouteNames.alerts,
            builder: (_, _) => const AlertsScreen(),
          ),
        ],
      ),

      _simple(RouteNames.emergencyCenter, const EmergencyCenterScreen()),
      _simple(RouteNames.profile, const ProfileScreen()),
      _simple(RouteNames.settings, const SettingsScreen()),
      _simple(
        RouteNames.accessibilitySettings,
        const AccessibilitySettingsScreen(),
      ),
      _simple(RouteNames.languageSettings, const LanguageSettingsScreen()),
      _simple(RouteNames.privacyPermissions, const PrivacyPermissionsScreen()),
      _simple(RouteNames.about, const AboutScreen()),
      _simple(RouteNames.help, const HelpScreen()),

      _simple(RouteNames.speechToText, const SpeechToTextScreen()),
      GoRoute(
        path: RouteNames.speechToTextLive,
        builder: (_, state) {
          final extra = state.extra;
          return SpeechToTextLiveScreen(
            speech: extra is SpeechRecognitionService ? extra : null,
          );
        },
      ),
      _simple(RouteNames.speechToAvatar, const SpeechToAvatarScreen()),
      _simple(RouteNames.typeToSpeech, const TypeToSpeechScreen()),
      GoRoute(
        path: RouteNames.typeToSpeechResult,
        builder: (_, state) =>
            TypeToSpeechResultScreen(message: state.extra as String? ?? ''),
      ),
      _simple(
        RouteNames.communicationHistory,
        const CommunicationHistoryScreen(),
      ),
      _simple(RouteNames.messageDetails, const MessageDetailsScreen()),

      _simple(
        RouteNames.signRecognitionCamera,
        const SignRecognitionCameraScreen(),
      ),
      _simple(RouteNames.cameraPermission, const CameraPermissionScreen()),
      _simple(
        RouteNames.recognitionProgress,
        const RecognitionProgressScreen(),
      ),
      _simple(RouteNames.recognitionResult, const RecognitionResultScreen()),
      GoRoute(
        path: RouteNames.signToSpeech,
        builder: (_, state) =>
            SignToSpeechResultScreen(phrase: state.extra as String? ?? ''),
      ),
      _simple(RouteNames.supportedSigns, const SupportedSignsLibraryScreen()),
      GoRoute(
        path: RouteNames.signDetails,
        builder: (_, state) =>
            SignDetailsScreen(sign: state.extra as String? ?? 'Sign'),
      ),
      _simple(RouteNames.recognitionHistory, const RecognitionHistoryScreen()),

      _simple(RouteNames.avatar, const AvatarScreen()),
      _simple(
        RouteNames.avatarPhraseSelection,
        const AvatarPhraseSelectionScreen(),
      ),
      GoRoute(
        path: RouteNames.avatarPlayback,
        builder: (_, state) =>
            AvatarPlaybackScreen(phrase: state.extra as String? ?? 'Hello'),
      ),
      _simple(RouteNames.avatarSettings, const AvatarSettingsScreen()),

      _simple(RouteNames.typeToSpeakEditor, const TypeToSpeakEditorScreen()),
      _simple(RouteNames.quickCommunication, const QuickCommunicationScreen()),
      _simple(RouteNames.customPhrases, const CustomPhrasesScreen()),
      _simple(RouteNames.savedPhrases, const SavedPhrasesScreen()),
      _simple(RouteNames.phraseCategories, const PhraseCategoriesScreen()),

      _simple(RouteNames.translationHome, const TranslationHomeScreen()),
      GoRoute(
        path: RouteNames.languageSelection,
        builder: (_, state) => LanguageSelectionScreen(
          languages: state.extra is List<String>
              ? state.extra! as List<String>
              : const ['English', 'Urdu', 'Arabic', 'Spanish', 'French'],
        ),
      ),
      GoRoute(
        path: RouteNames.translationResults,
        builder: (_, state) => TranslationResultsScreen(
          entry: state.extra as TranslationHistoryEntry,
        ),
      ),
      _simple(RouteNames.translationHistory, const TranslationHistoryScreen()),

      _simple(
        RouteNames.smartwatchDashboard,
        const SmartwatchDashboardScreen(),
      ),
      _simple(RouteNames.pairSmartwatch, const PairSmartwatchScreen()),
      _simple(RouteNames.connectedDevice, const ConnectedDeviceScreen()),
      _simple(
        RouteNames.smartwatchNotifications,
        const SmartwatchNotificationSettingsScreen(),
      ),
      _simple(RouteNames.hapticAlerts, const HapticAlertSettingsScreen()),

      _simple(RouteNames.safetyMode, const SafetyModeScreen()),
      _simple(RouteNames.hazardDetection, const HazardDetectionScreen()),
      _simple(RouteNames.hazardAlert, const HazardAlertScreen()),
      _simple(RouteNames.cameraSafetyStatus, const CameraSafetyStatusScreen()),
      _simple(RouteNames.soundAlertSettings, const SoundAlertSettingsScreen()),

      _simple(RouteNames.sosConfirmation, const EmergencyCenterScreen()),
      _simple(RouteNames.sosActive, const SosActiveScreen()),
      _simple(RouteNames.emergencyContacts, const EmergencyContactsScreen()),
      _simple(RouteNames.locationSharing, const LocationSharingScreen()),
      _simple(RouteNames.emergencyHistory, const EmergencyHistoryScreen()),

      _simple(
        RouteNames.notificationsCenter,
        const NotificationsCenterScreen(),
      ),
      _simple(RouteNames.incomingCallAlert, const IncomingCallAlertScreen()),
      _simple(RouteNames.reminderDetails, const ReminderDetailsScreen()),
      _simple(RouteNames.addEditReminder, const AddEditReminderScreen()),
      _simple(RouteNames.alertPreferences, const AlertPreferencesScreen()),

      _simple(RouteNames.profileDetails, const ProfileDetailsScreen()),
      _simple(RouteNames.editProfile, const EditProfileScreen()),
      _simple(
        RouteNames.communicationPreferences,
        const CommunicationPreferencesScreen(),
      ),
      _simple(RouteNames.textSize, const TextSizeScreen()),
      _simple(RouteNames.highContrast, const HighContrastScreen()),
      _simple(
        RouteNames.notificationSettings,
        const NotificationSettingsScreen(),
      ),
      _simple(
        RouteNames.cameraMicPermissions,
        const CameraMicPermissionsScreen(),
      ),
      _simple(RouteNames.locationSettings, const LocationSettingsScreen()),
      _simple(
        RouteNames.smartwatchPreferences,
        const SmartwatchPreferencesScreen(),
      ),
      _simple(
        RouteNames.emergencyPreferences,
        const EmergencyPreferencesScreen(),
      ),
      _simple(RouteNames.privacySettings, const PrivacySettingsScreen()),
      _simple(RouteNames.helpSupport, const HelpSupportScreen()),
    ],
  );
}

GoRoute _simple(String path, Widget child) {
  return GoRoute(path: path, builder: (_, _) => child);
}
