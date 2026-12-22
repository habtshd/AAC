import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/sentence_builder.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedSources = <String>[];
  int stopCount = 0;
  final StreamController<void> _completeController =
      StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController =
      StreamController<PlayerState>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setAudioContext(AudioContext ctx) async {}

  @override
  Future<void> stop() async {
    stopCount++;
    _stateController.add(PlayerState.stopped);
  }

  @override
  Future<void> play(
    Source source, {
    double? volume,
    double? balance,
    AudioContext? ctx,
    Duration? position,
    PlayerMode? mode,
  }) async {
    final path = switch (source) {
      AssetSource(:final path) => path,
      DeviceFileSource(:final path) => path,
      _ => source.toString(),
    };
    playedSources.add(path);
    _stateController.add(PlayerState.playing);
    scheduleMicrotask(() {
      _stateController.add(PlayerState.completed);
      _completeController.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }
}

class _RecordingTtsService implements TtsService {
  _RecordingTtsService({Set<String>? supportedLanguages})
      : supportedLanguages =
            supportedLanguages ?? const <String>{'en', 'am', 'om', 'ti'};

  final Set<String> supportedLanguages;
  final List<(String language, String text)> spoken = <(String, String)>[];

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _omNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  final ValueNotifier<TtsVoiceStatus> _tiNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) => switch (language) {
        'en' => englishStatusNotifier,
        'om' => _omNotifier,
        'ti' => _tiNotifier,
        _ => statusNotifier,
      };

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      supportedLanguages.contains(language)
          ? TtsVoiceStatus.available
          : TtsVoiceStatus.notSupported;

  @override
  Future<bool> isAmharicAvailable() async => supportedLanguages.contains('am');

  @override
  Future<bool> isLanguageAvailable(String language) async =>
      supportedLanguages.contains(language);

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    if (!supportedLanguages.contains(language)) return false;
    isSpeaking.value = true;
    spoken.add((language, text));
    isSpeaking.value = false;
    return true;
  }

  @override
  Future<void> stop() async {
    isSpeaking.value = false;
  }

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    _omNotifier.dispose();
    _tiNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

class _ThrowingContextRepo extends InMemoryRepository {
  _ThrowingContextRepo() : super(const [], const [], const []);

