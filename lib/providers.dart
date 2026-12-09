import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/models.dart';
import 'data/repository.dart';
import 'data/tile_repository.dart';
import 'services/asset_registry.dart';
import 'services/audio_service.dart';
import 'services/communicator_speech_service.dart';
import 'services/dedicated_mode_service.dart';
import 'services/device_info_service.dart';
import 'services/prediction_service.dart';
import 'services/subscription_service.dart';
import 'services/sync_service.dart';
import 'services/trial_service.dart';
import 'services/tts_service.dart';
import 'services/update_service.dart';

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
      touchDelayMs: preset.defaultTouchDelayMs,
      layoutMode: preset.defaultLayoutMode,
    );
    final repo = ref.read(repositoryProvider);
    await repo.saveSetting('active_profile', preset.id);
    await repo.saveSetting('grid_columns', '${preset.defaultGridColumns}');
    await repo.saveSetting('text_size', '${preset.defaultTextSize}');
    await repo.saveSetting('high_contrast', '${preset.defaultHighContrast}');
    await repo.saveSetting('touch_delay_ms', '${preset.defaultTouchDelayMs}');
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

final audioServiceProvider = Provider<AudioService>((ref) {
  final tts = ref.watch(ttsServiceProvider);
  final registry = ref.watch(assetRegistryProvider);
  final service = AudioService(ttsService: tts, assetRegistry: registry);
  service.language = ref.read(settingsProvider).resolvedLanguage;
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

final initialSubscriptionProvider =
    Provider<SubscriptionState>((ref) => SubscriptionState.proDefault());

final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  final repo = ref.watch(repositoryProvider);
  return SubscriptionService(repo);
});

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  @override
  SubscriptionState build() => ref.read(initialSubscriptionProvider);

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
    if (!sub.isPro) {
      final lang = ref.read(settingsProvider).resolvedLanguage;
      if (lang == 'om' || lang == 'ti') {
        await ref.read(settingsProvider.notifier).setLanguage('am');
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
