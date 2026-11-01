import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/models.dart';
import 'data/repository.dart';
import 'services/audio_service.dart';

/// Overridden in main() once the database is open and seeded.
final repositoryProvider =
    Provider<Repository>((ref) => throw UnimplementedError());

final initialSettingsProvider =
    Provider<AppSettings>((ref) => const AppSettings());

final categoriesProvider = FutureProvider<List<Category>>(
    (ref) => ref.watch(repositoryProvider).categories());

final itemsProvider = FutureProvider.family<List<Item>, int>(
    (ref, categoryId) => ref.watch(repositoryProvider).items(categoryId));

final selectedCategoryProvider = StateProvider<int?>((ref) => null);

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
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final audioServiceProvider = Provider<AudioService>((ref) {
  final service = AudioService();
  ref.onDispose(service.dispose);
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
