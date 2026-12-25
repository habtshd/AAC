import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/symbol_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  final List<String> played = <String>[];
  final StreamController<void> _complete = StreamController<void>.broadcast();
  final StreamController<PlayerState> _state =
      StreamController<PlayerState>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _complete.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _state.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> setAudioContext(AudioContext ctx) async {}

  @override
  Future<void> stop() async {
    if (!_state.isClosed) _state.add(PlayerState.stopped);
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
    played.add(path);
    _state.add(PlayerState.playing);
    scheduleMicrotask(() {
      if (!_state.isClosed) _state.add(PlayerState.completed);
      if (!_complete.isClosed) _complete.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    await _complete.close();
    await _state.close();
  }
}

class _FakeTtsService implements TtsService {
  _FakeTtsService({Set<String>? supportedLanguages})
      : supportedLanguages =
            supportedLanguages ?? const <String>{'en', 'am', 'om', 'ti'};

  final Set<String> supportedLanguages;
  final List<(String lang, String text)> spoken = <(String, String)>[];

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
  final ValueNotifier<String?> lastVisualFeedback =
      ValueNotifier<String?>(null);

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
  Future<bool> isLanguageAvailable(String language) async =>
      supportedLanguages.contains(language);

  @override
  Future<bool> isAmharicAvailable() => isLanguageAvailable('am');

  @override
  Future<bool> openTtsSettings() async => true;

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

  bool _disposed = false;

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    _omNotifier.dispose();
    _tiNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

class _CountingAssetBundle extends CachingAssetBundle {
  _CountingAssetBundle(this.validAssets);

  final Set<String> validAssets;
  final Map<String, int> loadCounts = <String, int>{};

  @override
  Future<ByteData> load(String key) async {
    loadCounts[key] = (loadCounts[key] ?? 0) + 1;
    if (validAssets.contains(key)) {
      return ByteData.sublistView(Uint8List.fromList(<int>[1, 2, 3, 4]));
    }
    throw FlutterError('Asset not found: $key');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 2 IMAGE validation & intelligence', () {
    test('All PNG assets in assets/symbols/ and assets/logo/ are valid PNGs with positive dimensions', () {
      final imageFiles = <File>[
        ...Directory('assets/symbols')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.png')),
        ...Directory('assets/logo')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.png')),
      ];

      expect(imageFiles.length, 329);
      for (final file in imageFiles) {
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(24), reason: 'Empty PNG: ${file.path}');
        expect(
          bytes.sublist(0, 8),
          equals(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
          reason: 'Invalid PNG header: ${file.path}',
        );
        final header = ByteData.sublistView(bytes, 16, 24);
        final width = header.getUint32(0, Endian.big);
        final height = header.getUint32(4, Endian.big);
        expect(width, greaterThan(0), reason: 'Zero width: ${file.path}');
        expect(height, greaterThan(0), reason: 'Zero height: ${file.path}');
      }
    });

    test('AssetRegistry.resolveImagePath preserves explicit paths, resolves aliases/slugs, and rejects invalid paths', () async {
      final registry = AssetRegistry(
        preloadedAssetPaths: <String>{
          'symbols/water.png',
          'symbols/yes.png',
          'symbols/custom_explicit.png',
        },
      );

      // Priority 1: Explicit valid path is preserved and never overwritten.
      const explicitTile = CommunicationTile(
        tileKey: 'food.water',
        slug: 'food.water',
        imagePath: 'symbols/custom_explicit.png',
        communicatorCategory: 'requests_drink',
        templateType: 'request',
      );
      expect(await registry.resolveImagePath(explicitTile), 'symbols/custom_explicit.png');

      // Priority 2: Verified alias (`resp_yes` -> `symbols/yes.png`).
      const aliasTile = CommunicationTile(
        tileKey: 'resp_yes',
        slug: 'resp_yes',
        communicatorCategory: 'responses',
        templateType: 'response',
      );
      expect(await registry.resolveImagePath(aliasTile), 'symbols/yes.png');

      // Priority 3: Stable bare slug (`food.water` -> `symbols/water.png`).
      const slugTile = CommunicationTile(
        tileKey: 'food.water',
        slug: 'food.water',
        communicatorCategory: 'requests_drink',
        templateType: 'request',
      );
      expect(await registry.resolveImagePath(slugTile), 'symbols/water.png');

      // Invalid traversal path cannot escape `assets/` and falls back safely.
      expect(AssetRegistry.isValidRelativeAssetPath('../secret.png'), isFalse);
      expect(AssetRegistry.isValidRelativeAssetPath('symbols/water.png'), isTrue);
      const missingTile = CommunicationTile(
        tileKey: 'missing.item',
        slug: 'missing.item',
        imagePath: '../secret.png',
        communicatorCategory: 'things',
        templateType: 'request',
      );
      expect(await registry.resolveImagePath(missingTile), isNull);
    });

    testWidgets('AacSymbol loads valid asset, handles local device file, and falls back gracefully on invalid/missing paths', (tester) async {
      final tmpDir = Directory.systemTemp.createTempSync('aac_sym_test_');
      addTearDown(() => tmpDir.deleteSync(recursive: true));
      final validPng = File('assets/symbols/water.png').readAsBytesSync();
      final localFile = File('${tmpDir.path}/local_water.png')..writeAsBytesSync(validPng);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const AacSymbol(
                  key: Key('sym_valid'),
                  path: 'symbols/water.png',
                  slug: 'water',
                  size: 64,
                ),
                AacSymbol(
                  key: const Key('sym_file'),
                  path: localFile.path,
                  slug: 'local_water',
                  size: 64,
                ),
                const AacSymbol(
                  key: Key('sym_missing'),
                  path: 'symbols/non_existent_symbol.png',
                  slug: 'non_existent_symbol',
                  size: 64,
                  fallback: Text('FALLBACK_MISSING'),
                ),
                const AacSymbol(
                  key: Key('sym_invalid'),
                  path: '../outside/bad.png',
                  slug: 'non_existent_bad',
                  size: 64,
                  fallback: Text('FALLBACK_INVALID'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sym_valid')), findsOneWidget);
      expect(find.byKey(const Key('sym_file')), findsOneWidget);
      expect(find.text('FALLBACK_MISSING'), findsOneWidget);
      expect(find.text('FALLBACK_INVALID'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 2 AUDIO validation & fallback', () {
    test('All MP3 audio files in assets/audio/{am,en,om,ti}/ have valid MP3 headers and non-zero size', () {
      for (final lang in const <String>['am', 'en', 'om', 'ti']) {
        final files = Directory('assets/audio/$lang')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.mp3'))
            .toList();
        expect(files, isNotEmpty, reason: 'No audio in $lang');
        for (final file in files) {
          final bytes = file.readAsBytesSync();
          expect(bytes.length, greaterThanOrEqualTo(200), reason: 'Tiny audio: ${file.path}');
          final isId3 = bytes.length >= 3 &&
              bytes[0] == 0x49 &&
              bytes[1] == 0x44 &&
              bytes[2] == 0x33;
          final isMpegSync = bytes.length >= 2 &&
              bytes[0] == 0xFF &&
              (bytes[1] & 0xE0) == 0xE0;
          expect(isId3 || isMpegSync, isTrue, reason: 'Invalid MP3 header: ${file.path}');
        }
      }
    });

    test('AudioService caches negative asset probes and rejects traversal paths', () async {
      final player = _FakeAudioPlayer();
      final tts = _FakeTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      final bundle = _CountingAssetBundle(<String>{'assets/audio/am/yes.mp3'});
      final registry = AssetRegistry(
        bundle: bundle,
        preloadedAssetPaths: <String>{'audio/am/yes.mp3'},
      );
      final audio = AudioService(
        player: player,
        ttsService: tts,
        assetRegistry: registry,
      );
      addTearDown(audio.dispose);

      expect(await audio.hasAssetClip('audio/am/yes.mp3'), isTrue);
      expect(await audio.hasAssetClip('audio/am/missing_clip.mp3'), isFalse);
      expect(await audio.hasAssetClip('audio/am/missing_clip.mp3'), isFalse);
      expect(await audio.hasAssetClip('../escape.mp3'), isFalse);
      // Registry answered synchronously from preloaded manifest with 0 bundle loads.
      expect(bundle.loadCounts, isEmpty);
    });

    test('AssetRegistry.resolveAudioPath strictly preserves language identity', () async {
      final registry = AssetRegistry(
        preloadedAssetPaths: <String>{
          'audio/am/embarrassed.mp3',
          'audio/en/water.mp3',
        },
      );

      const embarrassedTile = CommunicationTile(
        tileKey: 'extra:embarrassed',
        slug: 'embarrassed',
        audioByLang: <String, String>{'am': 'audio/am/embarrassed.mp3'},
        communicatorCategory: 'feelings',
        templateType: 'feeling',
      );

      expect(
        await registry.resolveAudioPath(embarrassedTile, language: 'am'),
        'audio/am/embarrassed.mp3',
      );
      expect(await registry.resolveAudioPath(embarrassedTile, language: 'en'), isNull);
      expect(await registry.resolveAudioPath(embarrassedTile, language: 'om'), isNull);
      expect(await registry.resolveAudioPath(embarrassedTile, language: 'ti'), isNull);
    });

    test('CommunicatorSpeechService falls back to TTS and handles unavailable TTS cleanly', () async {
      final player = _FakeAudioPlayer();
      final tts = _FakeTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      final audio = AudioService(player: player, ttsService: tts);
      addTearDown(audio.dispose);
      final speech = CommunicatorSpeechService(audioService: audio);

      // Synthetic custom tile without bundled recording falls back to TTS when available.
      const customTile = CommunicationTile(
        tileKey: 'custom:tts_test',
        slug: 'tts_test',
        labelEn: 'Custom Test',
        labelAm: 'ሙከራ',
        communicatorCategory: 'responses',
        templateType: 'response',
        isCustom: true,
      );
      final ttsRes = await speech.speakTile(customTile, languageOverride: 'en');
      expect(ttsRes.played, isTrue);
      expect(ttsRes.source, 'tts');
      expect(tts.spoken.last, ('en', 'Custom Test'));

      // When TTS does not support the language and no recording exists, falls back cleanly to visual/text-only (`none`).
      final noTts = _FakeTtsService(supportedLanguages: const <String>{});
      addTearDown(noTts.dispose);
      final noTtsAudio = AudioService(player: player, ttsService: noTts);
      addTearDown(noTtsAudio.dispose);
      final noTtsSpeech = CommunicatorSpeechService(audioService: noTtsAudio);
      final noneRes = await noTtsSpeech.speakTile(customTile, languageOverride: 'ti');
      expect(noneRes.played, isFalse);
      expect(noneRes.source, 'none');
    });
  });

  group('Phase 2 MAPPING & AUDIT', () {
    test('AssetRegistry.auditVocabulary maps 306+ concepts, keeps Amharic bundled and other languages in the cloud, shared symbols, and manual review queue', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final tileRepo = TileRepository(repository: repo);
      final registry = AssetRegistry();

      final report = await registry.auditVocabulary(tileRepo);

      // 306 seed items + 5 audio-backed non-deduplicated communicator_tiles = 311 concepts.
      expect(report.vocabularyMappings.length, 311);
      expect(report.invalidAssets, isEmpty);

      // Verify `food.water` conceptual mapping across image + all 4 audio languages.
      final waterMap = report.vocabularyMappings.firstWhere(
        (m) => m.conceptId == 'food.water',
      );
      expect(waterMap.translations['am'], 'ውሃ');
      expect(waterMap.translations['en'], 'Water');
      expect(waterMap.translations['om'], 'Bishaan');
      expect(waterMap.translations['ti'], 'ማይ');
      expect(waterMap.imagePath, 'symbols/water.png');
      expect(waterMap.imageStatus, AssetValidationStatus.valid);
      for (final lang in const <String>['am', 'en', 'om', 'ti']) {
        expect(File('assets/audio/$lang/water.mp3').existsSync(), isTrue);
      }
      // Only Amharic ships inside the app; the other languages come from the cloud.
      expect(waterMap.audioByLang['am'], 'audio/am/water.mp3');
      expect(waterMap.audioStatusByLang['am'], AssetValidationStatus.valid);
      for (final lang in const <String>['en', 'om', 'ti']) {
        expect(waterMap.audioStatusByLang[lang], AssetValidationStatus.missing);
      }

      // Every seed item must have a valid image and bundled Amharic audio, and a
      // recorded clip on disk (the cloud source) in the other languages.
      final seedMissing = report.missingAssets.where(
        (a) =>
            a.associatedConcepts.any((c) => c.contains('.')) &&
            (a.type == AssetType.image ||
                a.language == 'am' ||
                !File('assets/${a.path}').existsSync()),
      );
      expect(seedMissing.map((a) => a.path), isEmpty);

      // Every bundled sentence must have its Amharic clip.
      final missingAmSentences = report.missingAssets.where(
        (a) => a.assetId.startsWith('aud:missing_sent:am:'),
      );
      expect(missingAmSentences.map((a) => a.path), isEmpty);

      // Shared image consumers are tracked cleanly without duplicating files.
      expect(report.duplicateImageConsumers['symbols/pain.png'], isNotNull);
      expect(report.duplicateImageConsumers['symbols/pain.png']!.length, greaterThan(1));

      // Silent extra tiles were removed; remaining unrecorded active tiles stay flagged if any.
      final reviewConcepts =
          report.manualReviewQueue.map((r) => r.conceptId).toSet();
      expect(reviewConcepts, isNot(contains('extra:maybe')));
      expect(reviewConcepts, isNot(contains('extra:i_dont_know')));
      expect(reviewConcepts, isNot(contains('extra:break')));
      expect(reviewConcepts, isNot(contains('extra:mother')));
      // Merged into the "Shy / Embarrassed" tile.
      expect(reviewConcepts, isNot(contains('extra:embarrassed')));
      expect(reviewConcepts, contains('extra:excited'));
    });
  });

  group('Phase 2 INTEGRATION (cards, language switching, offline fallback)', () {
    testWidgets('CommunicatorScreen switches languages (am -> en -> om -> ti) and handles missing-image placeholder cards', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late InMemoryRepository repo;
      late TileRepository tileRepo;
      late AssetRegistry registry;
      await tester.runAsync(() async {
        repo = await InMemoryRepository.loadFromSeed();
        tileRepo = TileRepository(repository: repo);
        await tileRepo.preload();
        await tileRepo.addCustomWord(
          const CustomWordInput(
            labelEn: 'Custom Missing Img',
            labelAm: 'ብጁ ቃል',
            labelOm: 'Jecha Haaraa',
            labelTi: 'ሓድሽ ቃል',
            communicatorCategory: 'responses',
            templateType: 'response',
          ),
        );
        registry = AssetRegistry();
        await registry.ensureLoaded();
      });

      final player = _FakeAudioPlayer();
      final tts = _FakeTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);
      final audioService = AudioService(
        player: player,
        ttsService: tts,
        assetRegistry: registry,
      );
      addTearDown(audioService.dispose);

      for (final entry in const <(String lang, String expectedYes, String expectedWant)>[
        ('am', 'አዎ', 'እፈልጋለሁ'),
        ('en', 'Yes', 'I want...'),
        ('om', 'Eeyyee', 'Nan barbaada'),
        ('ti', 'እወ', 'ይደሊ'),
      ]) {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>('scope_${entry.$1}'),
            overrides: [
              repositoryProvider.overrideWithValue(repo),
              tileRepositoryProvider.overrideWithValue(tileRepo),
              initialSettingsProvider.overrideWithValue(
                AppSettings(
                  language: entry.$1,
                  hasCompletedOnboarding: true,
                ),
              ),
              initialSubscriptionProvider.overrideWithValue(
                SubscriptionState.proDefault(),
              ),
              audioServiceProvider.overrideWithValue(audioService),
              ttsServiceProvider.overrideWithValue(tts),
            ],
            child: const MaterialApp(home: CommunicatorScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text(entry.$2), findsWidgets);
        expect(find.text(entry.$3), findsWidgets);
      }

      // Open Response -> custom tile without image renders placeholder card cleanly.
      await tester.ensureVisible(find.byKey(const Key('hub_tile_response')));
      await tester.tap(find.byKey(const Key('hub_tile_response')));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const Key('communicator_category_grid')), findsOneWidget);
      final placeholder = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('placeholder_tile_custom:'),
      );
      await tester.scrollUntilVisible(
        placeholder,
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
        maxScrolls: 30,
      );
      await tester.pump();
      expect(placeholder, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
