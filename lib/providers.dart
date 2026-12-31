import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/free_tier_limits.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'data/tile_repository.dart';
import 'services/asset_registry.dart';
import 'services/audio_service.dart';
import 'services/auth_token_store.dart';
import 'services/communicator_speech_service.dart';
import 'services/dedicated_mode_service.dart';
import 'services/device_info_service.dart';
import 'services/prediction_service.dart';
import 'services/sentence_builder.dart';
import 'services/subscription_service.dart';
import 'services/sync_service.dart';
import 'services/trial_service.dart';
import 'services/tts_service.dart';
import 'services/update_service.dart';
import 'services/voice_pack_service.dart';

/// Overridden in main() once the database is open and seeded.
final repositoryProvider =
    Provider<Repository>((ref) => throw UnimplementedError());

final tileRepositoryProvider = Provider<TileRepository>(
  (ref) => TileRepository(repository: ref.watch(repositoryProvider)),
);

final initialSettingsProvider =
    Provider<AppSettings>((ref) => const AppSettings());

final categoriesProvider = FutureProvider<List<Category>>(
    (ref) => ref.watch(repositoryProvider).categories());

final subcategoriesProvider = FutureProvider.family<List<Subcategory>, int>(
    (ref, categoryId) => ref.watch(repositoryProvider).subcategories(categoryId));

final selectedCategoryProvider = StateProvider<int?>((ref) => null);

final selectedSubcategoryProvider = StateProvider<int?>((ref) => null);

final itemsProvider = FutureProvider.family<List<Item>, int>((ref, categoryId) {
  final subId = ref.watch(selectedSubcategoryProvider);
  return ref.watch(repositoryProvider).items(categoryId, subcategoryId: subId);
});

final quickAccessItemsProvider = FutureProvider<List<Item>>(
    (ref) => ref.watch(repositoryProvider).quickAccessItems());

final allItemsProvider = FutureProvider<List<Item>>(
    (ref) => ref.watch(tileRepositoryProvider).allItemsWithOverrides());

final savedSentencesProvider = FutureProvider<List<SavedSentence>>(
    (ref) => ref.watch(repositoryProvider).getSavedSentences());

final editModeProvider = StateProvider<bool>((ref) => false);

/// Stored in the settings table under the name edit_pin as plain text.
/// This is a casual lock to stop accidental edits, not security.
final editPinProvider = StateProvider<String?>((ref) => null);

class MessageNotifier extends Notifier<List<Item>> {
  @override
  List<Item> build() => [];

  void add(Item item) => state = [...state, item];

  void removeAt(int index) {
    if (index < 0 || index >= state.length) return;
    state = [...state]..removeAt(index);
  }

  void backspace() {
    if (state.isNotEmpty) state = state.sublist(0, state.length - 1);
  }

  void clear() => state = [];

  void setItems(List<Item> items) => state = List.unmodifiable(items);
}

