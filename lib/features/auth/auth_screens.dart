import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/route_names.dart';
import '../../core/theme/app_colors.dart';
import '../../services/app_state.dart';
import '../../shared/widgets/robot_mascot.dart';
import '../../shared/widgets/signverse_logo.dart';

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
  Widget? suffix,
  String? Function(String?)? validator,
}) {
  return TextFormField(
    controller: controller,
    keyboardType: keyboardType,
    obscureText: obscureText,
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
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 18,
        vertical: 18,
      ),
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
              colors: [
                Color(0xFF8B6CF7),
                Color(0xFFA78BFA),
                Color(0xFFC4B5FD),
              ],
            ),
      color: onPressed == null ? AppColors.softPurple.withValues(alpha: 0.4) : null,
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

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    await context.read<AppState>().login(
          email: _emailController.text.trim(),
          name: _emailController.text.trim().split('@').first,
        );
    if (!mounted) return;
    setState(() => _loading = false);
    final appState = context.read<AppState>();
    if (!appState.onboardingComplete) {
      context.go(RouteNames.profileSelection);
    } else {
      context.go(RouteNames.home);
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
                          color: AppColors.primaryLavender.withValues(alpha: 0.14),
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
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Text(
                            'Welcome back',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.darkText,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Sign in to continue',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.secondaryText),
                          ),
                          const SizedBox(height: 24),
                          _glassField(
                            icon: Icons.email_outlined,
                            hintText: 'Email address',
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Enter your email';
                              }
                              if (!v.contains('@')) {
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

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!mounted) return;
    await context.read<AppState>().login(
          email: _emailController.text.trim(),
          name: _nameController.text.trim(),
        );
    if (!mounted) return;
    context.go(RouteNames.profileSelection);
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
                          color:
                              AppColors.primaryLavender.withValues(alpha: 0.14),
                          blurRadius: 32,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          Text(
                            'Create account',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.darkText,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Join the SignVerse community',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: AppColors.secondaryText),
                          ),
                          const SizedBox(height: 24),
                          _glassField(
                            icon: Icons.person_outline_rounded,
                            hintText: 'Full name',
                            controller: _nameController,
                            validator: (v) =>
                                v == null || v.trim().isEmpty
                                    ? 'Enter your name'
                                    : null,
                          ),
                          const SizedBox(height: 14),
                          _glassField(
                            icon: Icons.email_outlined,
                            hintText: 'Email address',
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) =>
                                v == null || !v.contains('@')
                                    ? 'Enter a valid email'
                                    : null,
                          ),
                          const SizedBox(height: 14),
                          _glassField(
                            icon: Icons.lock_outline_rounded,
                            hintText: 'Password',
                            controller: _passwordController,
                            obscureText: _obscure,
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
                            validator: (v) =>
                                v == null || v.length < 6
                                    ? 'At least 6 characters'
                                    : null,
                          ),
                          const SizedBox(height: 24),
                          _gradientButton(
                            label: 'Continue',
                            onPressed: _submit,
                          ),
                        ],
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

// ─── ForgotPasswordScreen ────────────────────────────────────────────────────

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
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
                'Password reset requires a backend. Enter your email to see the validation UI.',
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: AppColors.secondaryText),
              ),
              const SizedBox(height: 20),
              _glassField(
                icon: Icons.email_outlined,
                hintText: 'Email address',
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 20),
              _gradientButton(
                label: 'Send Reset Link',
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Reset link cannot be sent — no backend configured.',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
