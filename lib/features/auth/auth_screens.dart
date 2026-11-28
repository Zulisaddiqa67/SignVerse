import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../services/app_state.dart';
import '../../services/auth_service.dart';
import '../../shared/widgets/robot_mascot.dart';
import '../../shared/widgets/signverse_logo.dart';

const _invalidEmailMessage =
    'This email address is invalid or does not exist. Please enter a valid email address.';

bool _isValidEmail(String? value) => AuthService.hasValidEmailFormat(value);

String _authErrorText(
  FirebaseAuthException error, {
  bool passwordReset = false,
  bool emailVerification = false,
}) {
  switch (error.code) {
    case 'email-already-in-use':
      return 'An account already exists for this email.';
    case 'invalid-email':
    case 'invalid-recipient-email':
    case 'missing-email':
      return _invalidEmailMessage;
    case 'weak-password':
      return 'Choose a stronger password.';
    case 'user-not-found':
      if (emailVerification) return _invalidEmailMessage;
      return passwordReset
          ? 'No account was found for this email.'
          : 'The email or password is incorrect.';
    case 'wrong-password':
    case 'invalid-credential':
      return 'The email or password is incorrect.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'too-many-requests':
      return 'Too many attempts. Please try again later.';
    case 'network-request-failed':
      return 'Check your internet connection and try again.';
    case 'expired-action-code':
    case 'invalid-action-code':
      return 'That verification link is invalid or expired. Request a new email.';
    case 'operation-not-allowed':
      return 'Email and password sign-in is not enabled.';
    default:
      return 'Authentication failed. Please try again.';
  }
}

// ─── Shared background decoration ───────────────────────────────────────────

const _authBackground = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.5, 1.0],
    colors: [
      Color(0xFFE9DEFF), // soft lavender
      Color(0xFFFCEAF2), // blush pink
      Color(0xFFE5EEFF), // cool blue
    ],
  ),
);

// ─── Reusable glass form field ───────────────────────────────────────────────

Widget _glassField({
  required IconData icon,
  required String hintText,
  required TextEditingController controller,
  TextInputType? keyboardType,
  bool obscureText = false,
  Iterable<String>? autofillHints,
  Widget? suffix,
  String? Function(String?)? validator,
}) {
  return TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    obscureText: obscureText,
    autofillHints: autofillHints,
    validator: validator,
    style: const TextStyle(color: AppColors.darkText, fontSize: 16),
    decoration: InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(
        color: AppColors.secondaryText.withValues(alpha: 0.72),
        fontSize: 16,
      ),
      prefixIcon: Icon(icon, color: AppColors.deepPurple),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.55),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: AppColors.softPurple.withValues(alpha: 0.35),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(
          color: AppColors.primaryLavender,
          width: 1.6,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: AppColors.emergency.withValues(alpha: 0.7),
          width: 1.2,
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    ),
  );
}

// ─── Gradient primary button ─────────────────────────────────────────────────

Widget _gradientButton({
  required String label,
  required VoidCallback? onPressed,
  bool isLoading = false,
}) {
  return Container(
    width: double.infinity,
    height: 58,
    decoration: BoxDecoration(
      gradient: onPressed == null
          ? null
          : const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8B6CF7), Color(0xFFA78BFA), Color(0xFFC4B5FD)],
            ),
      color: onPressed == null
          ? AppColors.softPurple.withValues(alpha: 0.4)
          : null,
      borderRadius: BorderRadius.circular(18),
      boxShadow: onPressed == null
          ? null
          : [
              BoxShadow(
                color: AppColors.deepPurple.withValues(alpha: 0.38),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
    ),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        splashColor: Colors.white.withValues(alpha: 0.2),
        child: Center(
          child: isLoading
              ? const SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                  ),
                ),
        ),
      ),
    ),
  );
}

