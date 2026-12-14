import 'dart:async';

import 'package:dio/dio.dart';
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
    final memRepo = await InMemoryRepository.loadFromSeed();
    if (kIsWeb) {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );
      try {
        final resp = await dio.get<dynamic>('/api/web-state');
        final data = resp.data;
        if (resp.statusCode == 200 && data is Map && data.isNotEmpty) {
          await memRepo.importBackup(Map<String, dynamic>.from(data));
        }
      } catch (_) {}

      Timer? syncDebounce;
      memRepo.onMutation = () {
        syncDebounce?.cancel();
        syncDebounce = Timer(const Duration(milliseconds: 250), () async {
          try {
            final snapshot = await memRepo.exportBackup();
            await dio.put<dynamic>(
              '/api/web-state',
              data: snapshot,
              options: Options(contentType: 'application/json'),
            );
          } catch (_) {}
        });
      };
    }
    repo = memRepo;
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