final messageProvider =
    NotifierProvider<MessageNotifier, List<Item>>(MessageNotifier.new);

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  void replaceState(AppSettings next) => state = next;

  Future<void> setGridColumns(int value) async {
    state = state.copyWith(gridColumns: value);
    await ref.read(repositoryProvider).saveSetting('grid_columns', '$value');
  }

  Future<void> setLayoutMode(String mode) async {
    state = state.copyWith(layoutMode: mode);
    await ref.read(repositoryProvider).saveSetting('layout_mode', mode);
  }

  Future<void> setEditMode(bool value) async {
    state = state.copyWith(editMode: value);
    ref.read(editModeProvider.notifier).state = value;
    await ref.read(repositoryProvider).saveSetting('edit_mode', '$value');
  }

  Future<void> setTouchDelay(int ms) async {
    state = state.copyWith(touchDelayMs: ms);
    await ref.read(repositoryProvider).saveSetting('touch_delay_ms', '$ms');
  }

  Future<void> setClipGap(int ms) async {
    final clamped = ms.clamp(0, 500);
    state = state.copyWith(clipGapMs: clamped);
    await ref.read(repositoryProvider).saveSetting('clip_gap_ms', '$clamped');
  }

  Future<void> setHighContrast(bool value) async {
    state = state.copyWith(highContrast: value);
    await ref.read(repositoryProvider).saveSetting('high_contrast', '$value');
  }

  Future<void> setTextSize(int size) async {
    final clamped = size.clamp(0, 2);
    state = state.copyWith(textSize: clamped);
    await ref.read(repositoryProvider).saveSetting('text_size', '$clamped');
  }

  Future<void> setActiveProfile(String profileId) async {
    final preset = ProfilePreset.fromId(profileId);
    state = state.copyWith(
      activeProfile: preset.id,
      gridColumns: preset.defaultGridColumns,
      textSize: preset.defaultTextSize,
      highContrast: preset.defaultHighContrast,
      layoutMode: preset.defaultLayoutMode,
    );
    final repo = ref.read(repositoryProvider);
    await repo.saveSetting('active_profile', preset.id);
    await repo.saveSetting('grid_columns', '${preset.defaultGridColumns}');
    await repo.saveSetting('text_size', '${preset.defaultTextSize}');
    await repo.saveSetting('high_contrast', '${preset.defaultHighContrast}');
    await repo.saveSetting('layout_mode', preset.defaultLayoutMode);
  }

  Future<void> setOnboardingCompleted(bool completed) async {
    state = state.copyWith(hasCompletedOnboarding: completed);
    await ref.read(repositoryProvider).saveSetting(
          'onboarding_completed',
          '$completed',
        );
  }

  Future<void> setPlayEmergencyAlertTone(bool value) async {
    state = state.copyWith(playEmergencyAlertTone: value);
    await ref.read(repositoryProvider).saveSetting(
          'play_emergency_alert_tone',
          '$value',
        );
  }

  Future<void> setOrientationPreference(String preference) async {
    final valid = (preference == 'portrait' || preference == 'landscape')
        ? preference
        : 'auto';
    state = state.copyWith(orientationPreference: valid);
    await ref.read(repositoryProvider).saveSetting('orientation_preference', valid);
  }

  Future<void> setKeepScreenAwake(bool value) async {
    state = state.copyWith(keepScreenAwake: value);
    await ref.read(repositoryProvider).saveSetting('keep_screen_awake', '$value');
  }

  Future<void> setAnimateSymbols(bool value) async {
    state = state.copyWith(animateSymbols: value);
    await ref.read(repositoryProvider).saveSetting('animate_symbols', '$value');
  }

  Future<void> setLanguage(String language) async {
    final valid = AppSettings.supportedLanguages.contains(language)
        ? language
        : 'am';
    state = state.copyWith(language: valid);
    await ref.read(repositoryProvider).saveSetting('app_language', valid);
  }

  Future<void> setShowPredictionStrip(bool value) async {
    state = state.copyWith(showPredictionStrip: value);
    await ref
        .read(repositoryProvider)
        .saveSetting('show_prediction_strip', '$value');
  }

  Future<void> setShowFavoritesOnHome(bool value) async {
    state = state.copyWith(showFavoritesOnHome: value);
    await ref
        .read(repositoryProvider)
        .saveSetting('show_favorites_on_home', '$value');
  }

  Future<void> setVoiceGender(String gender) async {
    final valid = gender == 'male' ? 'male' : 'female';
    state = state.copyWith(voiceGender: valid);
    ref.read(audioServiceProvider).voiceGender = valid;
    await ref.read(repositoryProvider).saveSetting('voice_gender', valid);
  }

  Future<void> setShowAmharicKeyboard(bool value) async {
    state = state.copyWith(showAmharicKeyboard: value);
    await ref
        .read(repositoryProvider)
        .saveSetting('show_amharic_keyboard', '$value');
  }

  Future<void> resetAll() async {
    await ref.read(repositoryProvider).resetAllData();
    state = const AppSettings();
    ref.invalidate(categoriesProvider);
    ref.invalidate(quickAccessItemsProvider);
    ref.invalidate(savedSentencesProvider);
    ref.invalidate(perTileStylesProvider);
    ref.read(tileDataVersionProvider.notifier).state++;
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final activeProfilePresetProvider = Provider<ProfilePreset>((ref) {
  final profileId = ref.watch(settingsProvider.select((s) => s.activeProfile));
  return ProfilePreset.fromId(profileId);
});

final assetRegistryProvider = Provider<AssetRegistry>((ref) {
  return AssetRegistry();
});

final ttsServiceProvider = Provider<TtsService>((ref) {
  final service = MethodChannelTtsService();
  ref.onDispose(service.dispose);
  return service;
});

/// Streams audio status messages (e.g. missing Oromo/Tigrigna clip) to the UI.
final audioFeedbackProvider = StreamProvider<String?>((ref) {
  final service = ref.watch(audioServiceProvider);
  final controller = StreamController<String?>();
  void onChanged() => controller.add(service.visualFeedbackNotifier.value);
  service.visualFeedbackNotifier.addListener(onChanged);
  ref.onDispose(() {
    service.visualFeedbackNotifier.removeListener(onChanged);
    controller.close();
  });
  return controller.stream;
});

final audioServiceProvider = Provider<AudioService>((ref) {
  final tts = ref.watch(ttsServiceProvider);
  final registry = ref.watch(assetRegistryProvider);
  final service = AudioService(ttsService: tts, assetRegistry: registry);
  service.language = ref.read(settingsProvider).resolvedLanguage;
  service.voiceGender = ref.read(settingsProvider).voiceGender;
  ref.listen<String>(
    settingsProvider.select((s) => s.voiceGender),
    (_, next) => service.voiceGender = next,
  );
  ref.listen<String>(
    settingsProvider.select((s) => s.resolvedLanguage),
    (_, next) => service.language = next,
  );
  ref.onDispose(service.dispose);
  return service;
});

final communicatorSpeechServiceProvider =
    Provider<CommunicatorSpeechService>((ref) {
  final audioService = ref.watch(audioServiceProvider);
  final service = CommunicatorSpeechService(audioService: audioService);
  service.language = ref.read(settingsProvider).resolvedLanguage;
  ref.listen<String>(
    settingsProvider.select((s) => s.resolvedLanguage),
    (_, next) => service.language = next,
  );
  return service;
});

class SpeakingNotifier extends Notifier<bool> {
  @override
  bool build() {
    final audio = ref.watch(audioServiceProvider);
    void listener() => state = audio.speaking.value;
    audio.speaking.addListener(listener);
    ref.onDispose(() => audio.speaking.removeListener(listener));
    return audio.speaking.value;
  }
}

final isSpeakingProvider =
    NotifierProvider<SpeakingNotifier, bool>(SpeakingNotifier.new);

final speakingProvider = isSpeakingProvider;

/// Overridden in main() with the persisted registration and trial state.
/// Defaults to a registered state so existing widget tests proceed directly to the board.
final initialTrialStateProvider =
    Provider<TrialState>((ref) => TrialState.registeredDefault());

final trialServiceProvider = Provider<TrialService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return TrialService(repo);
});

class TrialStateNotifier extends Notifier<TrialState> {
  @override
  TrialState build() => ref.read(initialTrialStateProvider);

