import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/custom_word_screen.dart';
import 'package:ethiopian_aac/ui/sentences_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAudioPlayer extends Fake implements AudioPlayer {
  final List<String> playedPaths = <String>[];
  final StreamController<void> _completeCtrl =
      StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateCtrl =
      StreamController<PlayerState>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _completeCtrl.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateCtrl.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}

  @override
  Future<void> stop() async {
    _stateCtrl.add(PlayerState.stopped);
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
      UrlSource(:final url) => url,
      _ => source.toString(),
    };
    playedPaths.add(path);
    _stateCtrl.add(PlayerState.playing);
    scheduleMicrotask(() {
      if (!_stateCtrl.isClosed) {
        _stateCtrl.add(PlayerState.completed);
        _completeCtrl.add(null);
      }
    });
  }

  @override
  Future<void> dispose() async {
    await _completeCtrl.close();
    await _stateCtrl.close();
  }
}

class _TestTtsService implements TtsService {
  final List<(String lang, String text)> spoken = <(String, String)>[];

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback =
      ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> openTtsSettings() async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spoken.add((language, text));
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

Future<File> _createTestPngFile(
  Directory dir,
  String name, {
  int width = 120,
  int height = 80,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const Color(0xFF1565C0),
  );
  final pic = recorder.endRecording();
  final img = await pic.toImage(width, height);
  pic.dispose();
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(Uint8List.view(data!.buffer), flush: true);
  return file;
}

Future<File> _createValidWavFile(Directory dir, String name) async {
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(<int>[
    0x52, 0x49, 0x46, 0x46, // RIFF
    0x24, 0x00, 0x00, 0x00,
    0x57, 0x41, 0x56, 0x45, // WAVE
    0x66, 0x6D, 0x74, 0x20, // fmt
    0x10, 0x00, 0x00, 0x00,
    0x01, 0x00, 0x01, 0x00,
    0x44, 0xAC, 0x00, 0x00,
    0x88, 0x58, 0x01, 0x00,
    0x02, 0x00, 0x10, 0x00,
    0x64, 0x61, 0x74, 0x61, // data
    0x00, 0x00, 0x00, 0x00,
  ], flush: true);
  return file;
}

Future<void> _pumpSettleSafe(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Universal tile editing (pictogram, audio, 4-language vocabularies)',
      () {
    late InMemoryRepository repo;
    late TileRepository tileRepo;
    late Directory tempDir;

    setUp(() async {
      repo = await InMemoryRepository.loadFromSeed();
      tileRepo = TileRepository(repository: repo);
      await tileRepo.preload();
      tempDir =
          await Directory.systemTemp.createTemp('eth_aac_universal_edit_');
    });

    tearDown(() async {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      if (await tempDir.exists()) {
        try {
          await tempDir.delete(recursive: true);
        } catch (_) {}
      }
    });

    test(
        'Built-in word override saves image, 4-lang audio + TTS deletion, 4-lang labels, backup/restore, and reset to default',
        () async {
      final imgFile = await _createTestPngFile(tempDir, 'water_custom.png');
      final enAudio = await _createValidWavFile(tempDir, 'water_en.wav');
      final amAudio = await _createValidWavFile(tempDir, 'water_am.wav');
      final omAudio = await _createValidWavFile(tempDir, 'water_om.wav');
      final tiAudio = await _createValidWavFile(tempDir, 'water_ti.wav');

      // Save with all 4 languages' custom audio first
      await tileRepo.saveTileOverride(
        'food.water',
        CustomWordInput(
          labelEn: 'Cold Water',
          labelAm: 'ቀዝቃዛ ውሃ',
          labelOm: 'Bishaan qorraa',
          labelTi: 'ዝሑል ማይ',
          imagePath: imgFile.path,
          audioEn: enAudio.path,
          audioAm: amAudio.path,
          audioOm: omAudio.path,
          audioTi: tiAudio.path,
          communicatorCategory: 'requests_drink',
          templateType: 'request',
          sentenceOverrideEn: 'Give me cold water',
        ),
      );
      final withAll4Audio = await tileRepo.getTileByKey('food.water');
      expect(withAll4Audio?.audioFor('ti'), tiAudio.path);

      // Delete Tigrigna audio while preserving the rest -> cleans up old file and falls back to TTS
      await tileRepo.saveTileOverride(
        'food.water',
        CustomWordInput(
          labelEn: 'Cold Water',
          labelAm: 'ቀዝቃዛ ውሃ',
          labelOm: 'Bishaan qorraa',
          labelTi: 'ዝሑል ማይ',
          imagePath: imgFile.path,
          audioEn: enAudio.path,
          audioAm: amAudio.path,
          audioOm: omAudio.path,
          audioTi: null,
          communicatorCategory: 'requests_drink',
          templateType: 'request',
          sentenceOverrideEn: 'Give me cold water',
        ),
      );
      expect(tiAudio.existsSync(), isFalse);

      final edited = await tileRepo.getTileByKey('food.water');
      expect(edited, isNotNull);
      expect(edited!.hasOverride, isTrue);
      expect(edited.labelEn, 'Cold Water');
      expect(edited.labelAm, 'ቀዝቃዛ ውሃ');
      expect(edited.labelOm, 'Bishaan qorraa');
      expect(edited.labelTi, 'ዝሑል ማይ');
      expect(edited.imagePath, imgFile.path);
      expect(edited.audioFor('en'), enAudio.path);
      expect(edited.audioFor('am'), amAudio.path);
      expect(edited.audioFor('om'), omAudio.path);
      expect(edited.audioFor('ti'), isNull);
      expect(edited.sentenceOverrideFor('en'), 'Give me cold water');

      // Also propagated to allItemsWithOverrides()
      final items = await tileRepo.allItemsWithOverrides();
      final waterItem = items.firstWhere((i) => i.slug == 'food.water');
      expect(waterItem.labelEn, 'Cold Water');
      expect(waterItem.audioEn, enAudio.path);
      expect(waterItem.audioTi, isNull);

      // Backup & Restore preserves tile overrides AND bundles/remaps media files
      final backupJson = await repo.exportBackup();
      final payload = jsonDecode(jsonEncode(backupJson)) as Map<String, dynamic>;
      final freshRepo = await InMemoryRepository.loadFromSeed();
      final restoreDir = Directory('${tempDir.path}/restored_media');
      await freshRepo.importBackup(payload, mediaDirOverride: restoreDir);
      final freshTileRepo = TileRepository(repository: freshRepo);
      await freshTileRepo.preload();

      final restored = await freshTileRepo.getTileByKey('food.water');
      expect(restored, isNotNull);
      expect(restored!.hasOverride, isTrue);
      expect(restored.labelOm, 'Bishaan qorraa');
      expect(restored.imagePath, isNotNull);
      expect(restored.imagePath, isNot(equals(imgFile.path)));
      expect(File(restored.imagePath!).existsSync(), isTrue);
      expect(File(restored.audioFor('am')!).existsSync(), isTrue);

      // Reset to default restores seed values and removes orphaned custom files
      await tileRepo.resetTileOverride('food.water');
      final resetTile = await tileRepo.getTileByKey('food.water');
      expect(resetTile, isNotNull);
      expect(resetTile!.hasOverride, isFalse);
      expect(resetTile.labelEn, 'Water');
      expect(resetTile.imagePath, 'symbols/water.png');
      expect(resetTile.audioFor('ti'), 'audio/ti/water.mp3');
      expect(imgFile.existsSync(), isFalse);
      expect(enAudio.existsSync(), isFalse);
    });

    test(
        'Home category, Requests folder/one-tap subtile, and bundled Phrases overrides + default symbols work cleanly',
        () async {
      // Every bundled phrase now gets a real non-placeholder default pictogram
      final phrases = await tileRepo.getBundledPhraseTiles();
      expect(phrases, isNotEmpty);
      for (final p in phrases.take(20)) {
        expect(p.placeholderSymbol, isFalse);
        expect(p.imagePath, startsWith('symbols/'));
      }

      // Edit home category tile
      await tileRepo.saveTileOverride(
        'home_cat:sent_requests',
        const CustomWordInput(
          labelEn: 'Quick Requests',
          labelAm: 'ፈጣን ፍላጎቶች',
          labelOm: 'Gaaffii Ariifataa',
          labelTi: 'ቅልጡፍ ድሌታት',
          imagePath: 'symbols/ok.png',
          communicatorCategory: 'phrases',
          templateType: 'response',
        ),
      );
      final homeCats = await tileRepo.getHomeCategories();
      final reqHubCat = homeCats.firstWhere((c) => c.slug == 'sent_requests');
      expect(reqHubCat.hasOverride, isTrue);
      expect(reqHubCat.en, 'Quick Requests');
      expect(reqHubCat.ti, 'ቅልጡፍ ድሌታት');
      expect(reqHubCat.imagePath, 'symbols/ok.png');

      // Edit words category tile
      await tileRepo.saveTileOverride(
        'word_cat:responses',
        const CustomWordInput(
          labelEn: 'Quick Replies',
          labelAm: 'ፈጣን መልሶች',
          labelOm: 'Deebii Ariifataa',
          labelTi: 'ቅልጡፍ መልስታት',
          imagePath: 'symbols/ok.png',
          communicatorCategory: 'responses',
          templateType: 'response',
        ),
      );
      final wordsCats = await tileRepo.getWordsCategories();
      final respCat = wordsCats.firstWhere((c) => c.slug == 'responses');
      expect(respCat.hasOverride, isTrue);
      expect(respCat.en, 'Quick Replies');
      expect(respCat.ti, 'ቅልጡፍ መልስታት');
      expect(respCat.imagePath, 'symbols/ok.png');

      // Edit Requests one-tap target ('places.toilet') -> Requests subtile syncs automatically
      await tileRepo.saveTileOverride(
        'places.toilet',
        const CustomWordInput(
          labelEn: 'Restroom',
          labelAm: 'መጸዳጃ',
          labelOm: 'Mana fincaanii haaraa',
          labelTi: 'ሽቓቕ ሓድሽ',
          imagePath: 'symbols/toilet.png',
          audioEn: '/tmp/custom_restroom.wav',
          communicatorCategory: 'places',
          templateType: 'place',
        ),
      );
      final reqSubs = await tileRepo.getRequestsSubtiles();
      final toiletSub = reqSubs.firstWhere((s) => s.slug == 'requests_toilet');
      expect(toiletSub.hasOverride, isTrue);
      expect(toiletSub.en, 'Restroom');

      // Edit bundled phrase_0 -> retains override & shows TTS deletion if audio cleared
      await tileRepo.saveTileOverride(
        'phrase_0',
        const CustomWordInput(
          labelEn: 'My head hurts',
          labelAm: 'ራሴን አመመኝ',
          labelOm: 'Mataan na dhukkuba',
          labelTi: 'ርእሰይ የሕምመኒ ኣሎ',
          imagePath: 'symbols/pain.png',
          audioEn: null,
          audioAm: 'audio/am/pain.mp3',
          communicatorCategory: 'phrases',
          templateType: 'response',
        ),
      );
      final editedPhrases = await tileRepo.getBundledPhraseTiles();
      final p0 = editedPhrases.firstWhere((p) => p.tileKey == 'phrase_0');
      expect(p0.hasOverride, isTrue);
      expect(p0.labelEn, 'My head hurts');
      expect(p0.imagePath, 'symbols/pain.png');
      expect(p0.audioFor('en'), isNull);
      expect(p0.audioFor('am'), 'audio/am/pain.mp3');

      final lookup = await tileRepo.getTileByKey('phrase_0');
      expect(lookup?.labelTi, 'ርእሰይ የሕምመኒ ኣሎ');

      // Built-in symbol catalog includes symbols across categories
      final catalog = await tileRepo.getBuiltInSymbolCatalog('en');
      expect(catalog.length, greaterThan(50));
    });

    testWidgets(
        'Edit Mode allows editing Home category, Fixed Yes/No/Help bar, and Bundled Phrase via UI with zero Icons',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);

      final audioService = AudioService(ttsService: tts, player: player)
        ..language = 'en';
      addTearDown(audioService.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            tileRepositoryProvider.overrideWithValue(tileRepo),
            initialSettingsProvider.overrideWithValue(
              const AppSettings(
                language: 'en',
                gridColumns: 4,
                editMode: true,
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
      await _pumpSettleSafe(tester);

      // Zero icons anywhere in Edit Mode Home
      expect(find.byType(Icon), findsNothing);
      expect(find.byKey(const Key('edit_category_btn_sent_requests')), findsOneWidget);

      // 1. Edit Home Category 'Requests' via its corner Edit badge
      await tester.tap(find.byKey(const Key('edit_category_btn_sent_requests')));
      await _pumpSettleSafe(tester);
      expect(find.byType(CustomWordFormScreen), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      // Category folder editor hides Audio/Category dropdown/Grammar sections
      expect(find.byKey(const Key('custom_category_dropdown')), findsNothing);
      expect(find.byKey(const Key('custom_audio_record_en')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'My Replies',
      );
      await tester.enterText(
        find.byKey(const Key('custom_label_am')),
        'መልሶቼ',
      );
      // Pick Symbol dialog works with search & zero Icons
      await tester.tap(find.byKey(const Key('custom_image_symbol_btn')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('symbol_picker_search_field')), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      await tester.enterText(
        find.byKey(const Key('symbol_picker_search_field')),
        'water',
      );
      await _pumpSettleSafe(tester);
      await tester.tap(find.text('Water').first);
      await _pumpSettleSafe(tester);

      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);

      expect(find.text('My Replies'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('home_tile_sent_requests')),
          matching: find.text('Edited'),
        ),
        findsOneWidget,
      );

      // 2. Edit Fixed Bottom Bar 'Yes' button directly in Edit Mode
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('edit_action_edit_tile')), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit_action_edit_tile')));
      await _pumpSettleSafe(tester);

      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'Sure!',
      );
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('fixed_bar_yes')),
          matching: find.text('Sure!'),
        ),
        findsOneWidget,
      );

      // Reopen Yes in Edit Mode and verify Reset to Default works!
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('edit_action_reset_default')), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit_action_reset_default')));
      await _pumpSettleSafe(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('fixed_bar_yes')),
          matching: find.text('Yes'),
        ),
        findsOneWidget,
      );

      // 3. Navigate into Phrases while in Edit Mode & edit phrase_0
      await tester.ensureVisible(find.byKey(const Key('home_tile_phrases')));
      await tester.tap(find.byKey(const Key('home_tile_phrases')));
      await _pumpSettleSafe(tester);
      expect(find.byType(PhrasesCategoryView), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
      // Bundled phrases no longer render empty placeholders
      expect(find.byKey(const Key('placeholder_tile_phrase_0')), findsNothing);

      await tester.tap(find.byKey(const Key('item_tile_phrase_0')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('edit_action_edit_tile')));
      await _pumpSettleSafe(tester);
      expect(find.byType(CustomWordFormScreen), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'I need rest',
      );
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(find.text('I need rest'), findsOneWidget);

      // 4. Navigate back Home -> open Words -> Requests hub -> edit folder subtile,
      // one-tap subtile, and built-in vocabulary item (`food.water`)
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpSettleSafe(tester);
      await tester.ensureVisible(find.byKey(const Key('home_tile_words')));
      await tester.tap(find.byKey(const Key('home_tile_words')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('words_tile_requests')));
      await _pumpSettleSafe(tester);

      // Edit Requests > Food folder subtile via its corner Edit badge
      expect(
        find.byKey(const Key('edit_category_btn_requests_food')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('edit_category_btn_requests_food')));
      await _pumpSettleSafe(tester);
      expect(find.byType(CustomWordFormScreen), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'Meals & Snacks',
      );
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(find.text('Meals & Snacks'), findsOneWidget);

      // Tap Requests one-tap subtile (`requests_toilet`) -> opens target `places.toilet` edit sheet
      await tester.tap(find.byKey(const Key('requests_tile_requests_toilet')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('edit_action_edit_tile')), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit_action_edit_tile')));
      await _pumpSettleSafe(tester);
      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'Bathroom',
      );
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(find.text('Bathroom'), findsOneWidget);

      // Open Drink category (`requests_tile_requests_drink`) and edit built-in `food.water`
      await tester.tap(find.byKey(const Key('requests_tile_requests_drink')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('item_tile_food.water')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('edit_action_edit_tile')), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit_action_edit_tile')));
      await _pumpSettleSafe(tester);
      await tester.enterText(
        find.byKey(const Key('custom_label_en')),
        'Drinking Water',
      );
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(find.text('Drinking Water'), findsOneWidget);
    });
  });
}
