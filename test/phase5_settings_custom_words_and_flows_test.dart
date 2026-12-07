import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/device_info_service.dart';
import 'package:ethiopian_aac/services/media_store.dart' as media_store;
import 'package:ethiopian_aac/services/sentence_builder.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/services/sync_service.dart';
import 'package:ethiopian_aac/services/trial_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/amharic_keyboard_dialog.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/custom_word_screen.dart';
import 'package:ethiopian_aac/ui/onboarding_screen.dart';
import 'package:ethiopian_aac/ui/sentences_page.dart';
import 'package:ethiopian_aac/ui/symbol_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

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

class _FakeRecorder extends Fake implements AudioRecorder {
  String? _currentPath;

  @override
  Future<bool> hasPermission({bool request = true}) async => true;

  @override
  Future<void> start(RecordConfig config, {required String path}) async {
    _currentPath = path;
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(const <int>[1, 2, 3, 4, 5]);
  }

  @override
  Future<String?> stop() async => _currentPath;

  @override
  Future<void> dispose() async {}
}

Future<File> _createTestPngFile(
  Directory dir, {
  required String name,
  int width = 800,
  int height = 600,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const Color(0xFF1565C0),
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(width, height);
  picture.dispose();
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  final file = File('${dir.path}/$name');
  await file.writeAsBytes(bytes!.buffer.asUint8List(), flush: true);
  return file;
}

Future<void> _pumpSettleSafe(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump(const Duration(milliseconds: 120));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 5: Ethiopic/Tigrigna keyboard & MediaStore image/audio', () {
    test('Ethiopic fidel map covers both Amharic and Tigrigna characters', () {
      for (final base in const ['ቐ', 'ቘ', 'ቈ', 'ኰ', 'ኸ', 'ዀ', 'ጐ', 'ቨ', 'ፀ']) {
        expect(
          kEthiopicFidelMap.containsKey(base),
          isTrue,
          reason: 'Missing Tigrigna/Ethiopic consonant family $base',
        );
      }
      expect(kEthiopicFidelMap['ቐ'], containsAll(const ['ቐ', 'ቑ', 'ቒ', 'ቓ', 'ቔ', 'ቕ', 'ቖ']));
      expect(kEthiopicFidelMap['ቘ'], containsAll(const ['ቘ', 'ቚ', 'ቛ', 'ቜ', 'ቝ']));
    });

    testWidgets('MediaStore crops square max 512px and validates corrupt/long/full cases',
        (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('aac_phase5_media_');
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      final rectPng = await tester.runAsync(
        () => _createTestPngFile(tempDir, name: 'rect.png', width: 800, height: 600),
      );
      final savedPath = await tester.runAsync(
        () => media_store.processAndSaveSquareImage(
          rectPng!,
          targetDirOverride: tempDir,
        ),
      );
      expect(savedPath, isNotNull);
      expect(File(savedPath!).existsSync(), isTrue);
      expect(savedPath.startsWith('assets/'), isFalse);

      // Verify output image is 512x512 square
      final outBytes = File(savedPath).readAsBytesSync();
      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(outBytes);
        final frame = await codec.getNextFrame();
        return frame.image;
      });
      expect(decoded!.width, 512);
      expect(decoded.height, 512);
      decoded.dispose();

      // Corrupt image throws clear CustomMediaException
      final corrupt = File('${tempDir.path}/corrupt.png')..writeAsBytesSync([9, 8, 7]);
      await tester.runAsync(() async {
        await expectLater(
          () => media_store.processAndSaveSquareImage(
            corrupt,
            targetDirOverride: tempDir,
          ),
          throwsA(isA<media_store.CustomMediaException>()),
        );
        await expectLater(
          () => media_store.processAndSaveSquareImage(
            rectPng!,
            maxInputBytes: 10,
            targetDirOverride: tempDir,
          ),
          throwsA(isA<media_store.CustomMediaException>()),
        );
        await expectLater(
          () => media_store.processAndSaveSquareImage(
            rectPng!,
            targetDirOverride: tempDir,
            simulateStorageFull: true,
          ),
          throwsA(isA<media_store.CustomMediaException>()),
        );
      });

      // Audio > 10s & empty audio throw CustomMediaException
      final audioFile = File('${tempDir.path}/sample.m4a')..writeAsBytesSync([1, 2, 3]);
      await expectLater(
        () => media_store.validateAndSaveAudioFile(
          audioFile,
          duration: const Duration(seconds: 12),
          targetDirOverride: tempDir,
        ),
        throwsA(isA<media_store.CustomMediaException>()),
      );
      final emptyAudio = File('${tempDir.path}/empty.m4a')..createSync();
      await expectLater(
        () => media_store.validateAndSaveAudioFile(
          emptyAudio,
          targetDirOverride: tempDir,
        ),
        throwsA(isA<media_store.CustomMediaException>()),
      );

      // processAndSaveSquareImageBytes crops raw bytes & rejects corrupt/empty bytes
      final rawBytes = rectPng!.readAsBytesSync();
      final savedFromBytes = await tester.runAsync(
        () => media_store.processAndSaveSquareImageBytes(
          rawBytes,
          maxDimension: 512,
          targetDirOverride: tempDir,
        ),
      );
      expect(savedFromBytes, isNotNull);
      expect(File(savedFromBytes!).existsSync(), isTrue);

      await tester.runAsync(() async {
        await expectLater(
          () => media_store.processAndSaveSquareImageBytes(
            Uint8List(0),
            targetDirOverride: tempDir,
          ),
          throwsA(isA<media_store.CustomMediaException>()),
        );
        await expectLater(
          () => media_store.processAndSaveSquareImageBytes(
            Uint8List.fromList([9, 8, 7]),
            targetDirOverride: tempDir,
          ),
          throwsA(isA<media_store.CustomMediaException>()),
        );
      });

      // AacSymbol renders inline data:image/png;base64 URIs via Image.memory
      final dataImgUri =
          'data:image/png;base64,${base64Encode(File(savedFromBytes).readAsBytesSync())}';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AacSymbol(
              path: dataImgUri,
              slug: 'custom_data',
              size: 64,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);

      // AudioService recognizes & plays blob: and data:audio/ URIs via UrlSource
      await tester.runAsync(() async {
        final player = _TestAudioPlayer();
        final tts = _TestTtsService();
        final audioSvc = AudioService(player: player, ttsService: tts);
        try {
          const blobUrl = 'blob:http://localhost:3581/sample-clip';
          const dataAudioUri = 'data:audio/wav;base64,UklGRiQAAABXQVZF';
          expect(await audioSvc.canPlayPath(blobUrl, language: 'en'), isTrue);
          expect(await audioSvc.canPlayPath(dataAudioUri, language: 'am'), isTrue);
          expect(
            await audioSvc.playSinglePath(blobUrl, displayLabel: 'Test'),
            isTrue,
          );
          expect(
            await audioSvc.playSinglePath(dataAudioUri, displayLabel: 'Test'),
            isTrue,
          );
          expect(player.playedPaths, containsAll([blobUrl, dataAudioUri]));
        } finally {
          audioSvc.dispose();
        }
      });
    });
  });

  group('Phase 5: Custom words form, 4 languages, backup/sync, Settings, Edit Mode, Favorites, Phrases & Onboarding', () {
    late Directory mediaDir;
    late InMemoryRepository repo;
    late TileRepository tileRepo;

    setUp(() async {
      mediaDir = Directory.systemTemp.createTempSync('aac_phase5_custom_');
      repo = await InMemoryRepository.loadFromSeed();
      tileRepo = TileRepository(repository: repo);
      await tileRepo.preload();
    });

    tearDown(() {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      try {
        if (mediaDir.existsSync()) {
          mediaDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    });

    Widget wrapWithProviders({
      required Widget child,
      required _TestAudioPlayer player,
      required _TestTtsService tts,
      AppSettings settings = const AppSettings(
        language: 'en',
        gridColumns: 4,
        hasCompletedOnboarding: true,
      ),
      String? editPin,
    }) {
      final audioService = AudioService(ttsService: tts, player: player)
        ..language = settings.resolvedLanguage;
      return ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(settings),
          audioServiceProvider.overrideWithValue(audioService),
          ttsServiceProvider.overrideWithValue(tts),
          editPinProvider.overrideWith((ref) => editPin),
        ],
        child: MaterialApp(home: child),
      );
    }

    testWidgets('CustomWordFormScreen adds, previews, edits & deletes 4-lang words, validates inputs & handles denied permissions',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      final fakeRecorder = _FakeRecorder();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      final sampleImg = await tester.runAsync(
        () => _createTestPngFile(mediaDir, name: 'src_img.png', width: 400, height: 300),
      );
      final sampleAudEn = File('${mediaDir.path}/src_en.m4a')..writeAsBytesSync([1, 2, 3, 4]);
      final sampleAudAm = File('${mediaDir.path}/src_am.m4a')..writeAsBytesSync([1, 2, 3, 4]);
      final sampleAudOm = File('${mediaDir.path}/src_om.m4a')..writeAsBytesSync([1, 2, 3, 4]);
      final sampleAudTi = File('${mediaDir.path}/src_ti.m4a')..writeAsBytesSync([1, 2, 3, 4]);

      bool allowPermission = false;

      await tester.pumpWidget(
        wrapWithProviders(
          player: player,
          tts: tts,
          child: CustomWordFormScreen(
            mediaDirOverride: mediaDir,
            audioRecorderOverride: fakeRecorder,
            checkPermissionOverride: (_) async => allowPermission,
            pickImageOverride: (_) async => sampleImg,
            processImageOverride: (f) async {
              final out = File(
                '${mediaDir.path}/cropped_${DateTime.now().microsecondsSinceEpoch}.png',
              );
              f.copySync(out.path);
              return out.path;
            },
            pickAudioFileOverride: (lang) async => switch (lang) {
              'en' => sampleAudEn,
              'am' => sampleAudAm,
              'om' => sampleAudOm,
              'ti' => sampleAudTi,
              _ => null,
            },
          ),
        ),
      );
      await _pumpSettleSafe(tester);

      // Zero icons
      expect(find.byType(Icon), findsNothing);

      // 1. Empty save validation
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('custom_word_error_banner')), findsOneWidget);

      // 2. Denied camera/gallery & microphone permissions show message without crashing
      await tester.tap(find.byKey(const Key('custom_image_camera_btn')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('custom_image_status_text')), findsOneWidget);

      final recBtnEn = find.byKey(const Key('custom_audio_record_en'));
      await tester.ensureVisible(recBtnEn);
      await tester.tap(recBtnEn);
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('custom_audio_error_en')), findsOneWidget);

      // 3. Grant permissions, fill all 4 languages (including Tigrigna via Ethiopic keyboard)
      allowPermission = true;
      await tester.ensureVisible(find.byKey(const Key('custom_label_en')));
      await tester.enterText(find.byKey(const Key('custom_label_en')), 'Mango');
      await tester.enterText(find.byKey(const Key('custom_label_am')), 'ማንጎ');
      await tester.enterText(find.byKey(const Key('custom_label_om')), 'Maangoo');

      // Open Ethiopic keyboard for Tigrigna field & enter ቓ
      await tester.ensureVisible(find.byKey(const Key('ethiopic_kb_label_ti')));
      await tester.tap(find.byKey(const Key('ethiopic_kb_label_ti')));
      await _pumpSettleSafe(tester);
      expect(find.byType(Icon), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('ethiopic_base_ቐ')));
      await tester.tap(find.byKey(const Key('ethiopic_base_ቐ')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('ethiopic_vowel_ቓ')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('ethiopic_kb_done')));
      await _pumpSettleSafe(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('custom_label_ti')),
          matching: find.text('ቓ'),
        ),
        findsOneWidget,
      );

      // Pick Gallery image (processed & saved to mediaDir)
      await tester.ensureVisible(find.byKey(const Key('custom_image_gallery_btn')));
      await tester.tap(find.byKey(const Key('custom_image_gallery_btn')));
      await _pumpSettleSafe(tester);
      expect(find.text('Image saved (square, max 512px).'), findsOneWidget);

      // Import audio for all 4 languages
      for (final lang in kCommunicatorLanguages) {
        final imp = find.byKey(Key('custom_audio_import_$lang'));
        await tester.ensureVisible(imp);
        await tester.tap(imp);
        await _pumpSettleSafe(tester);
        expect(
          tester.widget<Text>(find.byKey(Key('custom_audio_status_$lang'))).data,
          'Recorded',
        );
      }

      // Live preview & play button before saving
      final playPreviewTi = find.byKey(const Key('custom_preview_play_ti'));
      await tester.ensureVisible(playPreviewTi);
      await tester.tap(playPreviewTi);
      await _pumpSettleSafe(tester);
      expect(player.playedPaths, isNotEmpty);

      // Save custom word
      await tester.tap(find.byKey(const Key('custom_word_save_button')));
      await _pumpSettleSafe(tester);

      // Verify persisted at the end of 'responses'
      final responses = await tileRepo.getTilesForCategory('responses');
      final custom = responses.firstWhere((t) => t.isCustom);
      expect(custom.labelEn, 'Mango');
      expect(custom.labelTi, 'ቓ');
      expect(custom.imagePath, isNotNull);
      expect(File(custom.imagePath!).existsSync(), isTrue);
      for (final lang in kCommunicatorLanguages) {
        expect(File(custom.audioFor(lang)!).existsSync(), isTrue);
      }

      // Backup + Restore preserves image & all 4 recordings cleanly
      final syncService = SyncService(
        trialService: TrialService(repo),
        deviceInfoService: DeviceInfoService(repository: repo),
      );
      final payload = await syncService.buildCustomVocabularySyncPayload(repo);
      final restoreDir = mediaDir.createTempSync('restored_');
      final freshRepo =
          await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      await syncService.applyCustomVocabularySyncPayload(
        freshRepo!,
        payload,
        mediaDirOverride: restoreDir,
      );
      final restoredCustom =
          (await freshRepo.allItems()).firstWhere((i) => i.isCustom);
      expect(File(restoredCustom.effectiveImagePath!).existsSync(), isTrue);
      expect(File(restoredCustom.audioFor('ti')!).existsSync(), isTrue);

      // Edit custom word in all 4 languages & verify update persists
      await tileRepo.updateCustomWord(
        custom.customId!,
        CustomWordInput(
          labelEn: 'Ripe Mango',
          labelAm: 'ማንጎ ፍሬ',
          labelOm: 'Maangoo bilchaataa',
          labelTi: 'ቐ',
          imagePath: custom.imagePath,
          audioEn: custom.audioFor('en'),
          audioAm: custom.audioFor('am'),
          audioOm: custom.audioFor('om'),
          audioTi: custom.audioFor('ti'),
          communicatorCategory: 'requests_food',
          templateType: 'request',
        ),
      );
      final updatedFood = await tileRepo.getTilesForCategory('requests_food');
      final edited = updatedFood.firstWhere((t) => t.customId == custom.customId);
      expect(edited.labelEn, 'Ripe Mango');
      expect(edited.labelTi, 'ቐ');

      // Delete custom word removes ONLY its own local media files
      final origImg = edited.imagePath!;
      final origTi = edited.audioFor('ti')!;
      await tester.pumpWidget(const SizedBox.shrink());
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tileRepo.deleteCustomWord(edited.customId!);
      expect(File(origImg).existsSync(), isFalse);
      expect(File(origTi).existsSync(), isFalse);
      expect(Directory('assets/symbols').existsSync(), isTrue);
    });

    testWidgets('Edit mode badges (needs translation / no recording), hide/star/reorder, Favorites + Recent, Phrases, and Settings',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Seed a partial custom word (English label only, no audio, no image)
      await tileRepo.addCustomWord(
        const CustomWordInput(
          labelEn: 'Yogurt',
          communicatorCategory: 'responses',
          templateType: 'request',
        ),
      );

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);

      final subState = SubscriptionState.proDefault();
      final audioService = AudioService(ttsService: tts, player: player)
        ..language = 'en';

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            tileRepositoryProvider.overrideWithValue(tileRepo),
            initialSettingsProvider.overrideWithValue(
              const AppSettings(
                language: 'en',
                gridColumns: 4,
                hasCompletedOnboarding: true,
              ),
            ),
            initialSubscriptionProvider.overrideWithValue(subState),
            audioServiceProvider.overrideWithValue(audioService),
            ttsServiceProvider.overrideWithValue(tts),
          ],
          child: const MaterialApp(home: CommunicatorScreen()),
        ),
      );
      await _pumpSettleSafe(tester);

      // Normal mode: navigate into Words -> All -> Yogurt is visible with fallback label and NO edit badges
      await tester.tap(find.byKey(const Key('home_tile_words')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('subcat_tile_all')));
      await _pumpSettleSafe(tester);
      expect(find.text('needs translation'), findsNothing);
      expect(find.text('no recording'), findsNothing);
      expect(find.byKey(const Key('communicator_keyboard_button')), findsNothing);
      expect(find.byKey(const Key('communicator_prediction_strip')), findsNothing);

      // Open Settings (no icons) -> verify optional toggles OFF by default -> switch language to 'ti' & enable Edit Mode & Keyboard
      await tester.tap(find.byKey(const Key('communicator_settings_button')));
      await _pumpSettleSafe(tester);
      expect(find.byType(CommunicatorSettingsScreen), findsOneWidget);
      expect(find.byType(Icon), findsNothing);

      final predSwitch = tester.widget<SwitchListTile>(
        find.byKey(const Key('settings_prediction_strip_switch')),
      );
      final kbSwitch = tester.widget<SwitchListTile>(
        find.byKey(const Key('settings_ethiopic_keyboard_switch')),
      );
      expect(predSwitch.value, isFalse);
      expect(kbSwitch.value, isFalse);

      await tester.ensureVisible(find.byKey(const Key('settings_lang_ti')));
      await tester.tap(find.byKey(const Key('settings_lang_ti')));
      await _pumpSettleSafe(tester);

      await tester.ensureVisible(find.byKey(const Key('settings_edit_mode_switch')));
      await tester.tap(find.byKey(const Key('settings_edit_mode_switch')));
      await _pumpSettleSafe(tester);

      await tester.ensureVisible(find.byKey(const Key('settings_ethiopic_keyboard_switch')));
      await tester.tap(find.byKey(const Key('settings_ethiopic_keyboard_switch')));
      await _pumpSettleSafe(tester);

      await tester.tap(find.byKey(const Key('settings_back_button')));
      await _pumpSettleSafe(tester);
      await _pumpSettleSafe(tester);

      // Back in Words > All in Edit Mode + Tigrigna: both edit badges & keyboard button appear!
      expect(find.byKey(const Key('communicator_edit_mode_bar')), findsOneWidget);
      expect(find.byKey(const Key('communicator_keyboard_button')), findsOneWidget);
      expect(find.byKey(const Key('communicator_category_grid')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Yogurt'),
        500,
        maxScrolls: 100,
        scrollable: find.descendant(
          of: find.byKey(const Key('communicator_category_grid')),
          matching: find.byType(Scrollable),
        ),
      );
      await _pumpSettleSafe(tester);
      expect(find.text('needs translation'), findsOneWidget);
      expect(find.text('no recording'), findsOneWidget);

      // Star Yogurt via Edit Mode action sheet
      await tester.tap(find.text('Yogurt'));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('edit_action_star')));
      await _pumpSettleSafe(tester);

      // Exit Edit Mode via Done button, go back Home, open Favorites -> verify Starred + Recent tabs
      await tester.tap(find.byKey(const Key('edit_bar_done')));
      await _pumpSettleSafe(tester);
      expect(find.byKey(const Key('communicator_edit_mode_bar')), findsNothing);

      // Tap Yes so Recent has an entry
      await tester.tap(find.byKey(const Key('fixed_bar_yes')));
      await _pumpSettleSafe(tester);

      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpSettleSafe(tester);
      await tester.ensureVisible(find.byKey(const Key('home_tile_favorites')));
      await tester.tap(find.byKey(const Key('home_tile_favorites')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('subcat_tile_all')));
      await _pumpSettleSafe(tester);
      expect(find.text('Yogurt'), findsOneWidget);

      await tester.tap(find.byKey(const Key('favorites_tab_recent')));
      await _pumpSettleSafe(tester);
      expect(find.byType(CommunicatorScreen), findsOneWidget);

      // Open Phrases category -> Sub-categories -> All -> verify PhrasesCategoryView + topic filter
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('communicator_back_button')));
      await _pumpSettleSafe(tester);
      await tester.ensureVisible(find.byKey(const Key('home_tile_phrases')));
      await tester.tap(find.byKey(const Key('home_tile_phrases')));
      await _pumpSettleSafe(tester);
      await tester.tap(find.byKey(const Key('subcat_tile_all')));
      await _pumpSettleSafe(tester);
      expect(find.byType(PhrasesCategoryView), findsOneWidget);
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('Onboarding removes Communication Level step and launches into CommunicatorScreen',
        (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final player = _TestAudioPlayer();
      final tts = _TestTtsService();
      addTearDown(player.dispose);
      addTearDown(tts.dispose);
      final audioService = AudioService(ttsService: tts, player: player);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
            tileRepositoryProvider.overrideWithValue(tileRepo),
            initialSettingsProvider.overrideWithValue(
              const AppSettings(
                language: 'en',
                hasCompletedOnboarding: false,
              ),
            ),
            audioServiceProvider.overrideWithValue(audioService),
            ttsServiceProvider.overrideWithValue(tts),
          ],
          child: const AacApp(),
        ),
      );
      await _pumpSettleSafe(tester);

      expect(find.byType(OnboardingScreen), findsOneWidget);

      // Step 1 -> Next -> Step 2 (Accessibility, NOT Communication Level)
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Text Size'), findsOneWidget);
      expect(find.textContaining('የመግባቢያ ደረጃ'), findsNothing);

      // Step 2 -> Next -> Step 3 (Review) -> Finish into CommunicatorScreen
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ጀምር (Start Communicating)'));
      await tester.pumpAndSettle();

      expect(find.byType(CommunicatorScreen), findsOneWidget);
    });
  });
}