  Future<TrialState> register({
    required String name,
    required String phone,
    String? pin,
    DateTime? nowOverride,
  }) async {
    final service = ref.read(trialServiceProvider);
    final nextState = await service.registerUser(
      name: name,
      phone: phone,
      pin: pin,
      nowOverride: nowOverride,
    );
    state = nextState;
    return nextState;
  }

  Future<TrialState> signOut() async {
    final service = ref.read(trialServiceProvider);
    final nextState = await service.signOut();
    state = nextState;
    return nextState;
  }

  Future<TrialState> updatePin(String newPin) async {
    final service = ref.read(trialServiceProvider);
    final nextState = await service.updatePin(newPin);
    state = nextState;
    return nextState;
  }

  Future<TrialState> refreshTrialCheck({DateTime? nowOverride}) async {
    final service = ref.read(trialServiceProvider);
    final nextState = await service.loadAndCheckTrial(nowOverride: nowOverride);
    state = nextState.copyWith(reminderDismissed: state.reminderDismissed);
    return state;
  }

  void updateFromSync(TrialState syncedState) {
    state = syncedState.copyWith(reminderDismissed: state.reminderDismissed);
  }

  void dismissReminder() {
    state = state.copyWith(reminderDismissed: true);
  }
}

final trialStateProvider =
    NotifierProvider<TrialStateNotifier, TrialState>(TrialStateNotifier.new);

final deviceInfoServiceProvider = Provider<DeviceInfoService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return DeviceInfoService(repository: repo);
});

final deviceInfoProvider = FutureProvider<DeviceSessionInfo>((ref) {
  return ref.watch(deviceInfoServiceProvider).getDeviceInfo();
});

final syncServiceProvider = Provider<SyncService>((ref) {
  final trialService = ref.watch(trialServiceProvider);
  final deviceInfoService = ref.watch(deviceInfoServiceProvider);
  final service = SyncService(
    trialService: trialService,
    deviceInfoService: deviceInfoService,
    onSynced: (updatedState) {
      ref.read(trialStateProvider.notifier).updateFromSync(updatedState);
    },
  );
  ref.onDispose(service.dispose);
  return service;
});

final updateServiceProvider = Provider<UpdateService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return UpdateService(repository: repo);
});

final voicePackServiceProvider = Provider<VoicePackService>(
    (ref) => VoicePackService(authTokenProvider: () async => readAuthToken()));

/// Whether a newer APK update is available on Android (checked silently in background).
final appUpdateAvailableProvider = FutureProvider<bool>((ref) async {
  final service = ref.watch(updateServiceProvider);
  if (!service.isRealDeviceAutoCheckEnabled) return false;
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  final res = await service.checkForUpdateInBackground();
  return res.hasUpdate;
});

/// Downloaded voice packs that have newer sounds on the server. Checked at
/// start, when the app comes back to the front and when settings open.
final voicePackUpdatesProvider = FutureProvider<Set<String>>((ref) async {
  final allowed =
      ref.watch(subscriptionProvider.select((s) => s.hasAllVoices));
  if (!allowed) return const {};
  final listener = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(listener.dispose);
  return ref.watch(voicePackServiceProvider).packsWithUpdates();
});

/// Single audio file event shown in the live voice pack download log.
class VoicePackLogEntry {
  const VoicePackLogEntry({
    required this.fileName,
    required this.packId,
    required this.skipped,
    required this.timestamp,
  });

  final String fileName;
  final String packId;
  final bool skipped;
  final DateTime timestamp;
}

/// Active voice pack downloads kept alive across page navigation and app
/// switching (as long as the app process stays open).
class VoicePackDownloadsState {
  const VoicePackDownloadsState({
    this.progress = const {},
    this.errors = const {},
    this.logs = const {},
    this.updatedCounts = const {},
    this.cachedCounts = const {},
    this.completedVersion = 0,
  });

  final Map<String, VoicePackProgress> progress;
  final Map<String, Object> errors;

  /// Recent audio file activity per pack (newest first). All newly downloaded
  /// or updated files are preserved (up to 500) so cached files never hide them.
  final Map<String, List<VoicePackLogEntry>> logs;

  /// Total files downloaded/updated per pack in the latest run.
  final Map<String, int> updatedCounts;

  /// Total unchanged cached files verified per pack in the latest run.
  final Map<String, int> cachedCounts;

  /// Incremented whenever a download finishes so open screens refresh status.
  final int completedVersion;

  bool isDownloading(String packId) => progress.containsKey(packId);

  VoicePackDownloadsState copyWith({
    Map<String, VoicePackProgress>? progress,
    Map<String, Object>? errors,
    Map<String, List<VoicePackLogEntry>>? logs,
    Map<String, int>? updatedCounts,
    Map<String, int>? cachedCounts,
    int? completedVersion,
  }) =>
      VoicePackDownloadsState(
        progress: progress ?? this.progress,
        errors: errors ?? this.errors,
        logs: logs ?? this.logs,
        updatedCounts: updatedCounts ?? this.updatedCounts,
        cachedCounts: cachedCounts ?? this.cachedCounts,
        completedVersion: completedVersion ?? this.completedVersion,
      );
}

class VoicePackDownloadsNotifier extends Notifier<VoicePackDownloadsState> {
  static const int _maxUpdatedLogEntries = 500;
  static const int _maxCachedLogEntries = 40;
  final Map<String, CancelToken> _cancels = {};

  @override
  VoicePackDownloadsState build() => const VoicePackDownloadsState();

