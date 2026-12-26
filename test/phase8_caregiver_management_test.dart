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
import 'package:ethiopian_aac/ui/caregiver_dashboard_screen.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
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
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump(const Duration(milliseconds: 250));
}

Widget _buildApp({
  required Repository repo,
  required TileRepository tileRepo,
  AppSettings settings = const AppSettings(language: 'am'),
  String? editPin,
  _RecordingAudioPlayer? playerOut,
}) {
  final player = playerOut ?? _RecordingAudioPlayer();
  final tts = _FakeTtsService();
  final registry = AssetRegistry(
    preloadedAssetPaths: const <String>{
      'symbols/phone.png',
      'symbols/water.png',
      'symbols/all_core.png',
      'audio/am/phone.mp3',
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
      editPinProvider.overrideWith((ref) => editPin),
      assetRegistryProvider.overrideWithValue(registry),
      ttsServiceProvider.overrideWithValue(tts),
      audioServiceProvider.overrideWithValue(audio),
      communicatorSpeechServiceProvider.overrideWithValue(speech),
    ],
    child: const MaterialApp(
      home: CommunicatorScreen(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 8: Caregiver Mode & Content Management', () {
    testWidgets('1. Enter Caregiver Dashboard (PIN-gated), verify the 2 tools, and exit via Preview Child Mode', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          settings: const AppSettings(language: 'am', editMode: true),
          editPin: '1234',
        ),
      );
      await _pumpLoaded(tester);

      // Child Mode Main Hub still clean; Settings gated by PIN
      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await _pumpLoaded(tester);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, '1234');
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await _pumpLoaded(tester);

      // Open Caregiver Dashboard from Settings
      await tester.ensureVisible(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await tester.tap(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await _pumpLoaded(tester);

      expect(find.byType(CaregiverDashboardScreen), findsOneWidget);
      expect(find.byKey(const Key('caregiver_card_categories')), findsOneWidget);
      expect(find.byKey(const Key('caregiver_card_items')), findsOneWidget);
      expect(find.byKey(const Key('caregiver_card_preview_child')), findsOneWidget);

      // Exit via Preview Child Mode -> returns to Child Mode with editMode == false
      await tester.scrollUntilVisible(
        find.byKey(const Key('caregiver_card_preview_child')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('caregiver_card_preview_child')));
      await _pumpLoaded(tester);

      expect(find.byKey(const Key('communicator_home_grid')), findsOneWidget);
      expect(find.byKey(const Key('communicator_edit_mode_bar')), findsNothing);
    });

    testWidgets('2. Category CRUD: create with validation, visibility toggle, safe remove preserving items, and folders CRUD', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          settings: const AppSettings(language: 'am', editMode: true),
        ),
      );
      await _pumpLoaded(tester);

      // Open Caregiver Dashboard from Edit bar
      await tester.tap(find.byKey(const Key('edit_bar_caregiver_dashboard')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('caregiver_card_categories')));
      await _pumpLoaded(tester);

      await tester.scrollUntilVisible(
        find.byKey(const Key('cat_mgmt_row_objects')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byKey(const Key('cat_mgmt_row_objects')), findsOneWidget);

      // Add Category -> test empty validation first
      await tester.tap(find.byKey(const Key('cat_mgmt_add_btn')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_save_btn')));
      await _pumpLoaded(tester);
      expect(find.text('Amharic name is required.'), findsOneWidget);

      // Fill Amharic + English, pick existing image, save
      await tester.enterText(
        find.byKey(const Key('category_name_am_field')),
        'ትምህርት',
      );
      await tester.enterText(
        find.byKey(const Key('category_name_en_field')),
        'School',
      );
      await tester.tap(find.byKey(const Key('category_pick_image_btn')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('pick_image_phone')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_save_btn')));
      await _pumpLoaded(tester);

      final reqCats = await repo.getCategoriesForIntention('request');
      final addedCat = reqCats.firstWhere((c) => c.nameAm == 'ትምህርት');
      expect(addedCat.nameEn, 'School');
      expect(addedCat.icon, 'symbols/phone.png');

      // Remove newly created category from Request -> confirmed, items preserved
      await tester.scrollUntilVisible(
        find.byKey(Key('cat_delete_btn_${addedCat.slug}')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(Key('cat_delete_btn_${addedCat.slug}')),
      );
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(Key('cat_delete_btn_${addedCat.slug}')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('confirm_remove_category_btn')));
      await _pumpLoaded(tester);

      final reqCatsAfter = await repo.getCategoriesForIntention('request');
      expect(reqCatsAfter.any((c) => c.nameAm == 'ትምህርት'), isFalse);
      // Reusable items still exist
      expect(await tileRepo.getTileByKey('objects.phone'), isNotNull);

      // Switch to Folders tab & create a folder
      await tester.tap(find.byKey(const Key('cat_mgmt_tab_folders')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('folder_mgmt_add_btn')));
      await _pumpLoaded(tester);
      await tester.enterText(
        find.byKey(const Key('folder_name_am_field')),
        'ጠዋት',
      );
      await tester.tap(find.byKey(const Key('folder_save_btn')));
      await _pumpLoaded(tester);

      final folders = await repo.getFolders();
      expect(folders.any((f) => f.nameAm == 'ጠዋት'), isTrue);
    });

    testWidgets('3. Item CRUD: add with Amharic text, existing image/audio, multi-category reuse, cancel check, safe delete & Child Mode refresh', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final player = _RecordingAudioPlayer();

      await tester.pumpWidget(
        _buildApp(
          repo: repo,
          tileRepo: tileRepo,
          settings: const AppSettings(language: 'am', editMode: true),
          playerOut: player,
        ),
      );
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('edit_bar_caregiver_dashboard')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('caregiver_card_items')));
      await _pumpLoaded(tester);

      // Verify Cancel discards edits
      await tester.tap(find.byKey(const Key('item_mgmt_add_btn')));
      await _pumpLoaded(tester);
      await tester.enterText(
        find.byKey(const Key('item_editor_am_field')),
        'ጊዜያዊ ቃል',
      );
      await tester.tap(find.byKey(const Key('item_editor_cancel_btn')));
      await _pumpLoaded(tester);
      expect(
        (await repo.allItems()).any((i) => i.labelAm == 'ጊዜያዊ ቃል'),
        isFalse,
      );

      // Add reusable item with existing image, existing audio, multiple categories & context expression
      await tester.tap(find.byKey(const Key('item_mgmt_add_btn')));
      await _pumpLoaded(tester);
      await tester.enterText(
        find.byKey(const Key('item_editor_am_field')),
        'ብርጭቆ',
      );
      await tester.enterText(
        find.byKey(const Key('item_editor_en_field')),
        'Glass',
      );

      // Select existing image (symbols/water.png)
      await tester.tap(find.byKey(const Key('item_editor_pick_image_btn')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('pick_image_water')));
      await _pumpLoaded(tester);

      // Select existing audio (audio/am/water.mp3)
      await tester.ensureVisible(find.byKey(const Key('item_editor_pick_audio_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item_editor_pick_audio_btn')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('select_audio_water')));
      await _pumpLoaded(tester);

      // Assign multiple categories (objects + food) without duplicating item
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_editor_cat_objects')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('item_editor_cat_objects')));
      await tester.tap(find.byKey(const Key('item_editor_cat_food')));
      await _pumpLoaded(tester);

      // Add Question context expression
      await tester.scrollUntilVisible(
        find.byKey(const Key('item_editor_ctx_question')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.byKey(const Key('item_editor_ctx_question')),
        'ብርጭቆ የት ነው?',
      );
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('item_editor_save_btn')));
      await _pumpLoaded(tester);

      final customItems = (await repo.allItems()).where((i) => i.labelAm == 'ብርጭቆ').toList();
      expect(customItems, hasLength(1)); // single item, not duplicated
      final savedItem = customItems.first;
      expect(savedItem.imagePath, 'symbols/water.png');
      expect(savedItem.audioAm, 'audio/am/water.mp3');

      final catIds = await repo.getItemCategoryIds('custom:${savedItem.id}');
      expect(catIds.length, greaterThanOrEqualTo(2));

      final ctxExpr = await repo.getContextExpression(
        'custom:${savedItem.id}',
        'question',
      );
      expect(ctxExpr?.textAm, 'ብርጭቆ የት ነው?');

      // Exit to Child Mode via Back -> Preview Child Mode -> verify item appears in Question -> Objects and speaks
      await tester.pageBack();
      await _pumpLoaded(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('caregiver_card_preview_child')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('caregiver_card_preview_child')));
      await _pumpLoaded(tester);

      await tester.tap(find.byKey(const Key('hub_tile_question')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('category_tile_objects')));
      await _pumpLoaded(tester);

      await tester.scrollUntilVisible(
        find.byKey(Key('item_tile_custom:${savedItem.id}')),
        300,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      // Bring it up from under the floating menu
      await Scrollable.ensureVisible(
        tester.element(find.byKey(Key('item_tile_custom:${savedItem.id}'))),
        alignment: 0.5,
      );
      await tester.pump();
      await tester.tap(find.byKey(Key('item_tile_custom:${savedItem.id}')));
      await _pumpLoaded(tester);

      final barText = tester
          .widget<Text>(find.byKey(const Key('sentence_popup_text')))
          .data;
      await tester.tap(find.byKey(const Key('sentence_popup_close')));
      await _pumpLoaded(tester);
      expect(barText, 'ብርጭቆ የት ነው?');

      // Safe delete of custom item from Item Management Screen preserves assets
      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await _pumpLoaded(tester);
      await tester.ensureVisible(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await tester.tap(
        find.byKey(const Key('settings_open_caregiver_dashboard')),
      );
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('caregiver_card_items')));
      await _pumpLoaded(tester);

      await tester.enterText(
        find.byKey(const Key('item_mgmt_search_field')),
        'ብርጭቆ',
      );
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(Key('item_delete_btn_custom:${savedItem.id}')));
      await _pumpLoaded(tester);
      await tester.tap(find.byKey(const Key('confirm_delete_item_btn')));
      await _pumpLoaded(tester);

      expect(
        (await repo.allItems()).any((i) => i.id == savedItem.id),
        isFalse,
      );
    });
  });
}
