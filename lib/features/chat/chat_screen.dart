import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/route_names.dart';
import '../../shared/widgets/feature_card.dart';
import '../../shared/widgets/page_heading.dart';
import '../../shared/widgets/signverse_logo.dart';

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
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
          FeatureCard(
            title: 'Two-way Communication',
            subtitle: 'Combine speech, text, and avatar in one flow',
            icon: Icons.podcasts_rounded,
            trailingIcon: Icons.play_arrow_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.communicationSession),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Speech to Text',
            subtitle: 'Hearing person speaks → text appears',
            icon: Icons.mic_rounded,
            trailingIcon: Icons.subtitles_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.speechToText),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Type to Speak',
            subtitle: 'Non-speaking user types → spoken output',
            icon: Icons.keyboard_rounded,
            trailingIcon: Icons.volume_up_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.typeToSpeech),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Sign Recognition',
            subtitle: 'Use the camera to explore sign recognition',
            icon: Icons.sign_language_rounded,
            trailingIcon: Icons.center_focus_strong_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.signRecognitionCamera),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: '3D Sign Avatar',
            subtitle: 'Show a phrase with the sign-language avatar',
            icon: Icons.accessibility_new_rounded,
            trailingIcon: Icons.animation_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.avatar),
          ),
          const SizedBox(height: 14),
          FeatureCard(
            title: 'Speech to Avatar',
            subtitle: 'Convert recognized speech into an avatar flow',
            icon: Icons.record_voice_over_rounded,
            trailingIcon: Icons.animation_rounded,
            animationDelay: d(),
            onTap: () => context.push(RouteNames.speechToAvatar),
          ),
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
