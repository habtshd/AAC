import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'providers.dart';
import 'services/dedicated_mode_service.dart';
import 'services/device_account_service.dart';
import 'services/device_identity.dart';
import 'services/web_user_identity.dart';
import 'services/subscription_service.dart';
import 'services/trial_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Only the first web visit waits here (to fetch a new ID); the timeout keeps
  // startup fast when offline or slow.
  await ensureWebUserId().timeout(const Duration(seconds: 2), onTimeout: () {});
  // This installation's random identity, then ask the server who we are. A
  // device without an account is turned into a caregiver account here; the
  // short timeout keeps startup fast and the app fully usable offline.
  await DeviceIdentity.init();
  final DeviceClaim? deviceClaim = await DeviceAccountService()
      .claim()
      .timeout(const Duration(seconds: 3), onTimeout: () => null);

  Repository repo;
  AppSettings settings;
  String? pin;

  final bool isDesktopOrWeb = kIsWeb ||
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.linux;

  if (!isDesktopOrWeb) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  InMemoryRepository? webMemRepo;
  if (isDesktopOrWeb) {
    final memRepo = await InMemoryRepository.loadFromSeed();
    if (kIsWeb) {
      webMemRepo = memRepo;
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

  // Start the three startup checks together instead of one after another.
  final trialFuture = TrialService(repo).loadAndCheckTrial();
  final dedicatedFuture = DedicatedModeService(repo).loadState();
  final subFuture = SubscriptionService(repo).loadAndCheckSubscription();
  final trialState = await trialFuture;
  final dedicatedState = await dedicatedFuture;
  final subState = await subFuture;

  // If subscription is not active PRO, ensure language falls back to Free ('am' or 'en').
  if (!subState.isPro &&
      (settings.resolvedLanguage == 'om' || settings.resolvedLanguage == 'ti')) {
    settings = settings.copyWith(language: 'am');
    await repo.saveSetting('language', 'am');
  }

  final container = ProviderContainer(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      initialSettingsProvider.overrideWithValue(settings),
      initialTrialStateProvider.overrideWithValue(trialState),
      initialDedicatedModeProvider.overrideWithValue(dedicatedState),
      initialSubscriptionProvider.overrideWithValue(subState),
      editPinProvider.overrideWith((ref) => pin),
      deviceClaimProvider.overrideWith((ref) => deviceClaim),
    ],
  );

  runApp(UncontrolledProviderScope(
    container: container,
    child: const AacApp(),
  ));

  if (kIsWeb && webMemRepo != null) {
    unawaited(_hydrateAndSyncWebState(webMemRepo, container));
  }
}

Future<void> _hydrateAndSyncWebState(
  InMemoryRepository memRepo,
  ProviderContainer container,
) async {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 12),
      headers: deviceHeaders(),
    ),
  );

  try {
    final resp = await dio.get<dynamic>('/api/web-state');
    final data = resp.data;
    if (resp.statusCode == 200 && data is Map && data.isNotEmpty) {
      await memRepo.importBackup(Map<String, dynamic>.from(data));
      final hydratedSettings = await memRepo.loadSettings();
      final hydratedPin = await memRepo.getSetting('edit_pin');
      container.read(settingsProvider.notifier).replaceState(hydratedSettings);
      container.read(editPinProvider.notifier).state = hydratedPin;
      container.invalidate(perTileStylesProvider);
      container.read(tileDataVersionProvider.notifier).state++;
    }
  } catch (_) {
  } finally {
    final pendingOps = <Map<String, dynamic>>[];
    Timer? syncDebounce;
    bool flushing = false;

    Future<void> flushOps() async {
      if (flushing || pendingOps.isEmpty) return;
      flushing = true;
      final batch = List<Map<String, dynamic>>.from(pendingOps);
      pendingOps.clear();
      try {
        await dio.post<dynamic>(
          '/api/sync/ops',
          data: <String, dynamic>{'ops': batch},
          options: Options(contentType: 'application/json'),
        );
      } catch (_) {
        // Re-queue failed batch once for next flush.
        pendingOps.insertAll(0, batch);
      } finally {
        flushing = false;
      }
    }

    memRepo.onSyncOp = (op) {
      pendingOps.add(op);
      syncDebounce?.cancel();
      syncDebounce = Timer(const Duration(milliseconds: 150), flushOps);
    };
  }
}
