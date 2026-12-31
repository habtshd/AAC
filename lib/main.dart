import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'app_config.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'providers.dart';
import 'services/account_api.dart';
import 'services/account_data.dart';
import 'services/dedicated_mode_service.dart';
import 'services/audio_service.dart';
import 'services/auth_token_store.dart';
import 'services/subscription_service.dart';
import 'services/trial_service.dart';
import 'services/voice_pack_service.dart';
import 'services/web_state_sync.dart';
import 'services/web_user_identity.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Only the first web visit waits here (to fetch a new ID). The web request
  // has its own timeout: cutting it short here would let a second ID be made
  // while the first is still being created.
  final identity = ensureWebUserId();
  if (kIsWeb) {
    await identity;
  } else {
    await identity.timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  await initAuthTokenStore();
  await initAccountData();
  if (kIsWeb) {
    reopenWithAccountData = () async => reloadApp();
  } else {
    reopenWithAccountData = () => _start(previous: _openRepo);
  }
  await _start();
}

Repository? _openRepo;

/// Settings that belong to the phone, not to a person: they go along when
/// another account's tiles are opened.
const List<String> _deviceSettings = [
  'auth_device_id',
  DedicatedModeService.keyEnabled,
  DedicatedModeService.keyKeepAwake,
  DedicatedModeService.keyPinHash,
  SubscriptionService.keyTrialUsed,
];

/// Opens the signed-in account's data and shows the app. Runs again when a
/// different account signs in.
Future<void> _start({Repository? previous}) async {
  // The web asks the server which data belongs to the signed-in account. Until
  // that is known, nothing saved is loaded.
  final webDataReady = !kIsWeb || await openWebAccountData(AccountApi());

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

  AudioService.cloudClip =
      VoicePackService(authTokenProvider: () async => readAuthToken()).fetchClip;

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
    final copiedDeviceSettings = <String, String>{};
    if (previous != null) {
      for (final key in _deviceSettings) {
        try {
          final value = await previous.getSetting(key);
          if (value != null) copiedDeviceSettings[key] = value;
        } catch (_) {}
      }
      try {
        await previous.close();
      } catch (_) {}
    }
    try {
      final db =
          await openAppDatabase(fileName: await openAccountDatabaseName());
      repo = Repository(db);
      for (final entry in copiedDeviceSettings.entries) {
        await repo.saveSetting(entry.key, entry.value);
      }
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

  _openRepo = repo;

  // Start the three startup checks together instead of one after another.
  final trialFuture = TrialService(repo).loadAndCheckTrial();
  final dedicatedFuture = DedicatedModeService(repo).loadState();
  final subFuture = SubscriptionService(repo).loadAndCheckSubscription();
  final trialState = await trialFuture;
  final dedicatedState = await dedicatedFuture;
  var subState = await subFuture;
  // A signed-in admin gets every PRO feature; best effort, never blocks start-up.
  try {
    final api = AccountApi();
    if (api.hasToken) {
      await api.me().timeout(const Duration(seconds: 3));
      final plan = await api.plan().timeout(const Duration(seconds: 3));
      subState = await SubscriptionService(repo).applyPlan(plan);
    }
  } catch (_) {}

  // If subscription does not allow PRO voices, force Free defaults ('am' + 'female').
  if (!subState.hasAllVoices) {
    if (settings.resolvedLanguage != 'am') {
      settings = settings.copyWith(language: 'am');
      await repo.saveSetting('app_language', 'am');
    }
    if (settings.voiceGender != 'female') {
      settings = settings.copyWith(voiceGender: 'female');
      await repo.saveSetting('voice_gender', 'female');
    }
  }

  final container = ProviderContainer(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      accountRequiredProvider.overrideWithValue(true),
      initialSettingsProvider.overrideWithValue(settings),
      initialTrialStateProvider.overrideWithValue(trialState),
      initialDedicatedModeProvider.overrideWithValue(dedicatedState),
      initialSubscriptionProvider.overrideWithValue(subState),
      editPinProvider.overrideWith((ref) => pin),
    ],
  );

  runApp(UncontrolledProviderScope(
    // A new key, so no screen keeps the previous account's tiles.
    key: UniqueKey(),
    container: container,
    child: const AacApp(),
  ));

  unawaited(_dropProIfDeviceRemoved(container));
  unawaited(AccountApi().logEvent('app_open', meta: {
    'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
  }));

  if (kIsWeb && webMemRepo != null && webDataReady) {
    unawaited(_hydrateAndSyncWebState(webMemRepo, container));
  }
}

/// A device whose sign-in has ended keeps its saved PRO plan, so it asks the
/// server whether the owner removed it. Offline, nothing changes.
Future<void> _dropProIfDeviceRemoved(ProviderContainer container) async {
  final api = AccountApi();
  final sub = container.read(subscriptionProvider);
  if (api.hasToken || !sub.isPro || sub.transactionId == 'clinic') return;
  try {
    final check = await api.deviceCheck();
    if (check['removed'] == true) {
      await container.read(subscriptionProvider.notifier).applyPlan(check);
    }
  } catch (_) {}
}

Future<void> _hydrateAndSyncWebState(
  InMemoryRepository memRepo,
  ProviderContainer container,
) async {
  final dio = Dio(
    BaseOptions(
      baseUrl: aacWorkerBase(),
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 12),
    ),
  )..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers.addAll(webIdentityHeaders());
          handler.next(options);
        },
      ),
    );

  Future<void> applyState(Map<String, dynamic> data) async {
    memRepo.applyServerState(data);
    var hydratedSettings = await memRepo.loadSettings();
    if (!container.read(subscriptionProvider).hasAllVoices) {
      if (hydratedSettings.resolvedLanguage != 'am') {
        hydratedSettings = hydratedSettings.copyWith(language: 'am');
      }
      if (hydratedSettings.voiceGender != 'female') {
        hydratedSettings = hydratedSettings.copyWith(voiceGender: 'female');
      }
    }
    final hydratedPin = await memRepo.getSetting('edit_pin');
    container.read(settingsProvider.notifier).replaceState(hydratedSettings);
    container.read(editPinProvider.notifier).state = hydratedPin;
    container.invalidate(perTileStylesProvider);
    container.read(tileDataVersionProvider.notifier).state++;
  }

  final owner = getWebUserId();
  final sync = WebStateSync(
    fetchState: () async {
      final data = (await dio.get<dynamic>('/api/web-state')).data;
      if (data is! Map) throw const FormatException('web-state');
      return Map<String, dynamic>.from(data);
    },
    sendOps: (ops) async {
      try {
        await dio.post<dynamic>(
          '/api/sync/ops',
          data: <String, dynamic>{'ops': ops},
          options: Options(contentType: 'application/json'),
        );
      } on DioException catch (e) {
        final reply = e.response?.data;
        if (reply is Map && reply['failed_at'] is num) {
          throw SyncOpRefused((reply['applied'] as num?)?.toInt() ?? 0);
        }
        rethrow;
      }
    },
    applyState: applyState,
    readPending: () => readPendingOps(owner),
    writePending: (data) => writePendingOps(owner, data),
  );
  memRepo.onSyncOp = sync.add;
  await sync.start();
}
