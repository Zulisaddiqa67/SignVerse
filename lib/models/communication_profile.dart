enum CommunicationProfile {
  deaf('Deaf', 'Visual communication, sign recognition, and alerts focused.'),
  nonSpeaking(
    'Non-Speaking',
    'Type-to-speak, quick phrases, and avatar support.',
  ),
  deafNonSpeaking(
    'Deaf + Non-Speaking',
    'Full assistive toolkit with visual and typed communication.',
  ),
  hearing(
    'Hearing / Normal',
    'Two-way communication helper and translation support.',
  );

  const CommunicationProfile(this.label, this.description);
  final String label;
  final String description;

  static CommunicationProfile fromKey(String? key) {
    return CommunicationProfile.values.firstWhere(
      (p) => p.name == key,
      orElse: () => CommunicationProfile.deafNonSpeaking,
    );
  }
}

class UserFeatureConfig {
  const UserFeatureConfig({
    required this.signRecognition,
    required this.textToSign,
    required this.textToSpeech,
    required this.speechToText,
    required this.quickPhrases,
    required this.twoWayCommunication,
    required this.chat,
    required this.smartwatch,
    required this.emergencySOS,
    required this.safetyMode,
  });

  final bool signRecognition;
  final bool textToSign;
  final bool textToSpeech;
  final bool speechToText;
  final bool quickPhrases;
  final bool twoWayCommunication;
  final bool chat;
  final bool smartwatch;
  final bool emergencySOS;
  final bool safetyMode;

  static UserFeatureConfig forProfile(CommunicationProfile profile) {
    switch (profile) {
      case CommunicationProfile.deaf:
        return const UserFeatureConfig(
          signRecognition: true,
          textToSign: true,
          textToSpeech: false,
          speechToText: true,
          quickPhrases: true,
          twoWayCommunication: true,
          chat: true,
          smartwatch: true,
          emergencySOS: true,
          safetyMode: true,
        );
      case CommunicationProfile.nonSpeaking:
        return const UserFeatureConfig(
          signRecognition: false,
          textToSign: false,
          textToSpeech: true,
          speechToText: false,
          quickPhrases: true,
          twoWayCommunication: true,
          chat: false,
          smartwatch: true,
          emergencySOS: true,
          safetyMode: true,
        );
      case CommunicationProfile.deafNonSpeaking:
        return const UserFeatureConfig(
          signRecognition: true,
          textToSign: true,
          textToSpeech: true,
          speechToText: true,
          quickPhrases: true,
          twoWayCommunication: true,
          chat: true,
          smartwatch: true,
          emergencySOS: true,
          safetyMode: true,
        );
      case CommunicationProfile.hearing:
        return const UserFeatureConfig(
          signRecognition: true,
          textToSign: true,
          textToSpeech: false,
          speechToText: false,
          quickPhrases: true,
          twoWayCommunication: true,
          chat: false,
          smartwatch: true,
          emergencySOS: true,
          safetyMode: true,
        );
    }
  }

  static Set<String> optionalModulesFor(CommunicationProfile profile) {
    final modules = <String>{'quickPhrases', 'smartwatch'};
    switch (profile) {
      case CommunicationProfile.hearing:
        modules.addAll({'textToSpeech', 'speechToText'});
      case CommunicationProfile.deaf:
        modules.add('textToSpeech');
      case CommunicationProfile.nonSpeaking:
        modules.addAll({'signRecognition', 'textToSign', 'speechToText'});
      case CommunicationProfile.deafNonSpeaking:
        break;
    }
    return modules;
  }

  static bool isOptionalModule(CommunicationProfile profile, String module) =>
      optionalModulesFor(profile).contains(module);

  static const configurableModuleKeys = {
    'signRecognition',
    'textToSign',
    'textToSpeech',
    'speechToText',
    'quickPhrases',
    'smartwatch',
  };

  static UserFeatureConfig withOptionalPreferences(
    CommunicationProfile profile,
    Map<String, bool> preferences,
  ) {
    final optional = optionalModulesFor(profile);
    final defaults = forProfile(profile);
    return defaults.copyWith(
      signRecognition: optional.contains('signRecognition')
          ? preferences['signRecognition']
          : null,
      textToSign: optional.contains('textToSign')
          ? preferences['textToSign']
          : null,
      textToSpeech: optional.contains('textToSpeech')
          ? preferences['textToSpeech']
          : null,
      speechToText: optional.contains('speechToText')
          ? preferences['speechToText']
          : null,
      quickPhrases: preferences['quickPhrases'],
      smartwatch: preferences['smartwatch'],
    );
  }

  Map<String, dynamic> toJson() => {
    'signRecognition': signRecognition,
    'textToSign': textToSign,
    'textToSpeech': textToSpeech,
    'speechToText': speechToText,
    'quickPhrases': quickPhrases,
    'twoWayCommunication': twoWayCommunication,
    'chat': chat,
    'smartwatch': smartwatch,
    'emergencySOS': emergencySOS,
    'safetyMode': safetyMode,
  };

  static UserFeatureConfig fromJson(
    CommunicationProfile profile,
    Map<String, dynamic>? json,
  ) {
    final defaults = forProfile(profile);
    if (json == null) return defaults;
    bool value(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    return UserFeatureConfig(
      signRecognition: value('signRecognition', defaults.signRecognition),
      textToSign: value('textToSign', defaults.textToSign),
      textToSpeech: value('textToSpeech', defaults.textToSpeech),
      speechToText: value('speechToText', defaults.speechToText),
      quickPhrases: value('quickPhrases', defaults.quickPhrases),
      twoWayCommunication: true,
      chat: value('chat', defaults.chat),
      smartwatch: value('smartwatch', defaults.smartwatch),
      emergencySOS: true,
      safetyMode: true,
    );
  }

  UserFeatureConfig copyWith({
    bool? signRecognition,
    bool? textToSign,
    bool? textToSpeech,
    bool? speechToText,
    bool? quickPhrases,
    bool? smartwatch,
  }) {
    return UserFeatureConfig(
      signRecognition: signRecognition ?? this.signRecognition,
      textToSign: textToSign ?? this.textToSign,
      textToSpeech: textToSpeech ?? this.textToSpeech,
      speechToText: speechToText ?? this.speechToText,
      quickPhrases: quickPhrases ?? this.quickPhrases,
      twoWayCommunication: true,
      chat: chat,
      smartwatch: smartwatch ?? this.smartwatch,
      emergencySOS: true,
      safetyMode: true,
    );
  }
}
