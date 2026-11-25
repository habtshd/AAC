import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/bundled_sentences.dart';
import 'package:ethiopian_aac/services/bundled_sentences_en.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';
import 'package:ethiopian_aac/ui/settings_screen.dart';

class _FakeTtsService implements TtsService {
  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier(null);

  final List<({String text, String language})> spoken = [];

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spoken.add((text: text, language: language));
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

class _NoopAudioPlayer implements AudioPlayer {
  final _completeController = StreamController<void>.broadcast();
  final _stateController = StreamController<PlayerState>.broadcast();
  final List<Source> playedSources = [];

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    playedSources.add(source);
    Future<void>.microtask(() {
      if (!_completeController.isClosed) _completeController.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('English language support', () {
    test('Model primary/secondary helpers put English first when language is en', () {
      const cat = Category(
        id: 1,
        slug: 'home',
        nameAm: 'መነሻ ገጽ',
        nameEn: 'Home',
        color: 0xFF0288D1,
        sortOrder: 0,
      );
      expect(cat.primaryName('am'), 'መነሻ ገጽ');
      expect(cat.secondaryName('am'), 'Home');
      expect(cat.primaryName('en'), 'Home');
      expect(cat.secondaryName('en'), 'መነሻ ገጽ');

      const item = Item(
        id: 1,
        categoryId: 1,
        labelAm: 'ውሃ',
        labelEn: 'Water',
      );
      expect(item.primaryLabel('am'), 'ውሃ');
      expect(item.secondaryLabel('am'), 'Water');
      expect(item.primaryLabel('en'), 'Water');
      expect(item.secondaryLabel('en'), 'ውሃ');

      const amOnly = Item(
        id: 2,
        categoryId: 1,
        labelAm: 'ብጁ',
        labelEn: null,
      );
      expect(amOnly.primaryLabel('en'), 'ብጁ');
      expect(amOnly.secondaryLabel('en'), isNull);
    });

    test('SettingsNotifier.setLanguage persists language in repository', () async {
      final repo = InMemoryRepository(const [], const [], const []);
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      expect(container.read(settingsProvider).language, 'am');
      await container.read(settingsProvider.notifier).setLanguage('en');
      expect(container.read(settingsProvider).language, 'en');

      final loaded = await repo.loadSettings();
      expect(loaded.language, 'en');
    });

    test('AudioService plays bundled English wav and falls back to English TTS', () async {
      final tts = _FakeTtsService();
      final player = _NoopAudioPlayer();
      final audio = AudioService(player: player, ttsService: tts)
        ..language = 'en';
      addTearDown(audio.dispose);

      const seededItem = Item(
        id: 1,
        categoryId: 1,
        slug: 'water',
        labelAm: 'ውሃ',
        labelEn: 'Water',
        audioPath: 'audio/am/water.mp3',
      );

      final ok = await audio.speak([seededItem]);
      expect(ok, isTrue);
      expect(player.playedSources.length, 1);
      expect((player.playedSources.first as AssetSource).path, 'audio/en/water.wav');

      const customItem = Item(
        id: 9999,
        categoryId: 1,
        slug: 'custom_unrecorded_en_xyz',
        labelAm: 'ብጁ',
        labelEn: 'Custom Phrase',
      );
      final ttsOk = await audio.speak([customItem]);
      expect(ttsOk, isTrue);
      expect(tts.spoken, [(text: 'Custom Phrase', language: 'en')]);

      final sentOk = await audio.speakSentence('I want water');
      expect(sentOk, isTrue);
      expect(tts.spoken.last, (text: 'I want water', language: 'en'));

      final bundledPath = kBundledSentenceAudio['ውሃ እፈልጋለሁ']!;
      final bundledSentOk = await audio.speakSentence(
        'I want water',
        audioPath: bundledPath,
      );
      expect(bundledSentOk, isTrue);
      expect(
        (player.playedSources.last as AssetSource).path,
        startsWith('audio/en/sent_'),
      );
      expect(kBundledSentenceEn.length, kBundledSentenceAudio.length);
    });

    testWidgets('SettingsScreen shows language switcher icon and switches to English',
        (tester) async {
      final repo = InMemoryRepository(const [], const [], const []);
      final tts = _FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.language), findsWidgets);
      expect(find.text('English (እንግሊዝኛ)'), findsOneWidget);

      await tester.tap(find.text('English (እንግሊዝኛ)'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).language, 'en');
    });

    testWidgets('SettingsSheetContent (settings modal) shows language switcher icon and switches to English',
        (tester) async {
      final repo = InMemoryRepository(const [], const [], const []);
      final tts = _FakeTtsService();
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          ttsServiceProvider.overrideWithValue(tts),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SettingsSheetContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.language), findsOneWidget);
      expect(find.text('English'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).language, 'en');
    });

    testWidgets('BoardScreen renders English first when language is en',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(
        const [
          Category(
            id: 1,
            slug: 'home',
            nameAm: 'መነሻ ገጽ',
            nameEn: 'Home',
            color: 0xFF0288D1,
            sortOrder: 0,
          ),
        ],
        const [],
        const [
          Item(
            id: 1,
            categoryId: 1,
            slug: 'water',
            labelAm: 'ውሃ',
            labelEn: 'Water',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(language: 'en'),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: BoardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Primary text on tile should be English 'Water' above Amharic 'ውሃ'
      final waterPos = tester.getTopLeft(find.text('Water').first);
      final amPos = tester.getTopLeft(find.text('ውሃ').first);
      expect(waterPos.dy, lessThan(amPos.dy));
    });
  });
}