  Future<void> startDownload(
    VoicePackInfo pack, {
    VoicePackService? serviceOverride,
  }) async {
    if (_cancels.containsKey(pack.id)) return;
    final cancel = CancelToken();
    _cancels[pack.id] = cancel;

    final nextErrors = Map<String, Object>.from(state.errors)..remove(pack.id);
    final nextLogs = Map<String, List<VoicePackLogEntry>>.from(state.logs)
      ..[pack.id] = const [];
    final nextUpdated = Map<String, int>.from(state.updatedCounts)
      ..[pack.id] = 0;
    final nextCached = Map<String, int>.from(state.cachedCounts)
      ..[pack.id] = 0;
    final nextProgress = Map<String, VoicePackProgress>.from(state.progress)
      ..[pack.id] = VoicePackProgress(
        completedFiles: 0,
        totalFiles: pack.fileCount,
        downloadedBytes: 0,
        totalBytes: pack.totalBytes,
      );
    state = state.copyWith(
      progress: nextProgress,
      errors: nextErrors,
      logs: nextLogs,
      updatedCounts: nextUpdated,
      cachedCounts: nextCached,
    );

    try {
      final VoicePackService service =
          serviceOverride ?? ref.read<VoicePackService>(voicePackServiceProvider);
      await service.downloadPack(
        pack.id,
        cancelToken: cancel,
        onProgress: (p) {
          if (cancel.isCancelled) return;
          final updated = Map<String, VoicePackProgress>.from(state.progress)
            ..[pack.id] = p;
          Map<String, List<VoicePackLogEntry>>? updatedLogs;
          Map<String, int>? updatedCounts;
          Map<String, int>? cachedCounts;
          final fileName = p.currentFile;
          if (fileName != null && fileName.isNotEmpty) {
            final current = state.logs[pack.id] ?? const <VoicePackLogEntry>[];
            final entry = VoicePackLogEntry(
              fileName: fileName,
              packId: pack.id,
              skipped: p.skipped,
              timestamp: DateTime.now(),
            );
            final next = <VoicePackLogEntry>[];
            var keptUpdated = 0;
            var keptCached = 0;
            for (final item in <VoicePackLogEntry>[entry, ...current]) {
              if (!item.skipped) {
                if (keptUpdated < _maxUpdatedLogEntries) {
                  next.add(item);
                  keptUpdated++;
                }
              } else {
                if (keptCached < _maxCachedLogEntries) {
                  next.add(item);
                  keptCached++;
                }
              }
            }
            updatedLogs = Map<String, List<VoicePackLogEntry>>.from(state.logs)
              ..[pack.id] = next;
            if (p.skipped) {
              cachedCounts = Map<String, int>.from(state.cachedCounts)
                ..[pack.id] = (state.cachedCounts[pack.id] ?? 0) + 1;
            } else {
              updatedCounts = Map<String, int>.from(state.updatedCounts)
                ..[pack.id] = (state.updatedCounts[pack.id] ?? 0) + 1;
            }
          }
          state = state.copyWith(
            progress: updated,
            logs: updatedLogs,
            updatedCounts: updatedCounts,
            cachedCounts: cachedCounts,
          );
        },
      );
      _cancels.remove(pack.id);
      final doneProgress = Map<String, VoicePackProgress>.from(state.progress)
        ..remove(pack.id);
      if (!cancel.isCancelled) {
        state = state.copyWith(
          progress: doneProgress,
          completedVersion: state.completedVersion + 1,
        );
        ref.invalidate(voicePackUpdatesProvider);
      } else {
        state = state.copyWith(progress: doneProgress);
      }
    } catch (e) {
      _cancels.remove(pack.id);
      final doneProgress = Map<String, VoicePackProgress>.from(state.progress)
        ..remove(pack.id);
      if (cancel.isCancelled) {
        state = state.copyWith(progress: doneProgress);
      } else {
        final updatedErrors = Map<String, Object>.from(state.errors)
          ..[pack.id] = e;
        state = state.copyWith(progress: doneProgress, errors: updatedErrors);
      }
    }
  }

  void cancelDownload(String packId) {
    _cancels.remove(packId)?.cancel();
    final nextProgress = Map<String, VoicePackProgress>.from(state.progress)
      ..remove(packId);
    final nextErrors = Map<String, Object>.from(state.errors)..remove(packId);
    state = state.copyWith(progress: nextProgress, errors: nextErrors);
  }

  void clearLog(String packId) {
    if (!state.logs.containsKey(packId)) return;
    final nextLogs = Map<String, List<VoicePackLogEntry>>.from(state.logs)
      ..remove(packId);
    final nextUpdated = Map<String, int>.from(state.updatedCounts)
      ..remove(packId);
    final nextCached = Map<String, int>.from(state.cachedCounts)
      ..remove(packId);
    state = state.copyWith(
      logs: nextLogs,
      updatedCounts: nextUpdated,
      cachedCounts: nextCached,
    );
  }

  void clearErrors() {
    if (state.errors.isEmpty) return;
    state = state.copyWith(errors: const {});
  }
}

final voicePackDownloadsProvider =
    NotifierProvider<VoicePackDownloadsNotifier, VoicePackDownloadsState>(
  VoicePackDownloadsNotifier.new,
);

final initialDedicatedModeProvider =
    Provider<DedicatedModeState>((ref) => DedicatedModeState.inactive());

final dedicatedModeServiceProvider = Provider<DedicatedModeService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return DedicatedModeService(repo);
});

class DedicatedModeNotifier extends Notifier<DedicatedModeState> {
  @override
  DedicatedModeState build() => ref.read(initialDedicatedModeProvider);

  Future<void> refresh() async {
    state = await ref.read(dedicatedModeServiceProvider).loadState();
  }

  Future<void> setPin(String pin) async {
    await ref.read(dedicatedModeServiceProvider).setPin(pin);
    state = await ref.read(dedicatedModeServiceProvider).loadState();
  }

