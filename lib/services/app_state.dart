import 'package:flutter/foundation.dart';

import '../models/communication_profile.dart';
import '../models/emergency_contact.dart';
import 'preferences_service.dart';

class AppState extends ChangeNotifier {
  AppState(this._prefs);

  final PreferencesService _prefs;

  bool _initialized = false;
  bool onboardingComplete = false;
  bool loggedIn = false;
  CommunicationProfile profile = CommunicationProfile.deafNonSpeaking;
  String userName = 'Friend';
  Set<String> favoritePhraseIds = {};
  List<Map<String, dynamic>> customPhrases = [];
  List<EmergencyContact> emergencyContacts = [];
  bool highContrast = false;
  double textScale = 1.0;

  bool get initialized => _initialized;

  Future<void> initialize() async {
    onboardingComplete = await _prefs.isOnboardingComplete();
    loggedIn = await _prefs.isLoggedIn();
    profile = CommunicationProfile.fromKey(await _prefs.getProfileKey());
    userName = await _prefs.getUserName();
    favoritePhraseIds = await _prefs.getFavoritePhraseIds();
    customPhrases = await _prefs.getCustomPhrases();
    final contactsRaw = await _prefs.getEmergencyContacts();
    emergencyContacts = contactsRaw.map(EmergencyContact.fromJson).toList();
    _initialized = true;
    notifyListeners();
  }

  Future<void> completeOnboarding(CommunicationProfile selected) async {
    profile = selected;
    onboardingComplete = true;
    await _prefs.setProfileKey(selected.name);
    await _prefs.setOnboardingComplete(true);
    notifyListeners();
  }

  Future<void> login({required String email, required String name}) async {
    loggedIn = true;
    userName = name.isNotEmpty ? name : email.split('@').first;
    await _prefs.setLoggedIn(true);
    await _prefs.setUserName(userName);
    notifyListeners();
  }

  Future<void> logout() async {
    loggedIn = false;
    await _prefs.clearSession();
    notifyListeners();
  }

  Future<void> toggleFavorite(String phraseId) async {
    if (favoritePhraseIds.contains(phraseId)) {
      favoritePhraseIds.remove(phraseId);
    } else {
      favoritePhraseIds.add(phraseId);
    }
    await _prefs.setFavoritePhraseIds(favoritePhraseIds);
    notifyListeners();
  }

  Future<void> saveCustomPhrases() async {
    await _prefs.setCustomPhrases(customPhrases);
    notifyListeners();
  }

  Future<void> saveEmergencyContacts() async {
    await _prefs.setEmergencyContacts(
      emergencyContacts.map((c) => c.toJson()).toList(),
    );
    notifyListeners();
  }

  void setTextScale(double scale) {
    textScale = scale;
    notifyListeners();
  }

  void setHighContrast(bool value) {
    highContrast = value;
    notifyListeners();
  }
}
