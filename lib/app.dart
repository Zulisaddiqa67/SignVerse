import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'services/app_state.dart';
import 'services/auth_service.dart';
import 'services/preferences_service.dart';
import 'features/sign_recognition/sign_recognition_controller.dart';

class SignVerseApp extends StatefulWidget {
  const SignVerseApp({super.key, this.authService});

  final AuthService? authService;

  @override
  State<SignVerseApp> createState() => _SignVerseAppState();
}

class _SignVerseAppState extends State<SignVerseApp> {
  late final AppState _appState;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _appState = AppState(PreferencesService(), authService: widget.authService)
      ..initialize();
    _router = createAppRouter(_appState);
  }

  @override
  void dispose() {
    _router.dispose();
    _appState.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _appState,
      child: Consumer<AppState>(
        builder: (context, appState, _) {
          return ChangeNotifierProvider(
            create: (_) => SignRecognitionController(),
            child: MaterialApp.router(
              title: 'SignVerse',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              builder: (context, child) {
                final scale = MediaQuery.textScalerOf(context).clamp(
                  minScaleFactor: 0.9,
                  maxScaleFactor: appState.textScale,
                );
                return MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: scale),
                  child: child ?? const SizedBox.shrink(),
                );
              },
              routerConfig: _router,
            ),
          );
        },
      ),
    );
  }
}
