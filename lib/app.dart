import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers.dart';
import 'ui/board_screen.dart';
import 'ui/onboarding_screen.dart';
import 'ui/registration_screen.dart';

class AacApp extends ConsumerWidget {
  const AacApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final trialState = ref.watch(trialStateProvider);
    final isHighContrast = settings.highContrast;

    final theme = isHighContrast
        ? ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: Colors.black,
            colorScheme: const ColorScheme.dark(
              surface: Colors.black,
              surfaceContainerHighest: Color(0xFF1E1E1E),
              primary: Colors.white,
              onPrimary: Colors.black,
            ),
            fontFamily: 'NotoSansEthiopic',
          )
        : ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: const Color(0xFFF8F9FA),
            colorSchemeSeed: const Color(0xFF1565C0),
            fontFamily: 'NotoSansEthiopic',
          );

    return MaterialApp(
      title: 'Ethio AAC',
      debugShowCheckedModeBanner: false,
      theme: theme,
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final clampedScaler = mediaQuery.textScaler.clamp(maxScaleFactor: 1.5);
        return MediaQuery(
          data: mediaQuery.copyWith(textScaler: clampedScaler),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: (!trialState.isRegistered || !trialState.isSignedIn)
          ? const RegistrationScreen()
          : (settings.hasCompletedOnboarding
              ? const BoardScreen()
              : const OnboardingScreen()),
    );
  }
}

class DatabaseErrorApp extends StatelessWidget {
  const DatabaseErrorApp({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ethio AAC - Error',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 64, color: Colors.red),
                const SizedBox(height: 16),
                const Text(
                  'ዳታቤዙን መክፈት አልተቻለም\n(Failed to open database)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  icon: const Icon(Icons.refresh),
                  label: const Text('እንደገና ሞክር (Retry)'),
                  onPressed: onRetry,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
