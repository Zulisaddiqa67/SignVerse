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