// ─── LoginScreen ─────────────────────────────────────────────────────────────

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  bool _rememberEmail = false;

  @override
  void initState() {
    super.initState();
    _restoreRememberedEmail();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _restoreRememberedEmail() async {
    final email = await context.read<AppState>().getRememberedEmail();
    if (!mounted || _emailController.text.isNotEmpty || email == null) return;
    _emailController.text = email;
    setState(() => _rememberEmail = email.isNotEmpty);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final appState = context.read<AppState>();
      final email = _emailController.text.trim();
      await appState.setRememberedEmail(_rememberEmail ? email : null);
      await appState.signIn(email: email, password: _passwordController.text);
      TextInput.finishAutofillContext(shouldSave: true);
      if (!mounted) return;
      if (!appState.canAccessApp) {
        context.go(RouteNames.emailVerification);
      } else if (!appState.onboardingComplete) {
        context.go(RouteNames.profileSelection);
      } else {
        context.go(RouteNames.home);
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_authErrorText(error))));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _authBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SignVerseLogo(compact: true),
                  const SizedBox(height: 20),
                  const RobotMascot(
                    size: 190,
                    mood: RobotMood.waving,
                    accentColor: AppColors.primaryLavender,
                    animate: true,
                  ),
                  const SizedBox(height: 18),
                  // Glass form card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.38),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: AppColors.softPurple.withValues(alpha: 0.50),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryLavender.withValues(
                            alpha: 0.14,
                          ),
                          blurRadius: 32,
                          offset: const Offset(0, 16),
                        ),
                        BoxShadow(
                          color: AppColors.blushPink.withValues(alpha: 0.08),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: AutofillGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            Text(
                              'Welcome back',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.darkText,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Sign in to continue',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.secondaryText),
                            ),
                            const SizedBox(height: 24),
                            _glassField(
                              icon: Icons.email_outlined,
                              hintText: 'Email address',
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.username],
                              validator: (v) {
                                if (v == null || v.trim().isEmpty) {
                                  return 'Enter your email';
                                }
                                if (!_isValidEmail(v)) {
                                  return 'Enter a valid email';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            _glassField(
                              icon: Icons.lock_outline_rounded,
                              hintText: 'Password',
                              controller: _passwordController,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.password],
                              suffix: IconButton(
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.primaryLavender,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                              validator: (v) => (v == null || v.length < 6)
                                  ? 'Password must be at least 6 characters'
                                  : null,
                            ),
                            Material(
                              color: Colors.transparent,
                              child: CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                activeColor: AppColors.deepPurple,
                                title: const Text('Remember email'),
                                value: _rememberEmail,
                                onChanged: _loading
                                    ? null
                                    : (value) => setState(
                                        () => _rememberEmail = value ?? false,
                                      ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () =>
                                    context.push(RouteNames.forgotPassword),
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.deepPurple,
                                ),
                                child: const Text('Forgot password?'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            _gradientButton(
                              label: 'Sign In',
                              onPressed: _loading ? null : _submit,
                              isLoading: _loading,
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  "Don't have an account? ",
                                  style: TextStyle(
                                    color: AppColors.secondaryText,
                                    fontSize: 15,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: () => context.push(RouteNames.signUp),
                                  child: const Text(
                                    'Sign up',
                                    style: TextStyle(
                                      color: AppColors.deepPurple,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── SignUpScreen ─────────────────────────────────────────────────────────────

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context.read<AppState>().signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        name: _nameController.text.trim(),
      );
      TextInput.finishAutofillContext(shouldSave: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'A verification email has been requested. Verify your address before continuing.',
            ),
          ),
        );
        context.go(RouteNames.emailVerification);
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_authErrorText(error, emailVerification: true)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _authBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SignVerseLogo(compact: true),
                  const SizedBox(height: 8),
                  const RobotMascot(
                    size: 185,
                    mood: RobotMood.waving,
                    accentColor: AppColors.primaryLavender,
                    animate: true,
                  ),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.38),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: AppColors.softPurple.withValues(alpha: 0.50),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryLavender.withValues(
                            alpha: 0.14,
                          ),
                          blurRadius: 32,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: AutofillGroup(
                      child: Form(
                        key: _formKey,
                        child: Column(
                          children: [
                            Text(
                              'Create account',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.darkText,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Join the SignVerse community',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.secondaryText),
                            ),
                            const SizedBox(height: 24),
                            _glassField(
                              icon: Icons.person_outline_rounded,
                              hintText: 'Full name',
                              controller: _nameController,
                              autofillHints: const [AutofillHints.name],
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'Enter your name'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            _glassField(
                              icon: Icons.email_outlined,
                              hintText: 'Email address',
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.username],
                              validator: (v) => _isValidEmail(v)
                                  ? null
                                  : _invalidEmailMessage,
                            ),
                            const SizedBox(height: 14),
                            _glassField(
                              icon: Icons.lock_outline_rounded,
                              hintText: 'Password',
                              controller: _passwordController,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.newPassword],
                              suffix: IconButton(
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.primaryLavender,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                              validator: (v) => v == null || v.length < 6
                                  ? 'At least 6 characters'
                                  : null,
                            ),
                            const SizedBox(height: 24),
                            _gradientButton(
                              label: 'Continue',
                              onPressed: _loading ? null : _submit,
                              isLoading: _loading,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── EmailVerificationScreen ────────────────────────────────────────────────

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key});

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen>
    with WidgetsBindingObserver {
  static const _resendCooldown = Duration(seconds: 60);

  Timer? _cooldownTimer;
  int _remainingSeconds = 0;
  bool _checking = false;
  bool _resending = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCooldown();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cooldownTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_checking) {
      _checkVerificationStatus(showPendingMessage: false);
    }
  }

  Future<void> _loadCooldown() async {
    final remaining = await context
        .read<AppState>()
        .getVerificationEmailCooldownRemaining();
    if (mounted) _startCooldown(remaining);
  }

  void _startCooldown(Duration duration) {
    _cooldownTimer?.cancel();
    final seconds =
        duration.inSeconds + (duration.inMilliseconds % 1000 == 0 ? 0 : 1);
    if (seconds <= 0) {
      setState(() => _remainingSeconds = 0);
      return;
    }

    setState(() => _remainingSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _remainingSeconds--;
        if (_remainingSeconds <= 0) {
          _remainingSeconds = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _checkVerificationStatus({
    bool showPendingMessage = true,
  }) async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final appState = context.read<AppState>();
      final verified = await appState.refreshEmailVerification();
      if (!mounted) return;
      if (verified) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Email verified. Welcome to SIGNVERSE!'),
          ),
        );
        context.go(
          appState.onboardingComplete
              ? RouteNames.home
              : RouteNames.profileSelection,
        );
      } else if (showPendingMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your email is not verified yet. Open the link in your inbox, then try again.',
            ),
          ),
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_authErrorText(error))));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _resendVerificationEmail() async {
    if (_resending || _remainingSeconds > 0) return;
    setState(() => _resending = true);
    try {
      await context.read<AppState>().sendVerificationEmail();
      if (!mounted) return;
      _startCooldown(_resendCooldown);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Verification email requested. Check your inbox and spam folder.',
          ),
        ),
      );
    } on VerificationEmailCooldownException catch (error) {
      if (!mounted) return;
      _startCooldown(error.remaining);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_authErrorText(error, emailVerification: true)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _logout() async {
    try {
      await context.read<AppState>().logout();
      if (mounted) context.go(RouteNames.login);
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_authErrorText(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppState>();
    final verificationErrorCode = appState.emailVerificationErrorCode;
    return DecoratedBox(
      decoration: _authBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const SignVerseLogo(compact: true),
                  const SizedBox(height: 16),
                  const RobotMascot(
                    size: 180,
                    mood: RobotMood.listening,
                    accentColor: AppColors.primaryLavender,
                    animate: true,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.38),
                      borderRadius: BorderRadius.circular(32),
                      border: Border.all(
                        color: AppColors.softPurple.withValues(alpha: 0.50),
                        width: 1.3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryLavender.withValues(
                            alpha: 0.14,
                          ),
                          blurRadius: 32,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Text(
                          'Verify your email',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.darkText,
                              ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Please verify your email address to activate your SIGNVERSE account.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          appState.userEmail ?? 'Email address unavailable',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.deepPurple,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Open the verification link in your inbox. Check your spam folder if it is missing.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.secondaryText),
                        ),
                        if (verificationErrorCode != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _authErrorText(
                              FirebaseAuthException(
                                code: verificationErrorCode,
                              ),
                              emailVerification: true,
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.emergency),
                          ),
                        ],
                        const SizedBox(height: 20),
                        _gradientButton(
                          label: 'I Have Verified My Email',
                          onPressed: _checking
                              ? null
                              : _checkVerificationStatus,
                          isLoading: _checking,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed:
                              _resending ||
                                  appState.verificationEmailSending ||
                                  _remainingSeconds > 0
                              ? null
                              : _resendVerificationEmail,
                          child: Text(
                            _remainingSeconds > 0
                                ? 'Resend in $_remainingSeconds seconds'
                                : 'Resend Verification Email',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: _logout,
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Log out / Cancel registration'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── ForgotPasswordScreen ────────────────────────────────────────────────────

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await context.read<AppState>().resetPassword(
        email: _emailController.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Password reset email sent. Check your inbox.'),
          ),
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_authErrorText(error, passwordReset: true))),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: _authBackground,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: const Text('Forgot Password'),
          foregroundColor: AppColors.deepPurple,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(RouteNames.login),
          ),
        ),
        body: Center(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(24),
            children: [
              const Center(
                child: RobotMascot(
                  size: 180,
                  mood: RobotMood.listening,
                  accentColor: AppColors.primaryLavender,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Enter your email and we will send you a password reset link.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: AppColors.secondaryText),
              ),
              const SizedBox(height: 20),
              Form(
                key: _formKey,
                child: _glassField(
                  icon: Icons.email_outlined,
                  hintText: 'Email address',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  validator: (value) =>
                      _isValidEmail(value) ? null : 'Enter a valid email',
                ),
              ),
              const SizedBox(height: 20),
              _gradientButton(
                label: 'Send Reset Link',
                onPressed: _loading ? null : _submit,
                isLoading: _loading,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