  Future<bool> verifyPin(String pin) {
    return ref.read(dedicatedModeServiceProvider).verifyPin(pin);
  }

  Future<void> activate({String? newPin}) async {
    state = await ref.read(dedicatedModeServiceProvider).activate(newPin: newPin);
    ref.read(editModeProvider.notifier).state = false;
  }

  Future<void> deactivate() async {
    final normalAwake = ref.read(settingsProvider).keepScreenAwake;
    state = await ref
        .read(dedicatedModeServiceProvider)
        .deactivate(normalKeepScreenAwake: normalAwake);
  }

  Future<void> setKeepScreenAwake(bool keepAwake) async {
    final normalAwake = ref.read(settingsProvider).keepScreenAwake;
    state = await ref.read(dedicatedModeServiceProvider).setKeepScreenAwake(
          keepAwake,
          normalKeepScreenAwake: normalAwake,
        );
  }
}

final dedicatedModeProvider =
    NotifierProvider<DedicatedModeNotifier, DedicatedModeState>(
        DedicatedModeNotifier.new);

/// On in the real app: an account is needed before the communicator opens.
final accountRequiredProvider = Provider<bool>((ref) => false);

final initialSubscriptionProvider =
    Provider<SubscriptionState>((ref) => SubscriptionState.proDefault());

final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return SubscriptionService(repo);
});

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  @override
  SubscriptionState build() {
    final initial = ref.read(initialSubscriptionProvider);
    FreeTierLimits.enabled = !initial.isPro || initial.isTrial;
    FreeTierLimits.voicesLocked = !initial.hasAllVoices;
    FreeTierLimits.proOnlyLocked = !initial.isPro;
    final lifecycle = AppLifecycleListener(onResume: () {
      refresh();
    });
    ref.onDispose(lifecycle.dispose);
    listenSelf((_, next) {
      FreeTierLimits.enabled = !next.isPro || next.isTrial;
      FreeTierLimits.voicesLocked = !next.hasAllVoices;
      FreeTierLimits.proOnlyLocked = !next.isPro;
    });
    return initial;
  }

  /// Applies the server's plan after signing in.
  Future<void> applyPlan(Map<dynamic, dynamic> plan) async {
    final next = await ref.read(subscriptionServiceProvider).applyPlan(plan);
    state = next;
    await _ensureFreeLanguageIfNotPro(next);
  }

  Future<void> refresh() async {
    final next =
        await ref.read(subscriptionServiceProvider).loadAndCheckSubscription();
    state = next;
    await _ensureFreeLanguageIfNotPro(next);
  }

  Future<SubscriptionState> subscribe({
    required SubscriptionPlan plan,
    required String paymentReference,
  }) async {
    final phone = ref.read(trialStateProvider).phone;
    final next = await ref.read(subscriptionServiceProvider).subscribe(
          phone: phone,
          plan: plan,
          paymentReference: paymentReference,
        );
    state = next;
    return next;
  }

  /// Applies a subscription confirmed by the app owner on the server.
  Future<SubscriptionState> applyServerSubscription({
    required bool yearly,
    required DateTime startedAt,
    required DateTime expiresAt,
    required String reference,
  }) async {
    final phone = ref.read(trialStateProvider).phone;
    final next = await ref.read(subscriptionServiceProvider).applyServerSubscription(
          phone: phone,
          yearly: yearly,
          startedAt: startedAt,
          expiresAt: expiresAt,
          reference: reference,
        );
    state = next;
    return next;
  }

  Future<SubscriptionState> startFreeTrial() async {
    final phone = ref.read(trialStateProvider).phone;
    final next = await ref
        .read(subscriptionServiceProvider)
        .startFreeTrial(phone: phone);
    state = next;
    return next;
  }

  Future<bool> restorePurchase() async {
    final phone = ref.read(trialStateProvider).phone;
    final next = await ref
        .read(subscriptionServiceProvider)
        .restorePurchase(phone: phone);
    if (next == null) return false;
    state = next;
    await _ensureFreeLanguageIfNotPro(next);
    return next.isPro;
  }

  Future<void> _ensureFreeLanguageIfNotPro(SubscriptionState sub) async {
    if (!sub.hasAllVoices) {
      final current = ref.read(settingsProvider);
      if (current.resolvedLanguage != 'am') {
        await ref.read(settingsProvider.notifier).setLanguage('am');
      }
      if (current.voiceGender != 'female') {
        await ref.read(settingsProvider.notifier).setVoiceGender('female');
      }
    }
  }
}

final subscriptionProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
        SubscriptionNotifier.new);

final installedVersionNameProvider = FutureProvider<String>((ref) {
  return ref.watch(updateServiceProvider).getInstalledVersionName();
});

final learnedTransitionsProvider =
    FutureProvider<Map<String, int>>((ref) async {
  final message = ref.watch(messageProvider);
  final prev1 = message.isEmpty ? '' : message.last.labelAm.trim();
  final prev2 =
      message.length >= 2 ? message[message.length - 2].labelAm.trim() : '';
  return ref.watch(repositoryProvider).getNextWordCounts(prev2, prev1);
});

final predictedItemsProvider = Provider<List<Item>>((ref) {
  final message = ref.watch(messageProvider);
  final allItems = ref.watch(allItemsProvider).valueOrNull ?? const <Item>[];
  if (allItems.isEmpty) return const [];
  final lang = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final learnedCounts =
      ref.watch(learnedTransitionsProvider).valueOrNull ?? const <String, int>{};
  return PredictionService.predictNext(
    currentMessage: message,
    allAvailableItems: allItems,
    learnedCounts: learnedCounts,
    language: lang,
    limit: 5,
  );
});

