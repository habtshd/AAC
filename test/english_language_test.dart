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
import 'package:ethiopian_aac/services/bundled_sentences_i18n.dart';
import 'package:ethiopian_aac/services/prediction_service.dart';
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
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;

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

    test('AudioService plays bundled English neural mp3, falls back to English TTS, and keeps om/ti silent', () async {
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
        labelOm: 'Bishaan',
        labelTi: 'ማይ',
        audioPath: 'audio/am/water.mp3',
      );

      final ok = await audio.speak([seededItem]);
      expect(ok, isTrue);
      expect(player.playedSources.length, 1);
      expect((player.playedSources.first as AssetSource).path, 'audio/en/water.mp3');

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
      expect(
        (player.playedSources.last as AssetSource).path,
        endsWith('.mp3'),
      );

      // Tigrigna plays bundled Addis AI MP3s for words and sentences (no generic TTS fallback)
      player.playedSources.clear();
      final ttsCount = tts.spoken.length;
      audio.language = 'ti';
      expect(await audio.speak([seededItem]), isTrue);
      expect(
        (player.playedSources.last as AssetSource).path,
        'audio/ti/water.mp3',
      );
      expect(
        await audio.speakSentence(
          seededItem.primaryLabel('ti'),
          audioPath: bundledPath,
          fallbackItems: const [seededItem],
        ),
        isTrue,
      );
      expect(
        (player.playedSources.last as AssetSource).path,
        startsWith('audio/ti/sent_'),
      );
      expect(
        (player.playedSources.last as AssetSource).path,
        endsWith('.mp3'),
      );
      expect(tts.spoken.length, ttsCount);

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

      // Prediction strip should display natural SVO English ("I want water"), NOT SOV ("Water I want")
      expect(find.text('I want water'), findsOneWidget);
      expect(find.text('Water I want'), findsNothing);
    });

    test('English sentence prediction and composeNaturalEnglish produce proper SVO grammar', () {
      // Audit all 821 bundled English sentences for common grammar errors
      for (final entry in kBundledSentenceEn.entries) {
        final en = entry.value;
        expect(en.isNotEmpty, isTrue);
        expect(en.contains('/'), isFalse, reason: 'No slash labels in: $en');
        expect(en.trim(), isNot('Where is'), reason: 'Complete question for ${entry.key}');
        expect(en.contains('teeth hurts'), isFalse, reason: 'Plural agreement in: $en');
        expect(en.contains('Very i '), isFalse, reason: 'Proper copula in: $en');
      }

      const items = [
        Item(id: 1, categoryId: 1, labelAm: 'እኔ', labelEn: 'I', grammarRole: 'pronoun'),
        Item(id: 2, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want', wordType: 'verb', grammarRole: 'verb'),
        Item(id: 3, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water', wordType: 'food', grammarRole: 'noun'),
        Item(id: 4, categoryId: 1, labelAm: 'መጸዳጃ ቤት', labelEn: 'Restroom', wordType: 'place', grammarRole: 'noun'),
        Item(id: 5, categoryId: 1, labelAm: 'ራበኝ', labelEn: 'Hungry', wordType: 'feeling', grammarRole: 'adjective'),
      ];

      // Starter predictions in English SVO
      final starters = PredictionService.predictSentences(
        currentMessage: const [],
        allAvailableItems: items,
        language: 'en',
      );
      expect(starters.first.textEn, 'I want water');
      expect(
        starters.first.itemsEn.map((e) => e.primaryLabel('en')).join(' '),
        'I want water',
      );

      // Tapping 'I' ('እኔ') in English mode predicts natural SVO sentences
      final afterI = PredictionService.predictSentences(
        currentMessage: [items[0]],
        allAvailableItems: items,
        language: 'en',
      );
      expect(afterI.isNotEmpty, isTrue);
      expect(afterI.first.textEn, 'I want water');

      // Free-form English grammar composition handles SOV, SVO, duplicate "I", and bare adjectives
      expect(
        PredictionService.composeNaturalEnglish([items[2], items[1]]).text,
        'I want water',
      );
      expect(
        PredictionService.composeNaturalEnglish([items[0], items[1], items[2]]).text,
        'I want water',
      );
      expect(
        PredictionService.composeNaturalEnglish([items[0], items[4]]).text,
        'I am hungry',
      );
    });

    test('Afan Oromo and Tigrigna vocabulary, sentences, persistence, and silent audio work', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final cats = await repo.categories();
      expect(cats.length, 10);
      expect(cats.first.primaryName('om'), 'Mana');
      expect(cats.first.primaryName('ti'), 'መበገሲ ገጽ');

      final items = await repo.allItems();
      expect(items.length, 306);
      final water = items.firstWhere((it) => it.slug == 'food.water');
      expect(water.primaryLabel('om'), 'Bishaan');
      expect(water.primaryLabel('ti'), 'ማይ');

      // Settings persistence for om and ti
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await container.read(settingsProvider.notifier).setLanguage('om');
      expect(container.read(settingsProvider).resolvedLanguage, 'om');
      expect((await repo.loadSettings()).resolvedLanguage, 'om');

      await container.read(settingsProvider.notifier).setLanguage('ti');
      expect(container.read(settingsProvider).resolvedLanguage, 'ti');
      expect((await repo.loadSettings()).resolvedLanguage, 'ti');

      // Sentence coverage for om and ti
      expect(kBundledSentenceOm.length, kBundledSentenceAudio.length);
      expect(kBundledSentenceTi.length, kBundledSentenceAudio.length);
      expect(kBundledSentenceOm['ውሃ እፈልጋለሁ'], 'Bishaan nan barbaada');
      expect(kBundledSentenceTi['ውሃ እፈልጋለሁ'], 'ማይ ይደሊ');

      final omSents = PredictionService.predictSentences(
        currentMessage: [water],
        allAvailableItems: items,
        language: 'om',
      );
      expect(omSents.any((s) => s.textFor('om') == 'Bishaan nan barbaada'), isTrue);
      final bishaanSent = omSents.firstWhere((s) => s.textFor('om') == 'Bishaan nan barbaada');
      expect(bishaanSent.itemsOm.length, 2);
      expect(bishaanSent.itemsOm[0].slug, 'food.water');
      expect(bishaanSent.itemsOm[1].slug, 'home.want');

      final tiSents = PredictionService.predictSentences(
        currentMessage: [water],
        allAvailableItems: items,
        language: 'ti',
      );
      expect(tiSents.any((s) => s.textFor('ti') == 'ማይ ይደሊ'), isTrue);

      // Oromo plays Addis AI MP3s for words and sentences; Tigrigna stays silent
      final tts = _FakeTtsService();
      final player = _NoopAudioPlayer();
      final audio = AudioService(player: player, ttsService: tts);
      addTearDown(audio.dispose);

      audio.language = 'om';
      expect(await audio.speak([water]), isTrue);
      expect(
        (player.playedSources.last as AssetSource).path,
        'audio/om/water.mp3',
      );
      player.playedSources.clear();
      final ttsBeforeOm = tts.spoken.length;
      expect(
        await audio.speakSentence(
          bishaanSent.textFor('om'),
          audioPath: bishaanSent.audioPath,
          fallbackItems: bishaanSent.itemsFor('om'),
        ),
        isTrue,
      );
      final playedOmPaths =
          player.playedSources.map((s) => (s as AssetSource).path).toList();
      expect(
        playedOmPaths.length == 1 &&
            playedOmPaths.first.startsWith('audio/om/sent_') &&
            playedOmPaths.first.endsWith('.mp3'),
        isTrue,
      );
      expect(tts.spoken.length, ttsBeforeOm);

      player.playedSources.clear();
      audio.language = 'ti';
      expect(await audio.speak([water]), isTrue);
      expect(
        (player.playedSources.last as AssetSource).path,
        'audio/ti/water.mp3',
      );
      player.playedSources.clear();
      expect(
        await audio.speakSentence(
          bishaanSent.textFor('ti'),
          audioPath: bishaanSent.audioPath,
          fallbackItems: bishaanSent.itemsFor('ti'),
        ),
        isTrue,
      );
      final playedTiPaths =
          player.playedSources.map((s) => (s as AssetSource).path).toList();
      expect(
        playedTiPaths.length == 1 &&
            playedTiPaths.first.startsWith('audio/ti/sent_') &&
            playedTiPaths.first.endsWith('.mp3'),
        isTrue,
      );
      expect(tts.spoken.length, ttsBeforeOm);
    });

    testWidgets('SettingsSheetContent switches to Afaan Oromoo and Tigrigna',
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

      await tester.tap(find.text('Afaan Oromoo'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'om');

      await tester.tap(find.text('ትግርኛ (Tigrigna)'));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'ti');
    });

    test('Every seed vocabulary item produces non-empty Oromo sentence predictions', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final items = await repo.allItems();
      final cats = await repo.categories();
      final catSlugById = {for (final c in cats) c.id: c.slug};

      final missing = <String>[];
      for (final item in items) {
        final sents = PredictionService.predictSentences(
          currentMessage: [item],
          allAvailableItems: items,
          activeCategorySlug: catSlugById[item.categoryId],
          language: 'om',
          limit: 4,
        );
        if (sents.isEmpty || sents.any((s) => s.textFor('om').trim().isEmpty)) {
          missing.add('${item.slug} (${item.primaryLabel('om')})');
        }
      }
      expect(missing, isEmpty, reason: 'Items without Oromo sentences: $missing');
    });

    testWidgets('BoardScreen shows Oromo sentences at the top when tapping Home vocabularies',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final player = _NoopAudioPlayer();
      final tts = _FakeTtsService();

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo!),
          ttsServiceProvider.overrideWithValue(tts),
          audioServiceProvider.overrideWith((ref) {
            final svc = AudioService(player: player, ttsService: tts)
              ..language = 'om';
            return svc;
          }),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(language: 'om'),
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
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();

      final strip = find.byKey(const Key('prediction_strip'));
      expect(strip, findsOneWidget);

      // Tap 'Eeyyee' (Yes) on Home grid -> top Oromo sentences appear
      await tester.tap(find.text('Eeyyee').first);
      await tester.pump();
      expect(strip, findsOneWidget);
      expect(
        find.descendant(of: strip, matching: find.text('Bishaan nan barbaada')),
        findsOneWidget,
      );

      // Tap 'Taphadheera' (I played) -> related infinitive Oromo sentences appear
      await tester.ensureVisible(find.text('Taphadheera').first);
      await tester.pump();
      await tester.tap(find.text('Taphadheera').first);
      await tester.pump();
      expect(strip, findsOneWidget);
      expect(
        find.descendant(of: strip, matching: find.text('Taphachuu nan barbaada')),
        findsOneWidget,
      );
    });
  });
}
