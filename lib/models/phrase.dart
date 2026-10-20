import 'package:flutter/material.dart';

enum PhraseCategory {
  greetings('Greetings', Icons.waving_hand_outlined),
  needs('Needs', Icons.help_outline),
  university('University', Icons.school_outlined),
  shopping('Shopping', Icons.shopping_bag_outlined),
  medical('Medical', Icons.medical_services_outlined),
  yesNo('Yes/No', Icons.check_circle_outline);

  const PhraseCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

class Phrase {
  const Phrase({
    required this.id,
    required this.title,
    required this.category,
    this.icon = Icons.chat_bubble_outline,
  });

  final String id;
  final String title;
  final PhraseCategory category;
  final IconData icon;
}
