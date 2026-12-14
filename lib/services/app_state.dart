import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/communication_profile.dart';
import '../models/emergency_contact.dart';
import 'auth_service.dart';
import 'preferences_service.dart';

class VerificationEmailCooldownException implements Exception {
  const VerificationEmailCooldownException(this.remaining);

  final Duration remaining;
}

class ProfileNameSyncException implements Exception {
  const ProfileNameSyncException(this.cause);

  final Object cause;

  @override
  String toString() =>
      'Profile was saved, but the Firebase account name could not be updated: $cause';
}

class AppState extends ChangeNotifier {
  static const _firestoreTimeout = Duration(seconds: 12);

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
  bool profileSaving = false;
  String? emailVerificationErrorCode;
  String? profileLoadError;
  String? startupError;
  String? uid;
  String? userEmail;
  CommunicationProfile profile = CommunicationProfile.deafNonSpeaking;
  UserFeatureConfig featureConfig = UserFeatureConfig.forProfile(
    CommunicationProfile.deafNonSpeaking,
  );
  Map<String, bool> _modulePreferenceOverrides = {};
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
    if (_initialized) return;
    try {
      User? currentUser;
      try {
        currentUser = _authService.currentUser;
        _updateAuthState(currentUser, notify: false);
        _authSubscription ??= _authService.authStateChanges.listen(
          _updateAuthState,
        );
      } catch (error, stackTrace) {
        startupError = 'SignVerse could not restore your sign-in session.';
        debugPrint('Authentication restoration failed: $error\n$stackTrace');
      }

      try {
        onboardingComplete = await _prefs.isOnboardingComplete();
        profile = CommunicationProfile.fromKey(await _prefs.getProfileKey());
        featureConfig = UserFeatureConfig.fromJson(
          profile,
          await _prefs.getFeaturePreferences(),
        );
        userName = await _prefs.getUserName();
        favoritePhraseIds = await _prefs.getFavoritePhraseIds();
        customPhrases = await _prefs.getCustomPhrases();
        final contactsRaw = await _prefs.getEmergencyContacts();
        emergencyContacts = contactsRaw.map(EmergencyContact.fromJson).toList();
      } catch (error, stackTrace) {
        startupError ??=
            'SignVerse could not finish loading. Please try again.';
        debugPrint(
          'Local application state restore failed: $error\n$stackTrace',
        );
      }

      if (currentUser != null) {
        try {
          await refreshEmailVerification(notify: false)
              .timeout(_firestoreTimeout);
        } on FirebaseAuthException catch (error) {
          startupError =
              'Could not refresh your sign-in status. Using the saved session.';
          emailVerificationErrorCode = error.code;
          _updateAuthState(
            currentUser,
            notify: false,
            verificationChecked: true,
          );
        } on TimeoutException {
          startupError = 'Refreshing your sign-in status timed out. Check your connection.';
          _updateAuthState(
            currentUser,
            notify: false,
            verificationChecked: true,
          );
        }
        try {
          await _loadProfileSafely();
        } catch (error, stackTrace) {
          profileLoadError = 'Your profile could not be loaded from Firebase. Please try again.';
          debugPrint('Profile restoration failed: $error\n$stackTrace');
        }
      }
    } finally {
      _initialized = true;
      if (!_readyCompleter.isCompleted) _readyCompleter.complete();
      notifyListeners();
    }
  }

  Future<void> completeOnboarding(CommunicationProfile selected) async {
    final selectedFeatures = UserFeatureConfig.forProfile(selected);
    const preferenceOverrides = <String, bool>{};
    await _writeProfileToFirestore(
      name: userName,
      selected: selected,
      selectedFeatures: selectedFeatures,
      preferenceOverrides: preferenceOverrides,
    );

    profile = selected;
    featureConfig = selectedFeatures;
    _modulePreferenceOverrides = preferenceOverrides;
    await _prefs.setProfileKey(selected.name);
    await _prefs.setFeaturePreferences(selectedFeatures.toJson());
    await _prefs.setOnboardingComplete(true);
    onboardingComplete = true;
    profileLoadError = null;
    notifyListeners();
  }

  Future<void> updateProfile(CommunicationProfile selected) async {
    if (profileSaving) throw StateError('A profile update is already running.');
    profileSaving = true;
    notifyListeners();
    try {
      final selectedFeatures = _configForProfileChange(selected);
      await _writeProfileToFirestore(
        name: userName,
        selected: selected,
        selectedFeatures: selectedFeatures,
        preferenceOverrides: _modulePreferenceOverrides,
      );

      profile = selected;
      featureConfig = selectedFeatures;
      onboardingComplete = true;
      await _prefs.setProfileKey(selected.name);
      await _prefs.setFeaturePreferences(selectedFeatures.toJson());
      await _prefs.setOnboardingComplete(true);
      profileLoadError = null;
    } finally {
      profileSaving = false;
      notifyListeners();
    }
  }

  Future<void> setFeaturePreference(String feature, bool value) async {
    if (profileSaving) {
      throw StateError('Another profile setting is already being saved.');
    }
    if (!UserFeatureConfig.isOptionalModule(profile, feature)) {
      throw StateError('$feature is required for ${profile.label}.');
    }

    profileSaving = true;
    notifyListeners();
    try {
      final selectedFeatures = _copyFeatureConfig(feature, value);
      final selectedOverrides = {..._modulePreferenceOverrides, feature: value};
      await _writeProfileToFirestore(
        name: userName,
        selected: profile,
        selectedFeatures: selectedFeatures,
        preferenceOverrides: selectedOverrides,
      );
      featureConfig = selectedFeatures;
      _modulePreferenceOverrides = selectedOverrides;
      await _prefs.setFeaturePreferences(selectedFeatures.toJson());
    } finally {
      profileSaving = false;
      notifyListeners();
    }
  }

  UserFeatureConfig _copyFeatureConfig(String feature, bool value) {
    switch (feature) {
      case 'signRecognition':
        return featureConfig.copyWith(signRecognition: value);
      case 'textToSign':
        return featureConfig.copyWith(textToSign: value);
      case 'textToSpeech':
        return featureConfig.copyWith(textToSpeech: value);
      case 'speechToText':
        return featureConfig.copyWith(speechToText: value);
      case 'quickPhrases':
        return featureConfig.copyWith(quickPhrases: value);
      case 'smartwatch':
        return featureConfig.copyWith(smartwatch: value);
      default:
        throw ArgumentError.value(feature, 'feature', 'Unknown module.');
    }
  }

  Future<void> saveProfileToFirestore() async {
    await _writeProfileToFirestore(
      name: userName,
      selected: profile,
      selectedFeatures: featureConfig,
      preferenceOverrides: _modulePreferenceOverrides,
    );
    profileLoadError = null;
  }

  Future<void> _writeProfileToFirestore({
    required String name,
    required CommunicationProfile selected,
    required UserFeatureConfig selectedFeatures,
    required Map<String, bool> preferenceOverrides,
  }) async {
    final user = _authService.currentUser;
    if (user == null) {
      throw StateError('There is no authenticated user to save a profile for.');
    }
    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set({
            'name': name,
            'userMode': selected.name,
            'preferences': selectedFeatures.toJson(),
            'preferenceOverrides': preferenceOverrides,
          }, SetOptions(merge: true))
          .timeout(_firestoreTimeout);
    } on FirebaseException catch (error, stackTrace) {
      debugPrint(
        'Firestore profile write failed '
        '(code: ${error.code}, plugin: ${error.plugin}, '
        'message: ${error.message})\n$stackTrace',
      );
      rethrow;
    } on TimeoutException catch (error, stackTrace) {
      debugPrint('Firestore profile write timed out: $error\n$stackTrace');
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('Profile write failed before Firestore completed: $error\n$stackTrace');
      rethrow;
    }
  }

  UserFeatureConfig _configForProfileChange(CommunicationProfile selected) =>
      UserFeatureConfig.withOptionalPreferences(
        selected,
        _modulePreferenceOverrides,
      );

  Future<void> loadProfileFromFirestore() async {
    final user = _authService.currentUser;
    if (user == null) return;
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get()
        .timeout(_firestoreTimeout);
    if (!snapshot.exists) {
      final user = _authService.currentUser;
      profile = CommunicationProfile.deafNonSpeaking;
      featureConfig = UserFeatureConfig.forProfile(profile);
      _modulePreferenceOverrides = {};
      userName = _displayNameFor(user, userEmail ?? '');
      onboardingComplete = false;
      await _prefs.setProfileKey(profile.name);
      await _prefs.setFeaturePreferences(featureConfig.toJson());
      await _prefs.setUserName(userName);
      await _prefs.setOnboardingComplete(false);
      profileLoadError = null;
      return;
    }
    final data = snapshot.data();
    if (data == null) return;
    final savedMode = data['userMode'];
    CommunicationProfile? savedProfile;
    if (savedMode is String) {
      for (final option in CommunicationProfile.values) {
        if (option.name == savedMode) {
          savedProfile = option;
          break;
        }
      }
    }
    final hasSavedProfile = savedProfile != null;
    final resolvedProfile =
        savedProfile ?? CommunicationProfile.deafNonSpeaking;
    profile = resolvedProfile;
    onboardingComplete = hasSavedProfile;
    final savedName = data['name'];
    final currentUser = _authService.currentUser;
    userName = savedName is String && savedName.trim().isNotEmpty
        ? savedName.trim()
        : _displayNameFor(currentUser, userEmail ?? '');
    final rawPreferences = data['preferences'];
    final savedPreferences = rawPreferences is Map
        ? Map<String, dynamic>.from(rawPreferences)
        : <String, dynamic>{};
    final rawOverrides = data['preferenceOverrides'];
    if (rawOverrides is Map) {
      _modulePreferenceOverrides = {
        for (final entry in rawOverrides.entries)
          if (entry.key is String &&
              UserFeatureConfig.configurableModuleKeys.contains(entry.key) &&
              entry.value is bool)
            entry.key as String: entry.value as bool,
      };
    } else {
      final defaults = UserFeatureConfig.forProfile(resolvedProfile).toJson();
      if (resolvedProfile == CommunicationProfile.hearing) {
        defaults['speechToText'] = true;
      } else if (resolvedProfile == CommunicationProfile.nonSpeaking) {
        defaults['textToSign'] = true;
      }
      _modulePreferenceOverrides = {
        for (final module in UserFeatureConfig.optionalModulesFor(
          resolvedProfile,
        ))
          if (savedPreferences[module] is bool &&
              savedPreferences[module] != defaults[module])
            module: savedPreferences[module] as bool,
      };
    }
    featureConfig = UserFeatureConfig.withOptionalPreferences(
      resolvedProfile,
      _modulePreferenceOverrides,
    );
    await _prefs.setProfileKey(resolvedProfile.name);
    await _prefs.setFeaturePreferences(featureConfig.toJson());
    await _prefs.setUserName(userName);
    await _prefs.setOnboardingComplete(onboardingComplete);
    profileLoadError = null;
  }

  Future<void> _loadProfileSafely() async {
    try {
      await loadProfileFromFirestore();
    } on FirebaseException catch (error) {
      profileLoadError = switch (error.code) {
        'unavailable' => 'Could not reach Firebase to load your profile. Check your connection.',
        'permission-denied' =>
          'Firebase denied access to your profile. Check your Firestore rules.',
        _ =>
          'Your profile could not be loaded from Firebase. Please try again.',
      };
      debugPrint(
        'Firestore profile load failed (${error.code}): ${error.message}',
      );
    } on TimeoutException {
      profileLoadError = 'Loading your profile timed out. Check your connection and try again.';
    }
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
    await _loadProfileSafely();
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

    await updateUserProfile(name: trimmedName, selected: profile);
  }

  Future<void> updateUserProfile({
    required String name,
    required CommunicationProfile selected,
  }) async {
    if (profileSaving) throw StateError('A profile update is already running.');
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Name cannot be empty.');
    }
    final selectedFeatures = selected == profile
        ? featureConfig
        : _configForProfileChange(selected);
    profileSaving = true;
    notifyListeners();
    try {
      await _writeProfileToFirestore(
        name: trimmedName,
        selected: selected,
        selectedFeatures: selectedFeatures,
        preferenceOverrides: _modulePreferenceOverrides,
      );

      userName = trimmedName;
      profile = selected;
      featureConfig = selectedFeatures;
      onboardingComplete = true;
      await _prefs.setUserName(trimmedName);
      await _prefs.setProfileKey(selected.name);
      await _prefs.setFeaturePreferences(selectedFeatures.toJson());
      await _prefs.setOnboardingComplete(true);
      profileLoadError = null;
      try {
        await _authService.updateDisplayName(trimmedName);
      } catch (error, stackTrace) {
        debugPrint(
          'Firebase Auth display-name sync failed: $error\n$stackTrace',
        );
        throw ProfileNameSyncException(error);
      }
    } finally {
      profileSaving = false;
      notifyListeners();
    }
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
