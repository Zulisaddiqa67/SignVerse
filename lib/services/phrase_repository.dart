import 'package:flutter/material.dart';

import '../models/phrase.dart';

class PhraseRepository {
  static const defaultPhrases = [
    Phrase(
      id: 'hello',
      title: 'Hello',
      category: PhraseCategory.greetings,
      icon: Icons.waving_hand_outlined,
    ),
    Phrase(
      id: 'thank_you',
      title: 'Thank you',
      category: PhraseCategory.greetings,
      icon: Icons.favorite_border,
    ),
    Phrase(
      id: 'please',
      title: 'Please',
      category: PhraseCategory.greetings,
      icon: Icons.volunteer_activism_outlined,
    ),
    Phrase(
      id: 'good_morning',
      title: 'Good morning',
      category: PhraseCategory.greetings,
      icon: Icons.wb_sunny_outlined,
    ),
    Phrase(
      id: 'need_help',
      title: 'I need help',
      category: PhraseCategory.needs,
      icon: Icons.help_outline,
    ),
    Phrase(
      id: 'need_water',
      title: 'I need water',
      category: PhraseCategory.needs,
      icon: Icons.water_drop_outlined,
    ),
    Phrase(
      id: 'please_wait',
      title: 'Please wait',
      category: PhraseCategory.needs,
      icon: Icons.hourglass_empty,
    ),
    Phrase(
      id: 'call_family',
      title: 'Call my family',
      category: PhraseCategory.needs,
      icon: Icons.phone_outlined,
    ),
    Phrase(
      id: 'where_class',
      title: 'Where is my class?',
      category: PhraseCategory.university,
      icon: Icons.location_on_outlined,
    ),
    Phrase(
      id: 'assignment',
      title: 'I have a question about the assignment',
      category: PhraseCategory.university,
      icon: Icons.assignment_outlined,
    ),
    Phrase(
      id: 'price',
      title: 'How much does this cost?',
      category: PhraseCategory.shopping,
      icon: Icons.attach_money,
    ),
    Phrase(
      id: 'receipt',
      title: 'Can I have a receipt?',
      category: PhraseCategory.shopping,
      icon: Icons.receipt_long_outlined,
    ),
    Phrase(
      id: 'feel_pain',
      title: 'I feel pain here',
      category: PhraseCategory.medical,
      icon: Icons.healing_outlined,
    ),
    Phrase(
      id: 'medicine',
      title: 'I need my medicine',
      category: PhraseCategory.medical,
      icon: Icons.medication_outlined,
    ),
    Phrase(
      id: 'yes',
      title: 'Yes',
      category: PhraseCategory.yesNo,
      icon: Icons.check,
    ),
    Phrase(
      id: 'no',
      title: 'No',
      category: PhraseCategory.yesNo,
      icon: Icons.close,
    ),
    Phrase(
      id: 'maybe',
      title: 'Maybe',
      category: PhraseCategory.yesNo,
      icon: Icons.help_outline,
    ),
  ];

  List<Phrase> getAll() => defaultPhrases;

  List<Phrase> byCategory(PhraseCategory category) =>
      defaultPhrases.where((p) => p.category == category).toList();
}
