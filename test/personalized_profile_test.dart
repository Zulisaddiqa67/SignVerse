import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/core/constants/route_names.dart';
import 'package:signverse/models/communication_profile.dart';
import 'package:signverse/shared/widgets/signverse_bottom_nav.dart';

void main() {
  test('category defaults match the four communication profiles', () {
    final hearing = UserFeatureConfig.forProfile(CommunicationProfile.hearing);
    expect(hearing.signRecognition, isTrue);
    expect(hearing.textToSign, isTrue);
    expect(hearing.textToSpeech, isFalse);
    expect(hearing.speechToText, isFalse);
    expect(hearing.chat, isFalse);

    final deaf = UserFeatureConfig.forProfile(CommunicationProfile.deaf);
    expect(deaf.signRecognition, isTrue);
    expect(deaf.textToSign, isTrue);
    expect(deaf.textToSpeech, isFalse);
    expect(deaf.speechToText, isTrue);
    expect(deaf.chat, isTrue);

    final nonSpeaking = UserFeatureConfig.forProfile(
      CommunicationProfile.nonSpeaking,
    );
    expect(nonSpeaking.signRecognition, isFalse);
    expect(nonSpeaking.textToSign, isFalse);
    expect(nonSpeaking.textToSpeech, isTrue);
    expect(nonSpeaking.speechToText, isFalse);
    expect(nonSpeaking.chat, isFalse);

    final deafNonSpeaking = UserFeatureConfig.forProfile(
      CommunicationProfile.deafNonSpeaking,
    );
    expect(deafNonSpeaking.signRecognition, isTrue);
    expect(deafNonSpeaking.textToSign, isTrue);
    expect(deafNonSpeaking.textToSpeech, isTrue);
    expect(deafNonSpeaking.speechToText, isTrue);
    expect(deafNonSpeaking.chat, isTrue);
  });

  test('required communication modules stay enabled for every category', () {
    for (final profile in CommunicationProfile.values) {
      final config = UserFeatureConfig.forProfile(profile);
      expect(config.twoWayCommunication, isTrue, reason: profile.label);
      expect(config.emergencySOS, isTrue, reason: profile.label);
      expect(config.safetyMode, isTrue, reason: profile.label);

      final navItems = SignVerseBottomNav.itemsFor(profile, config);
      expect(config.twoWayCommunication, isTrue, reason: profile.label);
      expect(
        navItems.any((item) => item.route == RouteNames.alerts),
        isTrue,
        reason: profile.label,
      );
      expect(navItems, hasLength(4), reason: profile.label);
    }
  });

  test('only category-optional modules accept user overrides', () {
    final hearing = UserFeatureConfig.withOptionalPreferences(
      CommunicationProfile.hearing,
      const {
        'speechToText': true,
        'textToSpeech': true,
        'signRecognition': false,
        'twoWayCommunication': false,
      },
    );
    expect(hearing.speechToText, isTrue);
    expect(hearing.textToSpeech, isTrue);
    expect(hearing.signRecognition, isTrue);
    expect(hearing.twoWayCommunication, isTrue);

    final nonSpeaking = UserFeatureConfig.withOptionalPreferences(
      CommunicationProfile.nonSpeaking,
      const {'signRecognition': true, 'textToSign': true},
    );
    expect(nonSpeaking.signRecognition, isTrue);
    expect(nonSpeaking.textToSign, isTrue);
    expect(nonSpeaking.textToSpeech, isTrue);
  });

  test('category changes preserve only preferences optional in the target', () {
    final deaf = UserFeatureConfig.withOptionalPreferences(
      CommunicationProfile.deaf,
      const {'textToSpeech': true, 'speechToText': false},
    );
    expect(deaf.textToSpeech, isTrue);
    expect(deaf.speechToText, isTrue);

    final hearing = UserFeatureConfig.withOptionalPreferences(
      CommunicationProfile.hearing,
      const {'textToSpeech': true, 'speechToText': true},
    );
    expect(hearing.textToSpeech, isTrue);
    expect(hearing.speechToText, isTrue);
  });
}