  @override
  Future<ContextExpression?> getContextExpression(
    String tileKey,
    String intention,
  ) {
    throw StateError('Simulated DB failure');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> createContainer({
    Repository? repoOverride,
    _RecordingAudioPlayer? playerOut,
    _RecordingTtsService? ttsOut,
    Set<String>? preloadedAssets,
    String language = 'am',
  }) async {
    final repo = repoOverride ?? await InMemoryRepository.loadFromSeed();
    final player = playerOut ?? _RecordingAudioPlayer();
    final tts = ttsOut ?? _RecordingTtsService();
    final registry = AssetRegistry(preloadedAssetPaths: preloadedAssets);
    final audio = AudioService(
      player: player,
      ttsService: tts,
      assetRegistry: registry,
    )..language = language;
    final speech = CommunicatorSpeechService(audioService: audio)
      ..language = language;

    return ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        initialSettingsProvider.overrideWithValue(AppSettings(language: language)),
        assetRegistryProvider.overrideWithValue(registry),
        ttsServiceProvider.overrideWithValue(tts),
        audioServiceProvider.overrideWithValue(audio),
        communicatorSpeechServiceProvider.overrideWithValue(speech),
      ],
    );
  }

  group('Phase 6: AAC Communication Engine', () {
    test('1. Loads all five intentions and direct Greeting/Response tiles', () async {
      final container = await createContainer();
      addTearDown(container.dispose);

      final intentions = container.read(communicationIntentionsProvider);
      expect(intentions, [
        CommunicationIntention.greeting,
        CommunicationIntention.response,
        CommunicationIntention.request,
        CommunicationIntention.question,
        CommunicationIntention.preference,
      ]);

      final greetings = await container.read(
        intentionDirectTilesProvider(CommunicationIntention.greeting).future,
      );
      final responses = await container.read(
        intentionDirectTilesProvider(CommunicationIntention.response).future,
      );
      final requestDirect = await container.read(
        intentionDirectTilesProvider(CommunicationIntention.request).future,
      );

      expect(greetings, isNotEmpty);
      expect(greetings.any((t) => t.tileKey == 'greetings.hello'), isTrue);
      expect(responses, isNotEmpty);
      expect(responses.any((t) => t.tileKey == 'home.yes'), isTrue);
      expect(requestDirect, isEmpty);
    });

    test('2. Returns exact required categories for Request (7), Question (6), and Preference (5)', () async {
      final container = await createContainer();
      addTearDown(container.dispose);

      final reqCats = await container.read(
        intentionCategoriesProvider(CommunicationIntention.request).future,
      );
      final qCats = await container.read(
        intentionCategoriesProvider(CommunicationIntention.question).future,
      );
      final prefCats = await container.read(
        intentionCategoriesProvider(CommunicationIntention.preference).future,
      );

      expect(reqCats.map((c) => c.slug).toList(), [
        'food',
        'people',
        'animals',
        'objects',
        'places',
      ]);
      expect(qCats.map((c) => c.slug).toList(), [
        'feelings',
        'food',
        'people',
        'animals',
        'objects',
        'places',
      ]);
      expect(prefCats.map((c) => c.slug).toList(), [
        'people',
        'animals',
        'objects',
        'places',
        'feelings',
      ]);

      for (final slug in reqCats.map((c) => c.slug)) {
        final tiles = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.request,
            categorySlug: slug,
          )).future,
        );
        expect(tiles, isNotEmpty, reason: 'Request/$slug should have items');
      }
    });

    test('3. Reuses one canonical item (objects.phone) across Request, Question, and Preference without duplicating assets', () async {
      final container = await createContainer();
      addTearDown(container.dispose);

      final reqObjects = await container.read(
        intentionCategoryTilesProvider((
          intention: CommunicationIntention.request,
          categorySlug: 'objects',
        )).future,
      );
      final qObjects = await container.read(
        intentionCategoryTilesProvider((
          intention: CommunicationIntention.question,
          categorySlug: 'objects',
        )).future,
      );
      final prefObjects = await container.read(
        intentionCategoryTilesProvider((
          intention: CommunicationIntention.preference,
          categorySlug: 'objects',
        )).future,
      );

      final phoneReq = reqObjects.firstWhere((t) => t.tileKey == 'objects.phone');
      final phoneQ = qObjects.firstWhere((t) => t.tileKey == 'objects.phone');
      final phonePref = prefObjects.firstWhere((t) => t.tileKey == 'objects.phone');

      expect(phoneQ.tileKey, phoneReq.tileKey);
      expect(phonePref.tileKey, phoneReq.tileKey);
      expect(phoneReq.imagePath, 'symbols/phone.png');
      expect(phoneQ.imagePath, phoneReq.imagePath);
      expect(phonePref.imagePath, phoneReq.imagePath);
      expect(phoneReq.audioFor('am'), 'audio/am/phone.mp3');
      expect(phoneQ.audioFor('am'), phoneReq.audioFor('am'));
      expect(phonePref.audioFor('am'), phoneReq.audioFor('am'));
    });

    test('4. Resolves distinct contextual Amharic expressions, prioritizes ContextExpression, and handles unavailable state safely', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final container = await createContainer(repoOverride: repo);
      addTearDown(container.dispose);

      final tileRepo = container.read(tileRepositoryProvider);
      final phone = (await tileRepo.getTileByKey('objects.phone'))!;
      final mom = (await tileRepo.getTileByKey('people.mom'))!;
      final happy = (await tileRepo.getTileByKey('feelings.happy'))!;
      const builder = SentenceBuilder();

      // Default context-aware resolution across intentions for objects.phone (ስልክ)
      final reqRes = builder.resolveForIntention(
        phone,
        intention: CommunicationIntention.request,
        language: 'am',
      );
      final qRes = builder.resolveForIntention(
        phone,
        intention: CommunicationIntention.question,
        language: 'am',
      );
      final prefRes = builder.resolveForIntention(
        phone,
        intention: CommunicationIntention.preference,
        language: 'am',
      );

      expect(reqRes.isAvailable, isTrue);
      expect(reqRes.sentence!.text, 'ስልክ እፈልጋለሁ');
      expect(qRes.isAvailable, isTrue);
      expect(qRes.sentence!.text, 'ስልክ የት ነው');
      expect(prefRes.isAvailable, isTrue);
      expect(prefRes.sentence!.text, 'ስልክ እወዳለሁ');
      expect(
        {reqRes.sentence!.text, qRes.sentence!.text, prefRes.sentence!.text},
        hasLength(3),
      );

      // Bundled sentence matches for people.mom across intentions (female question + accusative preference)
      final momQ = builder.resolveForIntention(
        mom,
        intention: CommunicationIntention.question,
        language: 'am',
      );
      final momPref = builder.resolveForIntention(
        mom,
        intention: CommunicationIntention.preference,
        language: 'am',
      );
      expect(momQ.isAvailable, isTrue);
      expect(momQ.source, 'bundled_sentence');
      expect(momQ.sentence!.text, 'እናቴ የት ነች');
      expect(momQ.sentence!.bundledSentRelativePath, 'audio/am/sent_cfa9ef52.mp3');
      expect(momPref.isAvailable, isTrue);
      expect(momPref.source, 'bundled_sentence');
      expect(momPref.sentence!.text, 'እናቴን እወዳለሁ');
      expect(momPref.sentence!.bundledSentRelativePath, 'audio/am/sent_699c91ed.mp3');

      // Missing expression without fabricated Amharic
      final happyPref = builder.resolveForIntention(
        happy,
        intention: CommunicationIntention.preference,
        language: 'am',
      );
      expect(happyPref.isAvailable, isFalse);
      expect(happyPref.sentence, isNull);
      expect(happyPref.unavailableReason, 'no_preference_expression');

      // Stored ContextExpression overrides default template cleanly
      await repo.saveContextExpression(const ContextExpression(
        tileKey: 'objects.phone',
        intention: 'question',
        textAm: 'ስልኬ የት አለ?',
        audioAm: 'audio/am/sent_custom_phone_q.mp3',
        isCustomOverride: true,
      ));
      final engine = container.read(communicationEngineProvider.notifier);
      engine.selectIntention(CommunicationIntention.question);
      final storedRes = await engine.selectTile(phone);
      expect(storedRes.isAvailable, isTrue);
      expect(storedRes.source, 'context_expression');
      expect(storedRes.sentence!.text, 'ስልኬ የት አለ?');
    });

    test('5 & 7. Message builder preserves selection order across intention switches, supports deleteLast/removeAt/clear', () async {
      final container = await createContainer();
      addTearDown(container.dispose);

      final tileRepo = container.read(tileRepositoryProvider);
      final hello = (await tileRepo.getTileByKey('greetings.hello'))!;
      final phone = (await tileRepo.getTileByKey('objects.phone'))!;
      final happy = (await tileRepo.getTileByKey('feelings.happy'))!;

      final engine = container.read(communicationEngineProvider.notifier);

      // Greeting
      engine.selectIntention(CommunicationIntention.greeting);
      await engine.selectTile(hello);
      expect(container.read(communicationEngineProvider).tokens, hasLength(1));

      // Switch to Request -> previous token MUST stay intact
      engine.selectIntention(CommunicationIntention.request);
      expect(container.read(communicationEngineProvider).tokens, hasLength(1));
      await engine.selectTile(phone);

      // Switch to Preference -> select phone, then attempt unavailable feeling
      engine.selectIntention(CommunicationIntention.preference);
      await engine.selectTile(phone);
      final bad = await engine.selectTile(happy);
      expect(bad.isAvailable, isFalse);

      var state = container.read(communicationEngineProvider);
      expect(state.hasUnavailableState, isTrue);
      // Tokens preserved even after unavailable selection
      expect(state.tokens, hasLength(3));
      expect(
        state.tokens.map((t) => t.resolved.sentence!.text).toList(),
        [
          hello.labelAm,
          'ስልክ እፈልጋለሁ',
          'ስልክ እወዳለሁ',
        ],
      );
      expect(state.displayText, '${hello.labelAm} ስልክ እፈልጋለሁ ስልክ እወዳለሁ');

      // Delete last
      engine.deleteLast();
      state = container.read(communicationEngineProvider);
      expect(state.tokens, hasLength(2));
      expect(state.displayText, '${hello.labelAm} ስልክ እፈልጋለሁ');

      // Remove individual item at index 0
      engine.removeAt(0);
      state = container.read(communicationEngineProvider);
      expect(state.tokens, hasLength(1));
      expect(state.displayText, 'ስልክ እፈልጋለሁ');

      // Clear all
      engine.clear();
      state = container.read(communicationEngineProvider);
      expect(state.isEmpty, isTrue);
      expect(state.displayText, isEmpty);
    });

    test('6. Speech integration plays resolved bundled/context audio, avoids unrelated fallback, and supports sequence playback', () async {
      final player = _RecordingAudioPlayer();
      final tts = _RecordingTtsService();
      final repo = await InMemoryRepository.loadFromSeed();
      final container = await createContainer(
        repoOverride: repo,
        playerOut: player,
        ttsOut: tts,
        preloadedAssets: const {
          'audio/am/sent_fcf29b14.mp3', // ስልክ እፈልጋለሁ
          'audio/am/sent_699c91ed.mp3', // እናቴን እወዳለሁ
        },
      );
      addTearDown(container.dispose);

      final tileRepo = container.read(tileRepositoryProvider);
      final phone = (await tileRepo.getTileByKey('objects.phone'))!;
      final mom = (await tileRepo.getTileByKey('people.mom'))!;
      final engine = container.read(communicationEngineProvider.notifier);

      engine.selectIntention(CommunicationIntention.request);
      await engine.selectTile(phone);

      engine.selectIntention(CommunicationIntention.preference);
      await engine.selectTile(mom);

      final played = await engine.speakMessage();
      expect(played, isTrue);
      expect(player.playedSources, [
        'audio/am/sent_fcf29b14.mp3',
        'audio/am/sent_699c91ed.mp3',
      ]);
      expect(tts.spoken, isEmpty);

      // When bundled clip is absent for a question expression, uses TTS of that exact text and never an unrelated MP3.
      player.playedSources.clear();
      engine.clear();
      engine.selectIntention(CommunicationIntention.question);
      await engine.selectTile(phone);
      final qPlayed = await engine.speakMessage();
      expect(qPlayed, isTrue);
      expect(player.playedSources, isEmpty);
      expect(tts.spoken, [('am', 'ስልክ የት ነው')]);
    });

    test('9. Error handling: empty categories, missing media, rapid selections, and DB error do not crash', () async {
      final throwingRepo = _ThrowingContextRepo();
      final container = await createContainer(repoOverride: throwingRepo);
      addTearDown(container.dispose);

      final emptyCats = await container.read(
        intentionCategoriesProvider(CommunicationIntention.request).future,
      );
      final emptyTiles = await container.read(
        intentionCategoryTilesProvider((
          intention: CommunicationIntention.request,
          categorySlug: 'missing_slug',
        )).future,
      );
      expect(emptyCats, isEmpty);
      expect(emptyTiles, isEmpty);

      const brokenTile = CommunicationTile(
        tileKey: 'broken.item',
        slug: 'broken',
        labelAm: 'ውሃ',
        imagePath: null,
        communicatorCategory: 'requests_drink',
        templateType: 'request',
      );

      final engine = container.read(communicationEngineProvider.notifier);
      final res = await engine.selectTile(brokenTile);
      expect(res.isAvailable, isFalse);
      expect(res.unavailableReason, 'database_error');
      expect(container.read(communicationEngineProvider).errorMessage, isNotNull);

      // Rapid repeated selections on healthy repository preserve order without throwing.
      final healthyContainer = await createContainer();
      addTearDown(healthyContainer.dispose);
      final healthyEngine =
          healthyContainer.read(communicationEngineProvider.notifier);
      healthyEngine.selectIntention(CommunicationIntention.request);
      final water = (await healthyContainer
          .read(tileRepositoryProvider)
          .getTileByKey('food.water'))!;
      await Future.wait([
        healthyEngine.selectTile(water),
        healthyEngine.selectTile(water),
        healthyEngine.selectTile(water),
      ]);
      expect(
        healthyContainer.read(communicationEngineProvider).tokens,
        hasLength(3),
      );
    });

    test('resolveForIntention supports requestMode: give_me across bundled & custom tiles', () {
      const builder = SentenceBuilder();

      const waterTile = CommunicationTile(
        tileKey: 'food.water',
        slug: 'water',
        labelAm: 'ውሃ',
        labelEn: 'Water',
        imagePath: null,
        communicatorCategory: 'requests_food',
        templateType: 'request',
      );
      final waterAm = builder.resolveForIntention(
        waterTile,
        intention: CommunicationIntention.request,
        language: 'am',
        requestMode: 'give_me',
      );
      expect(waterAm.isAvailable, isTrue);
      expect(waterAm.source, 'bundled_sentence');
      expect(waterAm.sentence?.text, 'እባክህ ውሃ ስጠኝ');
      expect(waterAm.sentence?.bundledSentRelativePath, isNotNull);

      final waterEn = builder.resolveForIntention(
        waterTile,
        intention: CommunicationIntention.request,
        language: 'en',
        requestMode: 'give_me',
      );
      expect(waterEn.isAvailable, isTrue);
      expect(waterEn.sentence?.text, 'Please give me water');
      expect(waterEn.sentence?.bundledSentRelativePath, isNotNull);

      const carTile = CommunicationTile(
        tileKey: 'objects.car',
        slug: 'car',
        labelAm: 'መኪና',
        labelEn: 'Car',
        imagePath: null,
        communicatorCategory: 'requests_objects',
        templateType: 'request',
      );
      final carAm = builder.resolveForIntention(
        carTile,
        intention: CommunicationIntention.request,
        language: 'am',
        requestMode: 'give_me',
      );
      expect(carAm.isAvailable, isTrue);
      expect(carAm.sentence?.text, 'እባክህ መኪና ስጠኝ');

      const momTile = CommunicationTile(
        tileKey: 'people.mom',
        slug: 'mom',
        labelAm: 'እናቴ',
        labelEn: 'Mom',
        imagePath: null,
        communicatorCategory: 'people',
        templateType: 'request',
      );
      final momGiveMe = builder.resolveForIntention(
        momTile,
        intention: CommunicationIntention.request,
        language: 'am',
        requestMode: 'give_me',
      );
      expect(momGiveMe.isAvailable, isFalse);

      const customTile = CommunicationTile(
        tileKey: 'custom:99',
        slug: 'custom_snack',
        labelAm: 'ቆሎ',
        labelEn: 'Roasted barley',
        imagePath: null,
        communicatorCategory: 'requests_food',
        templateType: 'request',
        isCustom: true,
      );
      final customAm = builder.resolveForIntention(
        customTile,
        intention: CommunicationIntention.request,
        language: 'am',
        requestMode: 'give_me',
      );
      expect(customAm.isAvailable, isTrue);
      expect(customAm.source, 'approved_template');
      expect(customAm.sentence?.text, 'እባክህ ቆሎ ስጠኝ');

      final customEn = builder.resolveForIntention(
        customTile,
        intention: CommunicationIntention.request,
        language: 'en',
        requestMode: 'give_me',
      );
      expect(customEn.isAvailable, isTrue);
      expect(customEn.sentence?.text, 'Please give me roasted barley.');
    });

    test('request animals only allows dog, cat, goat, and chicken_animal', () async {
      const allowedKeys = <String>{
        'animals.dog',
        'animals.cat',
        'animals.goat',
        'animals.chicken_animal',
      };

      for (final lang in kCommunicatorLanguages) {
        final container = await createContainer(language: lang);
        addTearDown(container.dispose);

        final reqAnimals = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.request,
            categorySlug: 'animals',
          )).future,
        );
        expect(
          reqAnimals.map((t) => t.tileKey).toSet(),
          allowedKeys,
          reason: 'Request/animals in $lang should only expose the 4 pet/farm animals',
        );

        const builder = SentenceBuilder();
        for (final tile in reqAnimals) {
          final res = builder.resolveForIntention(
            tile,
            intention: CommunicationIntention.request,
            language: lang,
          );
          expect(res.isAvailable, isTrue, reason: '${tile.tileKey} ($lang) should be available');
          expect(res.sentence?.bundledSentRelativePath, isNotNull);
        }

        final prefAnimals = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.preference,
            categorySlug: 'animals',
          )).future,
        );
        final lion = prefAnimals.firstWhere((t) => t.tileKey == 'animals.lion');

        final lionReq = builder.resolveForIntention(
          lion,
          intention: CommunicationIntention.request,
          language: lang,
        );
        expect(lionReq.isAvailable, isFalse);
        expect(lionReq.unavailableReason, 'no_request_expression');

        final lionPref = builder.resolveForIntention(
          lion,
          intention: CommunicationIntention.preference,
          language: lang,
        );
        expect(lionPref.isAvailable, isTrue);
      }
    });

    test('Pain hub pins 6 health/medicine tiles first and hides the 5 medical tiles from Feelings', () async {
      const expectedPriority = <String>[
        'feelings.pain',
        'feelings.sick',
        'feelings.fever',
        'objects.medicine',
        'feelings.bandage',
        'feelings.injection',
      ];
      const medicalOnlyKeys = <String>{
        'feelings.pain',
        'feelings.sick',
        'feelings.fever',
        'feelings.bandage',
        'feelings.injection',
      };

      for (final lang in kCommunicatorLanguages) {
        final container = await createContainer(language: lang);
        addTearDown(container.dispose);

        final painTiles = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.request,
            categorySlug: 'body',
          )).future,
        );
        expect(
          painTiles.take(expectedPriority.length).map((t) => t.tileKey).toList(),
          expectedPriority,
          reason: 'Pain hub ($lang) must pin the 6 priority health/medicine tiles first',
        );
        expect(
          painTiles.any((t) => t.tileKey == 'body.head'),
          isTrue,
          reason: 'Pain hub ($lang) must include body part tiles after priority tiles',
        );

        final feelingsTiles = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.request,
            categorySlug: 'feelings',
          )).future,
        );
        expect(
          feelingsTiles.any((t) => t.tileKey == 'feelings.happy'),
          isTrue,
          reason: 'Feelings hub ($lang) must retain emotion tiles',
        );
        expect(
          feelingsTiles.map((t) => t.tileKey).toSet().intersection(medicalOnlyKeys),
          isEmpty,
          reason: 'Feelings hub ($lang) must not show the 5 medical pain tiles',
        );

        final reqObjects = await container.read(
          intentionCategoryTilesProvider((
            intention: CommunicationIntention.request,
            categorySlug: 'objects',
          )).future,
        );
        expect(
          reqObjects.any((t) => t.tileKey == 'objects.medicine'),
          isTrue,
          reason: 'objects.medicine ($lang) must still appear in Request -> objects',
        );
      }
    });
  });
}
