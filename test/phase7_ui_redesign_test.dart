import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/shared_library_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_responsive.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/communicator_widgets.dart';
import 'package:ethiopian_aac/ui/quick_add_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedSources = <String>[];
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

class _FakeTtsService implements TtsService {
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
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spoken.add((language, text));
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
    _omNotifier.dispose();
    _tiNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

Future<void> _pumpLoaded(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
  await tester.pump(const Duration(milliseconds: 60));
}

Widget _buildTestApp({
  required Repository repo,
  required TileRepository tileRepo,
  AppSettings settings = const AppSettings(language: 'am'),
  _RecordingAudioPlayer? playerOut,
  _FakeTtsService? ttsOut,
  double textScale = 1.0,
}) {
  final player = playerOut ?? _RecordingAudioPlayer();
  final tts = ttsOut ?? _FakeTtsService();
  final registry = AssetRegistry(
    preloadedAssetPaths: const <String>{
      'audio/am/sent_fcf29b14.mp3',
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
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        );
      },
      home: const CommunicatorScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryRepository baseSeedRepo;

  setUpAll(() async {
    baseSeedRepo = await InMemoryRepository.loadFromSeed();
  });

  group('Phase 7: Main Hub & UI Redesign', () {
    testWidgets('1. Renders all 6 Main Hub destinations and Settings button', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tileRepo = TileRepository(repository: baseSeedRepo);
      await tester.runAsync(() => tileRepo.preload());
      await tester.pumpWidget(_buildTestApp(repo: baseSeedRepo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      expect(find.byKey(const Key('communicator_home_grid')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_greeting')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_response')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_request_want')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_question')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_preference')), findsOneWidget);
      expect(find.byKey(const Key('hub_tile_my_custom_tiles')), findsOneWidget);
      expect(find.byKey(const Key('communicator_settings_button')), findsOneWidget);
      expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
      expect(find.byKey(const Key('communicator_yes_no_help_bar')), findsOneWidget);
      expect(find.byKey(const Key('communicator_overlapped_bottom_menu')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('2 & 3. Direct Greeting/Response and Request (7), Question (6), Preference (2) category flows', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tileRepo = TileRepository(repository: baseSeedRepo);
      await tester.runAsync(() => tileRepo.preload());
      await tester.pumpWidget(_buildTestApp(repo: baseSeedRepo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      // Greeting -> direct items
      await tester.tap(find.byKey(const Key('hub_tile_greeting')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_greetings.hello')), findsOneWidget);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Response -> direct items
      await tester.tap(find.byKey(const Key('hub_tile_response')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_home.yes')), findsOneWidget);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Request -> 6 categories -> Objects -> Phone (Body Parts moved to Pain Hub)
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      for (final slug in ['food', 'people', 'animals', 'objects', 'places']) {
        expect(find.byKey(Key('category_tile_$slug')), findsOneWidget);
      }
      expect(find.byKey(const Key('category_tile_body')), findsNothing);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_objects.phone')), findsOneWidget);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Pain Hub -> pinned health/medicine tiles first, followed by Body Parts
      await tester.tap(find.byKey(const Key('hub_tile_pain')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('communicator_category_grid')), findsOneWidget);
      expect(find.byKey(const Key('item_tile_feelings.pain')), findsOneWidget);
      expect(find.byKey(const Key('item_tile_objects.medicine')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_tile_body.head')),
        120,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(find.byKey(const Key('item_tile_body.head')), findsOneWidget);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Feelings Hub -> emotion tiles visible, medical pain tiles hidden
      await tester.tap(find.byKey(const Key('hub_tile_feelings')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_feelings.happy')), findsOneWidget);
      expect(find.byKey(const Key('item_tile_feelings.pain')), findsNothing);
      expect(find.byKey(const Key('item_tile_feelings.bandage')), findsNothing);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Question -> 6 categories
      await tester.tap(find.byKey(const Key('hub_tile_question')));
      await _pumpLoaded(tester);
      for (final slug in ['food', 'people', 'animals', 'objects', 'places']) {
        expect(find.byKey(Key('category_tile_$slug')), findsOneWidget);
      }
      expect(find.byKey(const Key('category_tile_body')), findsNothing);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);

      // Preference -> People and Animals only
      await tester.tap(find.byKey(const Key('hub_tile_preference')));
      await _pumpLoaded(tester);
      for (final slug in ['people', 'animals']) {
        expect(find.byKey(Key('category_tile_$slug')), findsOneWidget);
      }
      for (final slug in ['food', 'objects', 'places', 'feelings']) {
        expect(find.byKey(Key('category_tile_$slug')), findsNothing);
      }
    });

    testWidgets('4 & 5. Preserves message across navigation; Speak, Delete Last, and Clear work', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final player = _RecordingAudioPlayer();
      final tts = _FakeTtsService();
      final tileRepo = TileRepository(repository: baseSeedRepo);
      await tester.runAsync(() => tileRepo.preload());
      await tester.pumpWidget(
        _buildTestApp(
          repo: baseSeedRepo,
          tileRepo: tileRepo,
          playerOut: player,
          ttsOut: tts,
        ),
      );
      await _pumpLoaded(tester);

      // Select Greeting item
      await tester.tap(find.byKey(const Key('hub_tile_greeting')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('item_tile_greetings.hello')));
      await _pumpLoaded(tester);

      final searchField = tester.widget<TextField>(
        find.byKey(const Key('communicator_search_field')),
      );
      final helloText = searchField.controller!.text;
      expect(helloText, isNotEmpty);

      // Navigate back & into Request -> Objects -> Phone; message must persist
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('communicator_search_field')))
            .controller!
            .text,
        helloText,
      );

      // Selecting a new tile replaces the previous sentence cleanly (single-sentence bar)
      await tester.tap(find.byKey(const Key('item_tile_objects.phone')));
      await _pumpLoaded(tester);

      final combinedText = tester
          .widget<TextField>(find.byKey(const Key('communicator_search_field')))
          .controller!
          .text;
      expect(combinedText, 'ስልክ እፈልጋለሁ');

      // Wait for selectTile speech to finish so Speak button is in Speak state
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await _pumpLoaded(tester);

      // Speak current message
      player.playedSources.clear();
      await tester.tap(find.byKey(const Key('communicator_speak_button')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 180)),
      );
      await _pumpLoaded(tester);
      expect(player.playedSources, contains('audio/am/sent_fcf29b14.mp3'));

      // Delete last selection -> empty message bar
      await tester.tap(find.byKey(const Key('communicator_delete_button')));
      await _pumpLoaded(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('communicator_search_field')))
            .controller!
            .text,
        isEmpty,
      );

      // Select again then Clear -> empty message bar
      await tester.tap(find.byKey(const Key('item_tile_objects.phone')));
      await _pumpLoaded(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('communicator_search_field')))
            .controller!
            .text,
        'ስልክ እፈልጋለሁ',
      );
      await tester.tap(find.byKey(const Key('communicator_clear_button')));
      await _pumpLoaded(tester);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('communicator_search_field')))
            .controller!
            .text,
        isEmpty,
      );
    });

    testWidgets('6. Favorites star toggle updates Favorites screen immediately and persists', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);

      // Star objects.phone
      await tester.tap(find.byKey(const Key('fav_btn_objects.phone')));
      await _pumpLoaded(tester);
      expect(await repo.getFavoriteKeys(), ['objects.phone']);

      // Navigate to Favorites -> item appears
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.ensureVisible(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await tester.tap(find.byKey(const Key('hub_tile_my_custom_tiles')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_favorites')));
      await _pumpLoaded(tester);

      expect(find.byKey(const Key('favorites_screen_view')), findsOneWidget);
      expect(find.byKey(const Key('item_tile_objects.phone')), findsOneWidget);

      // Unstar from Favorites -> immediately removed
      await tester.tap(find.byKey(const Key('fav_btn_objects.phone')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('item_tile_objects.phone')), findsNothing);
      expect(await repo.getFavoriteKeys(), isEmpty);
    });

    testWidgets('7 & 8. Responsive across phone/tablet portrait & landscape, high contrast, and 1.5x text scale without overflow', (tester) async {
      const viewports = <Size>[
        Size(390, 844), // Phone portrait
        Size(844, 390), // Phone landscape
        Size(768, 1024), // Tablet portrait
        Size(1024, 768), // Tablet landscape
      ];

      final tileRepo = TileRepository(repository: baseSeedRepo);
      await tester.runAsync(() => tileRepo.preload());

      for (final size in viewports) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          _buildTestApp(
            repo: baseSeedRepo,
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

        expect(find.byKey(const Key('hub_tile_greeting')), findsOneWidget);
        expect(find.byKey(const Key('hub_tile_my_custom_tiles')), findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'Overflow/exception on $size');

        // Also test Request -> Objects with Delete + Clear + Speak visible on this viewport
        await tester.tap(find.byKey(const Key('hub_tile_request_want')));
        await _pumpLoaded(tester);
        await _pumpLoaded(tester);
        await tester.ensureVisible(find.byKey(const Key('category_tile_objects')));
        await tester.tap(find.byKey(const Key('category_tile_objects')));
        await _pumpLoaded(tester);
        final firstItemTile = find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(CommunicatorTileCard),
        ).first;
        await tester.tap(firstItemTile);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await _pumpLoaded(tester);
        if (size.shortestSide < 600) {
          // On mobile, Search opens over the tiles and the one sentence bar stays on screen
          await tester.tap(find.byKey(const Key('communicator_open_search_btn')));
          await _pumpLoaded(tester);
          expect(find.byKey(const Key('offline_search_view')), findsOneWidget);
          expect(find.byKey(const Key('offline_search_input')), findsOneWidget);
          expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
        } else {
          // On tablet/big screen, classic layout stays intact without mobile bottom menu
          expect(
            find.byKey(const Key('communicator_overlapped_bottom_menu')),
            findsNothing,
          );
          expect(find.byKey(const Key('communicator_delete_button')), findsOneWidget);
          expect(find.byKey(const Key('communicator_clear_button')), findsOneWidget);
        }
        expect(tester.takeException(), isNull, reason: 'Sentence bar overflow on $size');
      }
      tester.view.resetPhysicalSize();
    });

    testWidgets('9. Empty category, missing image, and unavailable expression render safely', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      await repo!.saveCustomWord(const CustomWordInput(
        labelAm: 'ያለ ምስል',
        labelEn: 'No Image',
        imagePath: null,
        communicatorCategory: 'things',
        templateType: 'request',
      ));
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      // Missing image renders placeholder tile cleanly (scroll down since custom items sort at end)
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      await tester.scrollUntilVisible(
        find.text('ያለ ምስል'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      await _pumpLoaded(tester);
      expect(find.text('ያለ ምስል'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Feelings has its own home button, so Preference does not list it
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('hub_tile_preference')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('category_tile_people')), findsOneWidget);
      expect(find.byKey(const Key('category_tile_feelings')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('10. Context-aware + button immediately adds Hub/Folder, Category, or Sentence with image & audio', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      // 1. On Main Hub -> + opens Folder/Hub dialog directly (no bottom sheet, no Settings)
      expect(find.byKey(const Key('communicator_directory_bar')), findsNothing);
      await tester.tap(find.byKey(const Key('communicator_quick_add_button')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('quick_add_folder_dialog')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_choose_image_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_upload_image_btn')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      await tester.tap(find.byKey(const Key('quick_add_cancel_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('quick_add_folder_dialog')), findsNothing);

      // 2. On Request Categories -> directory shows እፈልጋለሁ/ and + adds category right here
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      expect(
        tester.widget<Text>(find.byKey(const Key('communicator_directory_path'))).data,
        'እፈልጋለሁ/',
      );
      await tester.tap(find.byKey(const Key('communicator_quick_add_button')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('quick_add_category_dialog')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('quick_add_text_field')), 'አዲስ ምድብ');
      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('quick_add_category_dialog')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('intention_categories_grid_request')),
          matching: find.text('አዲስ ምድብ'),
        ),
        findsOneWidget,
      );

      // 3. On Request -> Objects -> directory shows እፈልጋለሁ/<category>/ and + adds sentence in place
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      final dirPath = tester
          .widget<Text>(find.byKey(const Key('communicator_directory_path')))
          .data!;
      expect(dirPath, startsWith('እፈልጋለሁ/'));
      expect(dirPath, endsWith('/'));
      expect(dirPath.split('/').where((s) => s.isNotEmpty).length, 2);
      await tester.tap(find.byKey(const Key('communicator_quick_add_button')));
      await _pumpLoaded(tester);
      expect(find.byKey(const Key('quick_add_sentence_dialog')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_choose_image_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_upload_image_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_record_audio_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_upload_audio_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_library_audio_btn')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);

      await tester.enterText(find.byKey(const Key('quick_add_text_field')), 'ቦርሳ እፈልጋለሁ');
      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('share_to_library_dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('share_to_library_no_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('quick_add_sentence_dialog')), findsNothing);

      // Newly added sentence tile is immediately in Request -> Objects grid (scroll down if needed)
      await tester.scrollUntilVisible(
        find.text('ቦርሳ እፈልጋለሁ'),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      await _pumpLoaded(tester);
      expect(find.text('ቦርሳ እፈልጋለሁ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Long-press asks for the caregiver PIN when one is set', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tileRepo = TileRepository(repository: baseSeedRepo);
      await tester.runAsync(() => tileRepo.preload());
      await tester.pumpWidget(_buildTestApp(repo: baseSeedRepo, tileRepo: tileRepo));
      await _pumpLoaded(tester);
      ProviderScope.containerOf(tester.element(find.byType(CommunicatorScreen)))
          .read(editPinProvider.notifier)
          .state = '1234';

      Future<void> holdAndEnter(String pin) async {
        await tester.longPress(find.byKey(const Key('hub_tile_greeting')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('tile_choice_edit')), findsNothing);
        await tester.enterText(find.byKey(const Key('communicator_pin_field')), pin);
        await tester.tap(find.byKey(const Key('communicator_pin_ok')));
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
      }

      await holdAndEnter('0000');
      expect(find.byKey(const Key('tile_choice_edit')), findsNothing);
      await holdAndEnter('1234');
      expect(find.byKey(const Key('tile_choice_edit')), findsOneWidget);
    });

    testWidgets('11. Long-press opens Spotlight Editor Popup for Category and Item tiles (size, text, sound, image)', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
      await _pumpLoaded(tester);

      // 0. Long-press a Main Hub tile -> opens spotlight hub editor
      await tester.longPress(find.byKey(const Key('hub_tile_greeting')));
      await _chooseEdit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('hub_long_press_editor_dialog')), findsOneWidget);
      expect(find.byKey(const Key('tile_spotlight_preview')), findsOneWidget);
      expect(find.byKey(const Key('hub_edit_delete_btn')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_size_section')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('quick_add_text_field')));
      await tester.enterText(find.byKey(const Key('quick_add_text_field')), 'ሰላም!');
      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('hub_long_press_editor_dialog')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('hub_tile_greeting')),
          matching: find.text('ሰላም!'),
        ),
        findsOneWidget,
      );

      // 1. Long-press a Category tile inside Request -> opens spotlight category editor
      await tester.tap(find.byKey(const Key('hub_tile_request_want')));
      await _pumpLoaded(tester);
      await _pumpLoaded(tester);
      await tester.longPress(find.byKey(const Key('category_tile_objects')));
      await _chooseEdit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('category_long_press_editor_dialog')), findsOneWidget);
      expect(find.byKey(const Key('tile_spotlight_preview')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_size_section')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('tile_size_large_btn')));
      await tester.tap(find.byKey(const Key('tile_size_large_btn')));
      await tester.ensureVisible(find.byKey(const Key('quick_add_text_field')));
      await tester.enterText(find.byKey(const Key('quick_add_text_field')), 'ቁሳቁስ');
      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('category_long_press_editor_dialog')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('intention_categories_grid_request')),
          matching: find.text('ቁሳቁስ'),
        ),
        findsOneWidget,
      );
      expect(await repo.getSetting('grid_columns'), isNull);
      final stylesAfterCat = jsonDecode(
        (await repo.getSetting('per_tile_styles'))!,
      ) as Map<String, dynamic>;
      expect((stylesAfterCat['cat_request_objects'] as Map)['tileSize'], 2);

      // 2. Long-press an Item tile -> opens spotlight tile editor with all surrounding controls
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_tile_objects.phone')),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      await _pumpLoaded(tester);
      await tester.longPress(find.byKey(const Key('item_tile_objects.phone')));
      await _chooseEdit(tester);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('tile_long_press_editor_dialog')), findsOneWidget);
      expect(find.byKey(const Key('tile_spotlight_preview')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_fav_btn')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_hide_btn')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_size_section')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_choose_image_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_upload_image_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_record_audio_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_upload_audio_btn')), findsOneWidget);
      expect(find.byKey(const Key('quick_add_library_audio_btn')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('text_size_large_btn')));
      await tester.tap(find.byKey(const Key('text_size_large_btn')));
      await tester.ensureVisible(find.byKey(const Key('quick_add_text_field')));
      await tester.enterText(find.byKey(const Key('quick_add_text_field')), 'የእኔ ስልክ');
      await tester.pump();

