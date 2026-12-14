import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:signverse/features/settings/settings_screens.dart';
import 'package:signverse/models/communication_profile.dart';
import 'package:signverse/services/app_state.dart';
import 'package:signverse/services/preferences_service.dart';

class _FakeAppState extends AppState {
  _FakeAppState(CommunicationProfile selected) : super(PreferencesService()) {
    profile = selected;
    featureConfig = UserFeatureConfig.forProfile(selected);
  }

  @override
  Future<void> setFeaturePreference(String feature, bool value) async {
    featureConfig = switch (feature) {
      'textToSpeech' => featureConfig.copyWith(textToSpeech: value),
      'speechToText' => featureConfig.copyWith(speechToText: value),
      'signRecognition' => featureConfig.copyWith(signRecognition: value),
      'textToSign' => featureConfig.copyWith(textToSign: value),
      'quickPhrases' => featureConfig.copyWith(quickPhrases: value),
      'smartwatch' => featureConfig.copyWith(smartwatch: value),
      _ => featureConfig,
    };
    notifyListeners();
  }
}

void main() {
  testWidgets('Settings lets Hearing users toggle optional speech modules', (
    tester,
  ) async {
    final appState = _FakeAppState(CommunicationProfile.hearing);
    addTearDown(appState.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: appState,
        child: const MaterialApp(home: CommunicationPreferencesScreen()),
      ),
    );

    final textToSpeechTile = find.ancestor(
      of: find.text('Text-to-Speech'),
      matching: find.byType(SwitchListTile),
    );
    await tester.scrollUntilVisible(
      find.text('Text-to-Speech'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<SwitchListTile>(textToSpeechTile).onChanged,
      isNotNull,
    );

    await tester.tap(textToSpeechTile);
    await tester.pumpAndSettle();
    expect(appState.featureConfig.textToSpeech, isTrue);

    await tester.tap(textToSpeechTile);
    await tester.pumpAndSettle();
    expect(appState.featureConfig.textToSpeech, isFalse);
  });
}