final predictedSentencesProvider = Provider<List<PredictedSentence>>((ref) {
  final message = ref.watch(messageProvider);
  final allItems = ref.watch(allItemsProvider).valueOrNull ?? const <Item>[];
  if (allItems.isEmpty) return const [];
  final lang = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final selectedCatId = ref.watch(selectedCategoryProvider);
  final categories =
      ref.watch(categoriesProvider).valueOrNull ?? const <Category>[];
  String? activeCategorySlug;
  if (selectedCatId != null) {
    for (final c in categories) {
      if (c.id == selectedCatId) {
        activeCategorySlug = c.slug;
        break;
      }
    }
  }
  return PredictionService.predictSentences(
    currentMessage: message,
    allAvailableItems: allItems,
    activeCategorySlug: activeCategorySlug,
    language: lang,
    limit: 4,
  );
});

/// Monotonic version counter incremented after tile/folder/category edits
/// so Child Mode providers refresh automatically.
final tileDataVersionProvider = StateProvider<int>((ref) => 0);

/// Persisted tile preferences (including hidden state for built-in Main Hub tiles).
final communicatorTilePrefsProvider =
    FutureProvider<Map<String, CommunicatorTilePref>>((ref) {
  ref.watch(tileDataVersionProvider);
  return ref.watch(repositoryProvider).getCommunicatorTilePrefs();
});

/// Exposes the 5 top-level AAC communication intentions in canonical order.
final communicationIntentionsProvider =
    Provider<List<CommunicationIntention>>((ref) {
  return ref.watch(tileRepositoryProvider).getIntentions();
});

/// Categories configured for a multi-category intention (Request, Question, Preference).
final intentionCategoriesProvider =
    FutureProvider.family<List<Category>, CommunicationIntention>(
        (ref, intention) {
  ref.watch(tileDataVersionProvider);
  return ref.watch(tileRepositoryProvider).getCategoriesForIntention(intention);
});

Future<List<CommunicationTile>> _filterAvailableForIntention(
  TileRepository tileRepo,
  List<CommunicationTile> tiles, {
  required CommunicationIntention intention,
  required String language,
  String? requestMode,
}) async {
  const builder = SentenceBuilder();
  final available = <CommunicationTile>[];
  for (final tile in tiles) {
    ContextExpression? ctxExpr;
    if (!(intention == CommunicationIntention.request &&
        requestMode == 'give_me')) {
      try {
        ctxExpr = await tileRepo.getContextExpressionFor(
          tile.tileKey,
          intention,
        );
      } catch (_) {}
    }
    final resolved = builder.resolveForIntention(
      tile,
      intention: intention,
      language: language,
      contextExpression: ctxExpr,
      requestMode: requestMode,
    );
    if (resolved.isAvailable && resolved.sentence != null) {
      available.add(tile);
    }
  }
  return available;
}

/// Direct tiles for single-step intentions (Greeting, Response).
final intentionDirectTilesProvider =
    FutureProvider.family<List<CommunicationTile>, CommunicationIntention>(
        (ref, intention) async {
  ref.watch(tileDataVersionProvider);
  final language = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final isEditMode = ref.watch(editModeProvider);
  final tileRepo = ref.watch(tileRepositoryProvider);
  final tiles = await tileRepo.getDirectTilesForIntention(intention);
  if (isEditMode) return tiles;
  return _filterAvailableForIntention(
    tileRepo,
    tiles,
    intention: intention,
    language: language,
  );
});

/// Reusable communication tiles for `(intention, categorySlug)`.
final intentionCategoryTilesProvider = FutureProvider.family<
    List<CommunicationTile>,
    ({CommunicationIntention intention, String categorySlug})>((ref, args) async {
  ref.watch(tileDataVersionProvider);
  final language = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final isEditMode = ref.watch(editModeProvider);
  final tileRepo = ref.watch(tileRepositoryProvider);
  final tiles = await tileRepo.getTilesForIntentionCategory(
    args.intention,
    args.categorySlug,
  );
  if (isEditMode) return tiles;
  return _filterAvailableForIntention(
    tileRepo,
    tiles,
    intention: args.intention,
    language: language,
  );
});

/// Categories under Request -> "Give me..." that have at least one
/// available `እባክህ X ስጠኝ` / "Please give me X" tile.
final giveMeCategoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(tileDataVersionProvider);
  final language = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final isEditMode = ref.watch(editModeProvider);
  final tileRepo = ref.watch(tileRepositoryProvider);
  final cats = await tileRepo.getCategoriesForIntention(
    CommunicationIntention.request,
  );
  if (isEditMode) return cats;
  final availableCats = <Category>[];
  for (final cat in cats) {
    final tiles = await tileRepo.getTilesForIntentionCategory(
      CommunicationIntention.request,
      cat.slug,
    );
    final available = await _filterAvailableForIntention(
      tileRepo,
      tiles,
      intention: CommunicationIntention.request,
      language: language,
      requestMode: 'give_me',
    );
    if (available.isNotEmpty) {
      availableCats.add(cat);
    }
  }
  return availableCats;
});

/// Reusable communication tiles for Request -> "Give me..." -> [categorySlug].
final giveMeCategoryTilesProvider =
    FutureProvider.family<List<CommunicationTile>, String>(
        (ref, categorySlug) async {
  ref.watch(tileDataVersionProvider);
  final language = ref.watch(settingsProvider.select((s) => s.resolvedLanguage));
  final isEditMode = ref.watch(editModeProvider);
  final tileRepo = ref.watch(tileRepositoryProvider);
  final tiles = await tileRepo.getTilesForIntentionCategory(
    CommunicationIntention.request,
    categorySlug,
  );
  if (isEditMode) return tiles;
  return _filterAvailableForIntention(
    tileRepo,
    tiles,
    intention: CommunicationIntention.request,
    language: language,
    requestMode: 'give_me',
  );
});

