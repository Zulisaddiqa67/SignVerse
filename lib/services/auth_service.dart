import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  AuthService({this._auth});

  static final RegExp _emailPattern = RegExp(
    r"^[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@(?:[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?\.)+[A-Z]{2,63}$",
    caseSensitive: false,
  );

  final FirebaseAuth? _auth;

  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;

  static bool hasValidEmailFormat(String? email) {
    if (email == null) return false;
    final normalized = email.trim();
    if (normalized.length > 254 || !_emailPattern.hasMatch(normalized)) {
      return false;
    }

    final atIndex = normalized.indexOf('@');
    final localPart = normalized.substring(0, atIndex);
    return localPart.length <= 64 &&
        !localPart.startsWith('.') &&
        !localPart.endsWith('.') &&
        !localPart.contains('..');
  }

  User? get currentUser => _firebaseAuth.currentUser;

  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  Future<UserCredential> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    if (!hasValidEmailFormat(email)) {
      throw FirebaseAuthException(
        code: 'invalid-email',
        message: 'The email address format is invalid.',
      );
    }

    final credential = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final user = credential.user;
    if (user == null) {
      throw StateError(
        'Firebase sign-up completed without an authenticated user.',
      );
    }

    await user.sendEmailVerification();
    await user.updateDisplayName(name.trim());
    await user.reload();
    return credential;
  }

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _firebaseAuth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> resetPassword({required String email}) {
    return _firebaseAuth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> sendVerificationEmail() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('There is no authenticated user to verify.');
    }
    await user.sendEmailVerification();
  }

  Future<User?> reloadCurrentUser() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return null;
    await user.reload();
    return _firebaseAuth.currentUser;
  }

  Future<void> updateDisplayName(String name) async {
    await _firebaseAuth.currentUser?.updateDisplayName(name.trim());
  }

  Future<void> signOut() {
    return _firebaseAuth.signOut();
  }
}
