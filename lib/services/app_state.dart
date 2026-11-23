import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/communication_profile.dart';
import '../models/emergency_contact.dart';
import 'auth_service.dart';
import 'preferences_service.dart';

class VerificationEmailCooldownException implements Exception {
  const VerificationEmailCooldownException(this.remaining);

  final Duration remaining;
}

class AppState extends ChangeNotifier {
  AppState(this._prefs, {AuthService? authService})
    : _authService = authService ?? AuthService();

  final PreferencesService _prefs;
  final AuthService _authService;
  StreamSubscription<User?>? _authSubscription;

  bool _initialized = false;
  bool onboardingComplete = false;
  bool loggedIn = false;
  bool emailVerified = false;
  bool emailVerificationChecked = false;
  bool registrationInProgress = false;
  bool verificationEmailSending = false;
  String? emailVerificationErrorCode;
  String? uid;
  String? userEmail;
  CommunicationProfile profile = CommunicationProfile.deafNonSpeaking;
  String userName = 'Friend';
  Set<String> favoritePhraseIds = {};
  List<Map<String, dynamic>> customPhrases = [];
  List<EmergencyContact> emergencyContacts = [];
  bool highContrast = false;
  double textScale = 1.0;

  bool get initialized => _initialized;
  final Completer<void> _readyCompleter = Completer<void>();
  Future<void> get ready => _readyCompleter.future;

  bool get canAccessApp =>
      loggedIn && emailVerificationChecked && emailVerified;

  Future<void> initialize() async {
    onboardingComplete = await _prefs.isOnboardingComplete();
    profile = CommunicationProfile.fromKey(await _prefs.getProfileKey());
    userName = await _prefs.getUserName();
    favoritePhraseIds = await _prefs.getFavoritePhraseIds();
    customPhrases = await _prefs.getCustomPhrases();
    final contactsRaw = await _prefs.getEmergencyContacts();
    emergencyContacts = contactsRaw.map(EmergencyContact.fromJson).toList();
    final currentUser = _authService.currentUser;
    _updateAuthState(currentUser, notify: false);
    if (currentUser != null) {
      try {
        await refreshEmailVerification(notify: false);
      } on FirebaseAuthException catch (error) {
        emailVerificationErrorCode = error.code;
      }
    }
    _authSubscription ??= _authService.authStateChanges.listen(
      _updateAuthState,
    );
    _initialized = true;
    if (!_readyCompleter.isCompleted) _readyCompleter.complete();
    notifyListeners();
  }

  Future<void> completeOnboarding(CommunicationProfile selected) async {
    profile = selected;
    onboardingComplete = true;
    await _prefs.setProfileKey(selected.name);
    await _prefs.setOnboardingComplete(true);
    notifyListeners();
  }

  Future<void> signIn({required String email, required String password}) async {
    await _authService.signIn(email: email, password: password);
    await refreshEmailVerification();
    final user = _authService.currentUser;
    if (user == null) {
      throw StateError(
        'Firebase sign-in completed without an authenticated user.',
      );
    }
    _updateAuthState(user, notify: false, verificationChecked: true);
    await _prefs.setLoggedIn(true);
    await _prefs.setUserName(userName);
    notifyListeners();
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    registrationInProgress = true;
    notifyListeners();
    try {
      await _authService.signUp(email: email, password: password, name: name);
      await refreshEmailVerification(notify: false);
      final user = _authService.currentUser;
      if (user == null) {
        throw StateError(
          'Firebase sign-up completed without an authenticated user.',
        );
      }
      _updateAuthState(user, notify: false, verificationChecked: true);
      userName = _displayNameFor(user, email, fallback: name);
      await _prefs.setLoggedIn(true);
      await _prefs.setUserName(userName);
      await _prefs.setVerificationEmailSentAt(DateTime.now());
      notifyListeners();
    } on FirebaseAuthException catch (error) {
      if (_authService.currentUser != null) {
        emailVerificationErrorCode = error.code;
      }
      rethrow;
    } finally {
      registrationInProgress = false;
      notifyListeners();
    }
  }

  Future<bool> refreshEmailVerification({bool notify = true}) async {
    try {
      final user = await _authService.reloadCurrentUser();
      _updateAuthState(user, notify: notify, verificationChecked: user != null);
      return user?.emailVerified ?? false;
    } on FirebaseAuthException catch (error) {
      emailVerificationErrorCode = error.code;
      if (notify) notifyListeners();
      rethrow;
    }
  }

  Future<Duration> getVerificationEmailCooldownRemaining() async {
    final lastSentAt = await _prefs.getVerificationEmailSentAt();
    if (lastSentAt == null) return Duration.zero;

    final remaining =
        const Duration(seconds: 60) - DateTime.now().difference(lastSentAt);
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> sendVerificationEmail() async {
    final remaining = await getVerificationEmailCooldownRemaining();
    if (remaining > Duration.zero) {
      throw VerificationEmailCooldownException(remaining);
    }

    verificationEmailSending = true;
    notifyListeners();
    try {
      await _authService.sendVerificationEmail();
      await _prefs.setVerificationEmailSentAt(DateTime.now());
      emailVerificationErrorCode = null;
    } on FirebaseAuthException catch (error) {
      emailVerificationErrorCode = error.code;
      rethrow;
    } finally {
      verificationEmailSending = false;
      notifyListeners();
    }
  }

  Future<void> resetPassword({required String email}) {
    return _authService.resetPassword(email: email);
  }

  Future<String?> getRememberedEmail() {
    return _prefs.getRememberedEmail();
  }

  Future<void> setRememberedEmail(String? email) {
    return _prefs.setRememberedEmail(email);
  }

  Future<void> updateUserName(String name) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return;

    await _authService.updateDisplayName(trimmedName);
    userName = trimmedName;
    await _prefs.setUserName(userName);
    notifyListeners();
  }

  Future<void> logout() async {
    await _authService.signOut();
    _updateAuthState(null, notify: false);
    await _prefs.clearSession();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }

  void _updateAuthState(
    User? user, {
    bool notify = true,
    bool verificationChecked = false,
  }) {
    final wasLoggedIn = loggedIn;
    loggedIn = user != null;
    if (user == null) {
      uid = null;
      userEmail = null;
      emailVerified = false;
      emailVerificationChecked = false;
      emailVerificationErrorCode = null;
    } else {
      final identityChanged = uid != user.uid;
      uid = user.uid;
      userEmail = user.email;
      userName = _displayNameFor(user, user.email ?? '');
      if (identityChanged) {
        emailVerified = false;
        emailVerificationChecked = false;
        emailVerificationErrorCode = null;
      }
      if (verificationChecked) {
        emailVerified = user.emailVerified;
        emailVerificationChecked = true;
        emailVerificationErrorCode = null;
      }
    }
    if (notify && (loggedIn != wasLoggedIn || user != null)) {
      notifyListeners();
    }
  }

  String _displayNameFor(User? user, String email, {String fallback = ''}) {
    final displayName = user?.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    if (fallback.trim().isNotEmpty) return fallback.trim();
    final userEmail = user?.email ?? email;
    return userEmail.split('@').first;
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