      // Rule: editing existing sentence text without matching audio must block save
      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('tile_long_press_editor_dialog')), findsOneWidget);
      expect(find.byKey(const Key('tile_edit_audio_required_badge')), findsOneWidget);
      expect(
        find.text('ዓረፍተ ነገሩን ስለቀየሩ የሚመሳሰል ድምፅ መቅዳት፣ መጫን ወይም መምረጥ አለብዎት።'),
        findsOneWidget,
      );

      // Selecting matching audio resolves the error and allows saving
      await tester.ensureVisible(find.byKey(const Key('quick_add_library_audio_btn')));
      await tester.tap(find.byKey(const Key('quick_add_library_audio_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const Key('select_audio_hello')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('tile_edit_audio_required_badge')), findsNothing);

      await tester.tap(find.byKey(const Key('quick_add_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('tile_long_press_editor_dialog')), findsNothing);
      expect(await repo.getSetting('text_size'), isNull);
      final stylesAfterTile = jsonDecode(
        (await repo.getSetting('per_tile_styles'))!,
      ) as Map<String, dynamic>;
      expect((stylesAfterTile['objects.phone'] as Map)['textSize'], 2);
      expect((stylesAfterTile['cat_request_objects'] as Map)['tileSize'], 2);
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_tile_objects.phone')),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      await _pumpLoaded(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('item_tile_objects.phone')),
          matching: find.text('የእኔ ስልክ'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '12. Long-press Delete removes user Hub folder and hides built-in Hub tile',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());
        final folderId = await tester.runAsync(
          () => repo.saveFolder(
            const CommunicationFolder(
              nameAm: 'ሙከራ ማህደር',
              nameEn: 'Test Folder',
              sortOrder: 0,
              isVisible: true,
              createdAt: 1000,
            ),
          ),
        );

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        // Library tile is visible on the Main Hub
        expect(find.byKey(const Key('hub_tile_shared_library')), findsOneWidget);

        // User-created Hub folder appears on Main Hub and opens folder editor on long-press
        final folderKey = Key('hub_folder_tile_$folderId');
        await tester.scrollUntilVisible(
          find.byKey(folderKey),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await _pumpLoaded(tester);
        expect(find.byKey(folderKey), findsOneWidget);

        await tester.longPress(find.byKey(folderKey));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('folder_long_press_editor_dialog')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('hub_edit_delete_btn')), findsOneWidget);
        expect(find.byType(Icon), findsNothing);

        await tester.ensureVisible(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.tap(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('folder_long_press_editor_dialog')),
          findsNothing,
        );
        expect(find.byKey(folderKey), findsNothing);
        expect(await tester.runAsync(() => repo.getFolders()), isEmpty);

        // Built-in Hub tile long-press Delete hides it from Main Hub
        await tester.scrollUntilVisible(
          find.byKey(const Key('hub_tile_greeting')),
          -200,
          scrollable: find.byType(Scrollable).last,
        );
        await _pumpLoaded(tester);
        await tester.longPress(find.byKey(const Key('hub_tile_greeting')));
        await _chooseEdit(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('hub_edit_delete_btn')), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.tap(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const Key('hub_long_press_editor_dialog')),
          findsNothing,
        );
        expect(find.byKey(const Key('hub_tile_greeting')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '13. Settings Main Hub Cards toggles restore accidentally deleted default hubs',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        // Library tile is visible on the Main Hub
        expect(find.byKey(const Key('hub_tile_shared_library')), findsOneWidget);

        // Hide My Tiles via long-press -> Delete
        await tester.scrollUntilVisible(
          find.byKey(const Key('hub_tile_my_custom_tiles')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await _pumpLoaded(tester);
        await tester.longPress(find.byKey(const Key('hub_tile_my_custom_tiles')));
        await _chooseEdit(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.ensureVisible(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.tap(find.byKey(const Key('hub_edit_delete_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('hub_tile_my_custom_tiles')), findsNothing);

        // Open Settings and scroll to My Tiles toggle
        await tester.tap(find.byKey(const Key('communicator_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        // The profile avatar is the only icon on the Settings page
        expect(find.byType(Icon), findsOneWidget);
        expect(find.byIcon(Icons.person_rounded), findsOneWidget);

        final toggleFinder =
            find.byKey(const Key('settings_hub_toggle_my_custom_tiles'));
        await tester.scrollUntilVisible(
          toggleFinder,
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await _pumpLoaded(tester);
        expect(tester.widget<SwitchListTile>(toggleFinder).value, isFalse);

        // Toggle back ON
        await tester.tap(toggleFinder);
        await _pumpLoaded(tester);
        expect(tester.widget<SwitchListTile>(toggleFinder).value, isTrue);

        // Return to Main Hub -> My Tiles is restored
        await tester.tap(find.byKey(const Key('settings_back_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.scrollUntilVisible(
          find.byKey(const Key('hub_tile_my_custom_tiles')),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('hub_tile_my_custom_tiles')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '14. Selecting an image shows animated uploading indicator until upload finishes',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(() => quickAddUploadImageOverride = null);

        final uploadCompleter = Completer<String?>();
        quickAddUploadImageOverride = (onFileSelected) {
          onFileSelected();
          return uploadCompleter.future;
        };

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        // Library tile is visible on the Main Hub
        expect(find.byKey(const Key('hub_tile_shared_library')), findsOneWidget);

        // Open Hub long-press editor and trigger photo upload
        await tester.longPress(find.byKey(const Key('hub_tile_greeting')));
        await _chooseEdit(tester);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        await tester.ensureVisible(
          find.byKey(const Key('quick_add_upload_image_btn')),
        );
        await tester.tap(find.byKey(const Key('quick_add_upload_image_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Animated uploading spinner, linear progress, and Amharic label are visible while uploading
        expect(find.byKey(const Key('image_uploading_indicator')), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.text('ምስል በመጫን ላይ...'), findsOneWidget);
        expect(find.byType(Icon), findsNothing);

        // Complete upload and verify indicator clears + selected filename shows
        uploadCompleter.complete('symbols/dog.png');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('image_uploading_indicator')), findsNothing);
        expect(find.text('dog.png'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '15. Mobile portrait uses standard status/nav SafeArea spacing and 2x3 adaptable grid',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final spec = CommunicatorLayoutSpec.fromConstraints(
          viewportSize: const Size(390, 766),
          preferredColumns: 5,
          textSizeIndex: 1,
          textScaleFactor: 1.0,
        );
        expect(spec.isPhonePortrait, isTrue);
        expect(spec.computeHubColumns(366), 2);
        expect(spec.computeRequestsColumns(366), 2);
        expect(spec.computeCategoryColumns(366), 2);
        final tileW = (366 - spec.gridSpacing) / 2;
        const availH = 520.0;
        final tileH = spec.computeTileHeight(tileW, availableHeight: availH);
        expect(3 * tileH + 2 * spec.gridSpacing <= availH + 0.5, isTrue);

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 44, bottom: 34),
              viewPadding: EdgeInsets.only(top: 44, bottom: 34),
            ),
            child: _buildTestApp(repo: repo, tileRepo: tileRepo),
          ),
        );
        await _pumpLoaded(tester);

        // Greeting and Response sit on the first 2-column row at the same Y
        final greetingRect =
            tester.getRect(find.byKey(const Key('hub_tile_greeting')));
        final responseRect =
            tester.getRect(find.byKey(const Key('hub_tile_response')));
        final requestRect =
            tester.getRect(find.byKey(const Key('hub_tile_request_want')));
        expect(greetingRect.top, closeTo(responseRect.top, 2.0));
        expect(requestRect.top, greaterThan(greetingRect.bottom - 1.0));
        // Respects standard status bar (44px) and bottom system bar (34px) spacing
        expect(greetingRect.top, greaterThan(44.0));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '16. Compact 1-row bottom menu removes top Keyboard btn & houses Home, Search, +, Settings',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());
        final player = _RecordingAudioPlayer();

        await tester.pumpWidget(
          _buildTestApp(
            repo: repo,
            tileRepo: tileRepo,
            playerOut: player,
            settings: const AppSettings(language: 'am', showAmharicKeyboard: true),
          ),
        );
        await _pumpLoaded(tester);

        // Top Keyboard button is hidden; the sentence bar (message + Speak) always stays on screen
        expect(find.byKey(const Key('communicator_keyboard_button')), findsNothing);
        expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);

        // Compact 1-row bottom menu contains Home, Search, +, Settings
        expect(
          find.byKey(const Key('communicator_overlapped_bottom_menu')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('communicator_home_button')), findsOneWidget);
        expect(
          find.byKey(const Key('communicator_open_search_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('communicator_quick_add_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('communicator_settings_button')),
          findsOneWidget,
        );
        // Yes/No/Help are core words: always on screen in one fixed place
        for (final word in ['yes', 'no', 'help']) {
          expect(find.byKey(Key('fixed_bar_$word')), findsOneWidget);
        }
        expect(find.byType(Icon), findsNothing);

        await tester.tap(find.byKey(const Key('fixed_bar_yes')));
        await _pumpLoaded(tester);

        // Search opens a single minimal overlapped search bar (only one sentence bar)
        await tester.tap(find.byKey(const Key('communicator_open_search_btn')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
        expect(find.byKey(const Key('offline_search_view')), findsOneWidget);
        expect(find.byKey(const Key('offline_search_input')), findsOneWidget);
        // Main Hub remains mounted underneath the overlapped search bar
        expect(find.byKey(const Key('hub_tile_greeting')), findsOneWidget);
        // Only the search panel's own search and close icons are shown
        expect(find.byType(Icon), findsNWidgets(2));
        expect(find.byIcon(Icons.search_rounded), findsOneWidget);
        expect(find.byIcon(Icons.close_rounded), findsOneWidget);

        // Typing shows compact floating dropdown results and tapping speaks on the same page
        await tester.enterText(find.byKey(const Key('offline_search_input')), 'ውሃ');
        await _pumpLoaded(tester);
        final waterMatch = find.byKey(const Key('search_result_tile_food.water'));
        expect(waterMatch, findsOneWidget);
        await tester.tap(waterMatch);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await _pumpLoaded(tester);

        // Close minimal overlapped search via × button
        await tester.tap(find.byKey(const Key('inline_search_close_btn')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('offline_search_view')), findsNothing);
        expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
        expect(find.byKey(const Key('hub_tile_greeting')), findsOneWidget);

        // Navigate into Greeting -> compact Back + breadcrumb shows below the sentence bar
        await tester.tap(find.byKey(const Key('hub_tile_greeting')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('hub_tile_greeting')), findsNothing);
        expect(find.byKey(const Key('communicator_sentence_bar')), findsOneWidget);
        expect(find.byKey(const Key('communicator_directory_bar')), findsOneWidget);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);

        await tester.tap(find.byKey(const Key('communicator_home_button')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('hub_tile_greeting')), findsOneWidget);

        // Tap Settings -> navigates to Settings page
        await tester.tap(find.byKey(const Key('communicator_settings_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('settings_back_button')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '17. Share to Library Yes/No prompt publishes item and Shared Library browser copies to destination',
      (tester) async {
        SharedLibraryService.instance.resetMemory();
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        // Library tile is visible on the Main Hub
        expect(find.byKey(const Key('hub_tile_shared_library')), findsOneWidget);

        // Navigate to Request -> Objects
        await tester.tap(find.byKey(const Key('hub_tile_request_want')));
        await _pumpLoaded(tester);
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('category_tile_objects')));
        await _pumpLoaded(tester);

        // Open Quick Add Sentence and save + tap Yes on Share to Library
        await tester.tap(find.byKey(const Key('communicator_quick_add_button')));
        await _pumpLoaded(tester);
        await tester.enterText(
            find.byKey(const Key('quick_add_text_field')), 'አዲስ መጽሐፍ');
        await tester.tap(find.byKey(const Key('quick_add_save_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('share_to_library_dialog')), findsOneWidget);
        await tester.tap(find.byKey(const Key('share_to_library_yes_btn')));
        await _pumpLoaded(tester);

        // Open Quick Add -> Browse Shared Library -> Add to Mine
        await tester.tap(find.byKey(const Key('communicator_quick_add_button')));
        await _pumpLoaded(tester);
        await tester.ensureVisible(
            find.byKey(const Key('quick_add_open_library_btn')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('quick_add_open_library_btn')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('shared_library_browser_dialog')),
            findsOneWidget);
        expect(find.text('አዲስ መጽሐፍ'), findsOneWidget);

        final addBtn = find.byKey(const Key('library_add_item_1'));
        expect(addBtn, findsOneWidget);
        await tester.tap(addBtn);
        await _pumpLoaded(tester);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '18. Long-press Move to Top and Move/Swap reorder tiles in category',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 768);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        // Library tile is visible on the Main Hub
        expect(find.byKey(const Key('hub_tile_shared_library')), findsOneWidget);

        // Navigate to Greeting (direct tiles grid)
        await tester.tap(find.byKey(const Key('hub_tile_greeting')));
        await _pumpLoaded(tester);

        final initialTiles = await tester.runAsync(
          () => tileRepo.getDirectTilesForIntention(
            CommunicationIntention.greeting,
          ),
        );
        expect(initialTiles!.length, greaterThan(1));

        // Move to Top was removed: tiles are rearranged by dragging in edit mode.
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '19. Request sub-hubs split I want... and Give me... and wire Give me... to bundled Please give me X',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final repo =
            await tester.runAsync(() => InMemoryRepository.loadFromSeed());
        final tileRepo = TileRepository(repository: repo!);
        await tester.runAsync(() => tileRepo.preload());

        await tester.pumpWidget(_buildTestApp(repo: repo, tileRepo: tileRepo));
        await _pumpLoaded(tester);

        // Feelings is now an independent Main Hub tile on Home
        expect(find.byKey(const Key('hub_tile_feelings')), findsOneWidget);
        await tester.tap(find.byKey(const Key('hub_tile_feelings')));
        await _pumpLoaded(tester);
        expect(find.byKey(const Key('communicator_back_button')), findsOneWidget);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);

        await tester.tap(find.byKey(const Key('hub_tile_request_give_me')));
        await _pumpLoaded(tester);

        // Give me... -> filters to categories with bundled 'እባክህ X ስጠኝ'
        await _pumpLoaded(tester);

        expect(find.byKey(const Key('category_tile_food')), findsOneWidget);
        expect(find.byKey(const Key('category_tile_objects')), findsOneWidget);
        expect(find.byKey(const Key('category_tile_feelings')), findsNothing);
        expect(find.byKey(const Key('category_tile_people')), findsNothing);
        expect(find.byKey(const Key('category_tile_places')), findsNothing);

        await tester.tap(find.byKey(const Key('category_tile_objects')));
        await _pumpLoaded(tester);
        await tester.scrollUntilVisible(
          find.byKey(const Key('item_tile_objects.car')),
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.byKey(const Key('item_tile_objects.car')));
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('item_tile_objects.car')));
        await _pumpLoaded(tester);

        expect(find.text('እባክህ መኪና ስጠኝ'), findsWidgets);

        // Back home -> I want... -> Food -> Water
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('communicator_back_button')));
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('hub_tile_request_want')));
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('category_tile_food')));
        await _pumpLoaded(tester);
        await tester.scrollUntilVisible(
          find.byKey(const Key('item_tile_food.water')),
          200.0,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.ensureVisible(find.byKey(const Key('item_tile_food.water')));
        await _pumpLoaded(tester);
        await tester.tap(find.byKey(const Key('item_tile_food.water')));
        await _pumpLoaded(tester);

        expect(find.text('ውሃ እፈልጋለሁ'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

/// Long-press on a hub, category or tile now asks Edit or Move first.
/// Picks Edit so the editor opens, when the chooser is shown.
Future<void> _chooseEdit(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 300));
  final edit = find.byKey(const Key('tile_choice_edit'));
  if (edit.evaluate().isNotEmpty) {
    await tester.tap(edit);
    await tester.pump(const Duration(milliseconds: 300));
  }
}
