import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class PreferencesService {
  static const _onboardingComplete = 'onboarding_complete';
  static const _loggedIn = 'logged_in';
  static const _profile = 'communication_profile';
  static const _favorites = 'favorite_phrases';
  static const _customPhrases = 'custom_phrases';
  static const _emergencyContacts = 'emergency_contacts';
  static const _userName = 'user_name';

  Future<bool> isOnboardingComplete() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingComplete) ?? false;
  }

  Future<void> setOnboardingComplete(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingComplete, value);
  }

  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_loggedIn) ?? false;
  }

  Future<void> setLoggedIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_loggedIn, value);
  }

  Future<String?> getProfileKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_profile);
  }

  Future<void> setProfileKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profile, key);
  }

  Future<Set<String>> getFavoritePhraseIds() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_favorites)?.toSet() ?? {};
  }

  Future<void> setFavoritePhraseIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favorites, ids.toList());
  }

  Future<List<Map<String, dynamic>>> getCustomPhrases() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customPhrases);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> setCustomPhrases(List<Map<String, dynamic>> phrases) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customPhrases, jsonEncode(phrases));
  }

  Future<List<Map<String, dynamic>>> getEmergencyContacts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_emergencyContacts);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<void> setEmergencyContacts(List<Map<String, dynamic>> contacts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emergencyContacts, jsonEncode(contacts));
  }

  Future<String> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_userName) ?? 'Friend';
  }

  Future<void> setUserName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_userName, name);
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_loggedIn, false);
  }
}