/// One resolved selection inside the authoritative AAC message state.
class MessageToken {
  const MessageToken({
    required this.tile,
    required this.intention,
    required this.resolved,
    required this.addedAt,
  });

  final CommunicationTile tile;
  final CommunicationIntention intention;
  final ResolvedExpression resolved;
  final int addedAt;
}

/// Authoritative state for the upgraded 5-intention AAC communication engine.
class CommunicationMessageState {
  const CommunicationMessageState({
    this.tokens = const <MessageToken>[],
    this.activeIntention = CommunicationIntention.greeting,
    this.activeCategorySlug,
    this.unavailableReason,
    this.errorMessage,
  });

  final List<MessageToken> tokens;
  final CommunicationIntention activeIntention;
  final String? activeCategorySlug;
  final String? unavailableReason;
  final String? errorMessage;

  String get displayText {
    final parts = <String>[
      for (final token in tokens)
        if ((token.resolved.sentence?.text.trim().isNotEmpty ?? false))
          token.resolved.sentence!.text.trim(),
    ];
    return parts.join(' ');
  }

  bool get isEmpty => tokens.isEmpty;
  bool get hasUnavailableState =>
      unavailableReason != null && unavailableReason!.isNotEmpty;

  CommunicationMessageState copyWith({
    List<MessageToken>? tokens,
    CommunicationIntention? activeIntention,
    String? activeCategorySlug,
    bool clearActiveCategory = false,
    String? unavailableReason,
    bool clearUnavailableReason = false,
    String? errorMessage,
    bool clearErrorMessage = false,
  }) =>
      CommunicationMessageState(
        tokens: tokens ?? this.tokens,
        activeIntention: activeIntention ?? this.activeIntention,
        activeCategorySlug: clearActiveCategory
            ? null
            : (activeCategorySlug ?? this.activeCategorySlug),
        unavailableReason: clearUnavailableReason
            ? null
            : (unavailableReason ?? this.unavailableReason),
        errorMessage:
            clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      );
}

class CommunicationEngineNotifier extends Notifier<CommunicationMessageState> {
  static const SentenceBuilder _sentenceBuilder = SentenceBuilder();
  int _selectSequence = 0;

  @override
  CommunicationMessageState build() => const CommunicationMessageState();

  /// Switches the active communication intention without erasing composed tokens.
  void selectIntention(CommunicationIntention intention) {
    state = state.copyWith(
      activeIntention: intention,
      clearActiveCategory: true,
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );
  }

  void selectCategory(String? categorySlug) {
    state = state.copyWith(
      activeCategorySlug: categorySlug,
      clearActiveCategory: categorySlug == null,
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );
  }

  /// Resolves [tile] in [intentionOverride] (or active intention) and appends
  /// it to the message bar when an approved expression is available.
  Future<ResolvedExpression> selectTile(
    CommunicationTile tile, {
    CommunicationIntention? intentionOverride,
    String? requestMode,
    bool speakOnSelect = false,
    bool replaceExisting = false,
  }) async {
    final opId = ++_selectSequence;
    final targetIntention = intentionOverride ?? state.activeIntention;
    final lang = ref.read(settingsProvider).resolvedLanguage;
    final tileRepo = ref.read(tileRepositoryProvider);

    ContextExpression? ctxExpr;
    if (!(targetIntention == CommunicationIntention.request &&
        requestMode == 'give_me')) {
      try {
        ctxExpr = await tileRepo.getContextExpressionFor(
          tile.tileKey,
          targetIntention,
        );
      } catch (e) {
        if (opId == _selectSequence) {
          state = state.copyWith(
            errorMessage: 'Failed to load contextual expression: $e',
          );
        }
        return ResolvedExpression.unavailable(
          intention: targetIntention,
          tile: tile,
          unavailableReason: 'database_error',
        );
      }
    }

    final resolved = _sentenceBuilder.resolveForIntention(
      tile,
      intention: targetIntention,
      language: lang,
      contextExpression: ctxExpr,
      requestMode: requestMode,
    );

    if (!resolved.isAvailable || resolved.sentence == null) {
      if (opId == _selectSequence) {
        state = state.copyWith(
          unavailableReason: resolved.unavailableReason ?? 'unavailable',
          clearErrorMessage: true,
        );
      }
      return resolved;
    }

    final token = MessageToken(
      tile: tile,
      intention: targetIntention,
      resolved: resolved,
      addedAt: DateTime.now().millisecondsSinceEpoch,
    );

    state = state.copyWith(
      tokens: List<MessageToken>.unmodifiable(
        replaceExisting
            ? <MessageToken>[token]
            : <MessageToken>[...state.tokens, token],
      ),
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );

    // Record usage safely without failing message composition.
    try {
      await tileRepo.recordRecent(
        tile.tileKey,
        spokenText: resolved.sentence!.text,
      );
    } catch (_) {}

    if (speakOnSelect && opId == _selectSequence) {
      try {
        await ref
            .read(communicatorSpeechServiceProvider)
            .speakResolvedExpression(resolved);
      } catch (_) {}
    }

    return resolved;
  }

  void deleteLast() {
    if (state.tokens.isEmpty) return;
    state = state.copyWith(
      tokens: List<MessageToken>.unmodifiable(
        state.tokens.sublist(0, state.tokens.length - 1),
      ),
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );
  }

  void removeAt(int index) {
    if (index < 0 || index >= state.tokens.length) return;
    final next = List<MessageToken>.from(state.tokens)..removeAt(index);
    state = state.copyWith(
      tokens: List<MessageToken>.unmodifiable(next),
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );
  }

