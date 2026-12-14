import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/feature_card.dart';
import '../../shared/widgets/page_heading.dart';
import '../../shared/widgets/signverse_logo.dart';
import '../../services/app_state.dart';
import '../../models/communication_profile.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    var config = UserFeatureConfig.forProfile(
      CommunicationProfile.deafNonSpeaking,
    );
    try {
      final appState = context.watch<AppState>();
      config = appState.featureConfig;
    } catch (_) {
      // Standalone tests and previews use the combined profile defaults.
    }
    var i = 0;
    Duration d() => Duration(milliseconds: 100 + (i++ * 80));

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 120),
        children: [
          const SignVerseLogo(),
          const SizedBox(height: 28),
          const PageHeading(
            title: 'Communication Hub',
            subtitle: 'Choose how you want to connect right now.',
            leadingIcon: Icons.forum_rounded,
          ),
          const SizedBox(height: 20),
          if (config.signRecognition)
            FeatureCard(
              title: 'Sign Recognition',
              subtitle: 'Use the camera to explore sign recognition',
              icon: Icons.sign_language_rounded,
              trailingIcon: Icons.center_focus_strong_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.signRecognitionCamera),
            ),
          if (config.signRecognition) const SizedBox(height: 14),
          if (config.textToSign)
            FeatureCard(
              title: '3D Sign Avatar',
              subtitle: 'Show a phrase with the sign-language avatar',
              icon: Icons.accessibility_new_rounded,
              trailingIcon: Icons.animation_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.avatar),
            ),
          if (config.textToSign) const SizedBox(height: 14),
          if (config.twoWayCommunication)
            FeatureCard(
              title: 'Two-way Communication',
              subtitle: 'Combine speech, text, and avatar in one flow',
              icon: Icons.podcasts_rounded,
              trailingIcon: Icons.play_arrow_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.communicationSession),
            ),
          if (config.twoWayCommunication) const SizedBox(height: 14),
          if (config.speechToText)
            FeatureCard(
              title: 'Speech to Text',
              subtitle: 'Hearing person speaks → text appears',
              icon: Icons.mic_rounded,
              trailingIcon: Icons.subtitles_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.speechToText),
            ),
          if (config.speechToText) const SizedBox(height: 14),
          if (config.textToSpeech)
            FeatureCard(
              title: 'Type to Speak',
              subtitle: 'Non-speaking user types → spoken output',
              icon: Icons.keyboard_rounded,
              trailingIcon: Icons.volume_up_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.typeToSpeech),
            ),
          if (config.textToSpeech) const SizedBox(height: 14),
          if (config.textToSign)
            FeatureCard(
              title: 'Speech to Avatar',
              subtitle: 'Convert recognized speech into an avatar flow',
              icon: Icons.record_voice_over_rounded,
              trailingIcon: Icons.animation_rounded,
              animationDelay: d(),
              onTap: () => context.push(RouteNames.speechToAvatar),
            ),
          if (config.textToSign) const SizedBox(height: 14),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Communication History',
            subtitle: 'Review past sessions and messages',
            icon: Icons.history_rounded,
            trailingIcon: Icons.inventory_2_outlined,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.communicationHistory),
          ),
        ],
      ),
    );
  }
}
