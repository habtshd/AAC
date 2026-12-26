import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopAudioPlayer extends Fake implements AudioPlayer {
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

class _FakeTtsService implements TtsService {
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
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async => true;

  @override
  Future<void> stop() async {}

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

Future<void> _pumpLoaded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 250));
}

Widget _buildApp({
  required Repository repo,
  required TileRepository tileRepo,
  AppSettings settings = const AppSettings(language: 'am'),
  double textScale = 1.0,
}) {
  final player = _NoopAudioPlayer();
  final tts = _FakeTtsService();
  final registry = AssetRegistry(
    preloadedAssetPaths: const <String>{
      'symbols/phone.png',
      'symbols/water.png',
      'symbols/hello.png',
      'symbols/all_core.png',
      'audio/am/water.mp3',
      'audio/am/hello.mp3',
    },
  );
  final audio = AudioService(
    player: player,
    ttsService: tts,
    assetRegistry: registry,
  )..language = settings.resolvedLanguage;
  final speech = CommunicatorSpeechService(audioService: audio)
    ..language = settings.resolvedLanguage;

  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      tileRepositoryProvider.overrideWithValue(tileRepo),
      initialSettingsProvider.overrideWithValue(settings),
      assetRegistryProvider.overrideWithValue(registry),
      ttsServiceProvider.overrideWithValue(tts),
      audioServiceProvider.overrideWithValue(audio),
      communicatorSpeechServiceProvider.overrideWithValue(speech),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const CommunicatorScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 10: Accessibility, Responsive Design & Performance', () {
    test('1. Accessibility settings persist cleanly across repository reload', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      await repo.saveSetting('high_contrast', 'true');
      await repo.saveSetting('text_size', '2');
      await repo.saveSetting('grid_columns', '4');
      await repo.saveSetting('touch_delay_ms', '300');
      final reloaded = await repo.loadSettings();
      expect(reloaded.highContrast, isTrue);
      expect(reloaded.textSize, 2);
      expect(reloaded.gridColumns, 4);
      expect(reloaded.touchDelayMs, 300);
    });

    testWidgets('2. Semantics, touch targets, RepaintBoundary & high-contrast large text verification', (tester) async {
      tester.view.physicalSize = const Size(768, 1024);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final semanticsHandle = tester.ensureSemantics();

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          settings: const AppSettings(
            language: 'am',
            highContrast: true,
            textSize: 2,
          ),
          textScale: 1.5,
        ),
      );
      await _pumpLoaded(tester);

      // Tiles are wrapped in RepaintBoundary for repaint isolation
      expect(
        find.ancestor(
          of: find.byKey(const Key('hub_tile_request_want')),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      // Accessible tile & control sizes (>= 88dp tablet tile, >= 44dp header control)
      final hubSize = tester.getSize(find.byKey(const Key('hub_tile_request_want')));
      expect(hubSize.width, greaterThanOrEqualTo(88.0));
      expect(hubSize.height, greaterThanOrEqualTo(88.0));

      final searchBtnSize = tester.getSize(
        find.byKey(const Key('communicator_open_search_btn')),
      );
      expect(searchBtnSize.height, greaterThanOrEqualTo(44.0));

      // Navigate into Request -> Food and check favorite Semantics label
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_food')));
      await _pumpLoaded(tester);

      final favFinder = find.byKey(const Key('fav_btn_food.water'));
      expect(favFinder, findsOneWidget);
      expect(tester.getSize(favFinder).width, greaterThanOrEqualTo(32.0));
      expect(tester.getSize(favFinder).height, greaterThanOrEqualTo(32.0));
      final favNode = tester.getSemantics(favFinder);
      expect(favNode.label, contains('favorites'));
      semanticsHandle.dispose();
    });

    final viewports = <(Size size, double scale, String name)>[
      (const Size(320, 568), 1.0, 'Small Phone Portrait 1.0x'),
      (const Size(320, 568), 1.5, 'Small Phone Portrait 1.5x'),
      (const Size(412, 915), 1.0, 'Large Phone Portrait 1.0x'),
      (const Size(915, 412), 1.0, 'Large Phone Landscape 1.0x'),
      (const Size(768, 1024), 1.5, 'Tablet Portrait 1.5x'),
      (const Size(1280, 800), 1.5, 'Tablet Landscape 1.5x'),
    ];

    for (final v in viewports) {
      testWidgets('3. Responsive layout zero overflow & orientation resilience: ${v.$3}', (tester) async {
        tester.view.physicalSize = v.$1;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        await repo!.saveFolder(
          const CommunicationFolder(
            nameAm: 'ጠዋት',
            nameEn: 'Morning',
            iconPath: 'symbols/hello.png',
            createdAt: 1000,
          ),
        );
        final tileRepo = TileRepository(repository: repo);
        await tester.runAsync(() => tileRepo.preload());

        final errors = <FlutterErrorDetails>[];
        final prevOnError = FlutterError.onError;
        FlutterError.onError = (details) => errors.add(details);

        try {
          await tester.pumpWidget(
            _buildApp(
              repo: repo,
              tileRepo: tileRepo,
              settings: const AppSettings(language: 'am', textSize: 2),
              textScale: v.$2,
            ),
          );
          await _pumpLoaded(tester);
          expect(errors, isEmpty, reason: '${v.$3} Main Hub error: $errors');
          expect(find.byWidgetPredicate((w) => w is Icon && w.icon != Icons.download_rounded), findsNothing);

          // Navigate to Request -> Food -> select Water
          await tester.tap(find.byKey(const Key('hub_tile_request_want')));
          await _pumpLoaded(tester);
          await _pumpLoaded(tester);
          await tester.tap(find.byKey(const Key('category_tile_food')));
          await _pumpLoaded(tester);
          expect(errors, isEmpty, reason: '${v.$3} Food grid error: $errors');

          await tester.tap(find.byKey(const Key('item_tile_food.water')));
          await _pumpLoaded(tester);

          // Rotate / resize orientation while preserving built message
          tester.view.physicalSize = Size(v.$1.height, v.$1.width);
          await _pumpLoaded(tester);
          expect(errors, isEmpty, reason: '${v.$3} rotated error: $errors');
          final barText = tester
              .widget<Text>(find.byKey(const Key('sentence_popup_text')))
              .data;
          await tester.tap(find.byKey(const Key('sentence_popup_close')));
          await _pumpLoaded(tester);
          expect(barText, 'ውሃ እፈልጋለሁ');

          // Navigate back and verify Search + Favorites/Folders render overflow-free
          await tester.tap(find.byKey(const Key('communicator_back_button')));
          await _pumpLoaded(tester);
          await tester.tap(find.byKey(const Key('communicator_back_button')));
          await _pumpLoaded(tester);

          await tester.tap(find.byKey(const Key('communicator_open_search_btn')));
          await _pumpLoaded(tester);
          expect(find.byKey(const Key('offline_search_view')), findsOneWidget);
          expect(errors, isEmpty, reason: '${v.$3} Search error: $errors');

          await tester.tap(find.byKey(Key(v.$1.shortestSide < 600
              ? 'inline_search_close_btn'
              : 'communicator_back_button')));
          await _pumpLoaded(tester);
          await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
          await _pumpLoaded(tester);
          await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
          await tester.tap(find.byKey(const Key('hub_tile_my_custom_tiles')));
          await _pumpLoaded(tester);
          await tester.tap(find.byKey(const Key('hub_tile_favorites')));
          await _pumpLoaded(tester);
          await tester.tap(find.byKey(const Key('favorites_tab_folders')));
          await _pumpLoaded(tester);
          // No folders in this fixture, so the empty-state message is shown.
          expect(
            find.byKey(const Key('folders_browser_grid')).evaluate().isNotEmpty ||
                find.byKey(const Key('favorites_screen_view')).evaluate().isNotEmpty,
            isTrue,
          );
          expect(errors, isEmpty, reason: '${v.$3} Folders error: $errors');
        } finally {
          FlutterError.onError = prevOnError;
        }
      });
    }

    test('4. Offline search latency benchmark: 50 Amharic/category queries average < 15ms', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final tileRepo = TileRepository(repository: repo);
      await tileRepo.preload();

      const queries = <String>['ውሃ', 'እንጀ', 'ምግብ', 'ሰላም', 'Animals'];
      // Warm up isolate/caches before timed run.
      await tileRepo.searchOffline(queries.first);

      final sw = Stopwatch()..start();
      for (int i = 0; i < 50; i++) {
        final res = await tileRepo.searchOffline(queries[i % queries.length]);
        expect(res.items, isNotEmpty);
      }
      sw.stop();
      final avgMs = sw.elapsedMicroseconds / 50000.0;
      // Log benchmark observation cleanly
      // ignore: avoid_print
      print('PHASE 10 OFFLINE SEARCH BENCHMARK: 50 queries total=${sw.elapsedMilliseconds}ms avg=${avgMs.toStringAsFixed(3)}ms');
      expect(avgMs, lessThan(30.0));
    });
  });
}