  void clear() {
    _selectSequence++;
    try {
      ref.read(communicatorSpeechServiceProvider).stop();
    } catch (_) {}
    state = state.copyWith(
      tokens: const <MessageToken>[],
      clearUnavailableReason: true,
      clearErrorMessage: true,
    );
  }

  Future<bool> speakMessage() async {
    if (state.tokens.isEmpty) return false;
    final gapMs = ref.read(settingsProvider).clipGapMs;
    final expressions = state.tokens.map((t) => t.resolved).toList();
    return ref
        .read(communicatorSpeechServiceProvider)
        .speakResolvedSequence(expressions, gapMs: gapMs);
  }

  Future<void> stopSpeaking() async {
    await ref.read(communicatorSpeechServiceProvider).stop();
  }
}

final communicationEngineProvider = NotifierProvider<
    CommunicationEngineNotifier, CommunicationMessageState>(
  CommunicationEngineNotifier.new,
);

/// Current offline search query in the dedicated Search view.
final offlineSearchQueryProvider = StateProvider<String>((ref) => '');

/// Offline search results querying SQLite items, contextual expressions, and categories.
final offlineSearchResultsProvider = FutureProvider<OfflineSearchResult>((ref) {
  ref.watch(tileDataVersionProvider);
  final q = ref.watch(offlineSearchQueryProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref.watch(tileRepositoryProvider).searchOffline(q, includeHidden: editMode);
});

/// Caregiver-managed communication folders ordered for display.
final communicationFoldersProvider =
    FutureProvider<List<CommunicationFolder>>((ref) {
  ref.watch(tileDataVersionProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref.watch(tileRepositoryProvider).getFolders(includeHidden: editMode);
});

/// Reusable communication items associated with [folderId].
final folderTilesProvider =
    FutureProvider.family<List<CommunicationTile>, int>((ref, folderId) {
  ref.watch(tileDataVersionProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  return ref
      .watch(tileRepositoryProvider)
      .getTilesForFolder(folderId, includeHidden: editMode);
});

/// Visual override for a single tile (Hub, Category, or Item), stored per tileKey
/// so resizing one tile never alters other tiles on screen.
class TileVisualStyle {
  const TileVisualStyle({this.tileSize, this.textSize});

  /// `2` = Large, `3` = Medium (default), `4` = Compact.
  final int? tileSize;

  /// `0` = Small, `1` = Medium (default), `2` = Large.
  final int? textSize;

  TileVisualStyle copyWith({int? tileSize, int? textSize}) => TileVisualStyle(
        tileSize: tileSize ?? this.tileSize,
        textSize: textSize ?? this.textSize,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        if (tileSize != null) 'tileSize': tileSize,
        if (textSize != null) 'textSize': textSize,
      };

  factory TileVisualStyle.fromJson(Map<String, dynamic> json) => TileVisualStyle(
        tileSize: (json['tileSize'] as num?)?.toInt(),
        textSize: (json['textSize'] as num?)?.toInt(),
      );
}

class PerTileStylesNotifier extends StateNotifier<Map<String, TileVisualStyle>> {
  PerTileStylesNotifier(this._repo) : super(const <String, TileVisualStyle>{}) {
    _load();
  }

  static const String settingKey = 'per_tile_styles';
  final Repository _repo;

  Future<void> _load() async {
    try {
      final raw = await _repo.getSetting(settingKey);
      if (raw == null || raw.trim().isEmpty || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final parsed = <String, TileVisualStyle>{};
      for (final entry in decoded.entries) {
        final v = entry.value;
        if (v is Map<String, dynamic>) {
          parsed['${entry.key}'] = TileVisualStyle.fromJson(v);
        } else if (v is Map) {
          parsed['${entry.key}'] =
              TileVisualStyle.fromJson(Map<String, dynamic>.from(v));
        }
      }
      if (mounted) state = Map<String, TileVisualStyle>.unmodifiable(parsed);
    } catch (_) {}
  }

  Future<void> _persist(Map<String, TileVisualStyle> next) async {
    final encoded = jsonEncode(<String, dynamic>{
      for (final e in next.entries) e.key: e.value.toJson(),
    });
    await _repo.saveSetting(settingKey, encoded);
  }

  Future<void> setStyle(String key, {int? tileSize, int? textSize}) async {
    final prev = state[key] ?? const TileVisualStyle();
    final updated = prev.copyWith(tileSize: tileSize, textSize: textSize);
    final next = Map<String, TileVisualStyle>.from(state)..[key] = updated;
    state = Map<String, TileVisualStyle>.unmodifiable(next);
    await _persist(next);
  }

  Future<void> clearStyle(String key) async {
    if (!state.containsKey(key)) return;
    final next = Map<String, TileVisualStyle>.from(state)..remove(key);
    state = Map<String, TileVisualStyle>.unmodifiable(next);
    await _persist(next);
  }
}

final perTileStylesProvider =
    StateNotifierProvider<PerTileStylesNotifier, Map<String, TileVisualStyle>>(
  (ref) => PerTileStylesNotifier(ref.watch(repositoryProvider)),
);

/// All custom/user-uploaded tiles added by the user, displayed in Main Hub -> My Tiles.
final communicatorCustomTilesProvider =
    FutureProvider<List<CommunicationTile>>((ref) async {
  ref.watch(tileDataVersionProvider);
  final editMode = ref.watch(settingsProvider.select((s) => s.editMode));
  final tiles = await ref
      .watch(tileRepositoryProvider)
      .getSearchableTiles(includeHidden: editMode);
  return tiles.where((t) => t.isCustom).toList(growable: false);
});
