import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'providers.dart';
import 'services/dedicated_mode_service.dart';
import 'services/subscription_service.dart';
import 'services/trial_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Repository repo;
  AppSettings settings;
  String? pin;

  final bool isDesktopOrWeb = kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  if (isDesktopOrWeb) {
    repo = await InMemoryRepository.loadFromSeed();
    settings = await repo.loadSettings();
    pin = await repo.getSetting('edit_pin');
  } else {
    try {
      final db = await openAppDatabase();
      repo = Repository(db);
      settings = await repo.loadSettings();
      pin = await repo.getSetting('edit_pin');
    } catch (e) {
      // Resilient fallback: If native SQLite fails on startup, fall back to
      // the bundled in-memory seed repository so a non-speaking communicator
      // is never blocked with an error screen.
      try {
        repo = await InMemoryRepository.loadFromSeed();
        settings = await repo.loadSettings();
        pin = await repo.getSetting('edit_pin');
      } catch (inner) {
        runApp(DatabaseErrorApp(
          error: e.toString(),
          onRetry: () => main(),
        ));
        return;
      }
    }
  }

  final trialState = await TrialService(repo).loadAndCheckTrial();
  final dedicatedState = await DedicatedModeService(repo).loadState();
  final subState =
      await SubscriptionService(repo).loadAndCheckSubscription();

  // If subscription is not active PRO, ensure language falls back to Free ('am' or 'en').
  if (!subState.isPro &&
      (settings.resolvedLanguage == 'om' || settings.resolvedLanguage == 'ti')) {
    settings = settings.copyWith(language: 'am');
    await repo.saveSetting('language', 'am');
  }

  runApp(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      initialSettingsProvider.overrideWithValue(settings),
      initialTrialStateProvider.overrideWithValue(trialState),
      initialDedicatedModeProvider.overrideWithValue(dedicatedState),
      initialSubscriptionProvider.overrideWithValue(subState),
      editPinProvider.overrideWith((ref) => pin),
    ],
    child: const AacApp(),
  ));
}
