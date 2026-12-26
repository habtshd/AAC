import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';

/// Test double implementing [AudioPlayer] for offline unit testing without platform channels.
class FakeAudioPlayer extends Fake implements AudioPlayer {
  final List<String> log = [];
  final List<String> playedSources = [];
  final StreamController<void> _completeController = StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController = StreamController<PlayerState>.broadcast();

  String? failOnSource;
  bool autoComplete = true;

  void complete() {
    _stateController.add(PlayerState.completed);
    _completeController.add(null);
  }

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => _stateController.stream;

  @override
  Future<void> setPlayerMode(PlayerMode mode) async {
    log.add('setPlayerMode:$mode');
  }

  @override
  Future<void> stop() async {
    log.add('stop');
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
    String sourcePath = '';
    if (source is AssetSource) {
      sourcePath = source.path;
    } else if (source is DeviceFileSource) {
      sourcePath = source.path;
    } else if (source is UrlSource) {
      sourcePath = source.url;
    }

    log.add('play:$sourcePath');
    playedSources.add(sourcePath);

    if (failOnSource != null && sourcePath.contains(failOnSource!)) {
      throw Exception('Simulated audio failure for $sourcePath');
    }

    _stateController.add(PlayerState.playing);
    if (autoComplete) {
      scheduleMicrotask(complete);
    }
  }

  @override
  Future<void> dispose() async {
    log.add('dispose');
    await _completeController.close();
    await _stateController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAudioPlayer fakePlayer;
  late AudioService audioService;

  setUp(() {
    fakePlayer = FakeAudioPlayer();
    audioService = AudioService(player: fakePlayer);
  });

  tearDown(() {
    audioService.dispose();
  });

  group('Phase 2: Recorded Audio Playback Reliability Tests', () {
    const validYesItem = Item(
      id: 1,
      categoryId: 1,
      slug: 'home.yes',
      labelAm: 'አዎ',
      labelEn: 'Yes',
      audioPath: 'audio/am/yes.mp3',
    );

    const validWaterItem = Item(
      id: 2,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      audioPath: 'audio/am/water.mp3',
    );

    const validWantItem = Item(
      id: 3,
      categoryId: 1,
      slug: 'home.want',
      labelAm: 'እፈልጋለሁ',
      labelEn: 'I want',
      audioPath: 'audio/am/want.mp3',
    );

    test('1. Valid audio: plays correctly and returns true for valid recorded clips', () async {
      expect(await audioService.hasClip(validYesItem), isTrue);

      final result = await audioService.speak([validYesItem]);
      expect(result, isTrue);
      expect(fakePlayer.playedSources, ['audio/am/yes.mp3']);
      expect(audioService.speaking.value, isFalse);

      // Verify custom recording plays
      final tempDir = Directory.systemTemp.createTempSync('aac_audio_valid_');
      final tempFile = File('${tempDir.path}/rec_valid.m4a')
        ..writeAsStringSync('valid audio recording dummy content');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final customItem = Item(
        id: 10,
        categoryId: 1,
        labelAm: 'ብጁ',
        audioPath: tempFile.path,
        isCustom: true,
      );

      expect(await audioService.hasClip(customItem), isTrue);
      final customResult = await audioService.speak([customItem]);
      expect(customResult, isTrue);
      expect(fakePlayer.playedSources.last, tempFile.path);
    });

    test('2. Missing audio: skips gracefully and does not mistake failure for speech', () async {
      const missingItem = Item(
        id: 99,
        categoryId: 1,
        slug: 'home.missing_test_clip',
        labelAm: 'የለም',
        audioPath: 'audio/am/missing_nonexistent_clip.mp3',
      );

      expect(await audioService.hasClip(missingItem), isFalse);

      // When ALL items in the sentence are missing audio:
      final result = await audioService.speak([missingItem]);
      // Must return false so callers know no speech actually occurred
      expect(result, isFalse);
      expect(audioService.speaking.value, isFalse);
      expect(fakePlayer.playedSources, isEmpty);

      // Mixed sentence: valid + missing + valid
      final mixedResult = await audioService.speak([validYesItem, missingItem, validWaterItem], gapMs: 10);
      expect(mixedResult, isTrue);
      expect(fakePlayer.playedSources, ['audio/am/yes.mp3', 'audio/am/water.mp3']);
    });

    test('3. Corrupted audio: handles 0-byte files and player exceptions without crashing', () async {
      final tempDir = Directory.systemTemp.createTempSync('aac_audio_corrupt_');
      final emptyFile = File('${tempDir.path}/corrupt_empty.m4a')
        ..writeAsBytesSync([]); // 0-byte corrupt file
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final corruptFileItem = Item(
        id: 20,
        categoryId: 1,
        labelAm: 'የተበላሸ',
        audioPath: emptyFile.path,
        isCustom: true,
      );

      // 0-byte file must be detected as invalid
      expect(await audioService.hasClip(corruptFileItem), isFalse);
      final corruptResult = await audioService.speak([corruptFileItem]);
      expect(corruptResult, isFalse);

      // Simulate decoder/platform exception during playback
      fakePlayer.failOnSource = 'water'; // Simulate failure decoding water.mp3
      final mixedWithException = await audioService.speak([validWaterItem, validYesItem], gapMs: 10);

      // Does not crash, records error, and still plays remaining valid word
      expect(mixedWithException, isTrue);
      expect(audioService.lastPlaybackError.value, isNotNull);
      expect(fakePlayer.playedSources, ['audio/am/water.mp3', 'audio/am/yes.mp3']);
    });

    test('4. Repeated playback: rapid taps cancel previous generation and restart cleanly', () async {
      // Rapid repeated taps
      final f1 = audioService.speak([validYesItem], gapMs: 50);
      final f2 = audioService.speak([validWaterItem], gapMs: 50);
      final f3 = audioService.speak([validWantItem], gapMs: 10);

      final results = await Future.wait([f1, f2, f3]);
      // Only the final call completes normally
      expect(results.last, isTrue);
      expect(audioService.speaking.value, isFalse);
      expect(fakePlayer.log.where((l) => l.startsWith('stop')), isNotEmpty);
    });

    test('5. Sentence playback order: plays multiple words in exact FIFO order', () async {
      final sentence = [validYesItem, validWaterItem, validWantItem];

      final played = await audioService.speak(sentence, gapMs: 15);
      expect(played, isTrue);

      expect(fakePlayer.playedSources, [
        'audio/am/yes.mp3',
        'audio/am/water.mp3',
        'audio/am/want.mp3',
      ]);
    });

    test('6. Audio interruption: stop cancels playback immediately and resets speaking state', () async {
      fakePlayer.autoComplete = false; // Player will not complete automatically

      final speakFuture = audioService.speak([validYesItem, validWaterItem], gapMs: 100);
      expect(audioService.speaking.value, isTrue);

      await audioService.stop();
      expect(audioService.speaking.value, isFalse);

      await speakFuture;
      expect(audioService.speaking.value, isFalse);
      expect(fakePlayer.log, contains('stop'));
    });

    test('7. Disposal safety: methods return safely after dispose without throwing', () async {
      final localFake = FakeAudioPlayer();
      final localService = AudioService(player: localFake);
      localService.dispose();

      expect(await localService.speak([validYesItem]), isFalse);
      expect(await localService.hasClip(validYesItem), isFalse);
      await localService.stop();
      expect(localService.speaking.value, isFalse);
      expect(localFake.log, contains('dispose'));
    });

    test('8. All 306 seed vocabulary items play valid audio in am, en, om, and ti', () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final allItems = await repo.allItems();
      expect(allItems.length, 306);

      for (final lang in ['am', 'en', 'om', 'ti']) {
        final localFake = FakeAudioPlayer();
        final localService = AudioService(player: localFake)..language = lang;
        final missing = <String>[];
        for (final item in allItems) {
          localFake.playedSources.clear();
          final ok = await localService.speak([item]);
          if (!ok || localFake.playedSources.isEmpty) {
            missing.add('${item.slug} (${item.audioPath})');
          }
        }
        localService.dispose();
        expect(missing, isEmpty, reason: 'Missing audio in $lang: $missing');
      }
    });

    testWidgets('9. CommunicatorScreen fixed bar Yes tile speaks in all languages', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      expect(repo, isNotNull);
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final localFake = FakeAudioPlayer();
      final localAudio = AudioService(player: localFake);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          audioServiceProvider.overrideWith((ref) {
            localAudio.language = ref.read(settingsProvider).resolvedLanguage;
            ref.listen<String>(
              settingsProvider.select((s) => s.resolvedLanguage),
              (_, next) => localAudio.language = next,
            );
            return localAudio;
          }),
        ],
      );
      addTearDown(() {
        localAudio.dispose();
        container.dispose();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CommunicatorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      for (final entry in const [
        ('am', 'audio/am/yes.mp3'),
        ('en', 'audio/en/yes.mp3'),
        ('om', 'audio/om/yes.mp3'),
        ('ti', 'audio/ti/yes.mp3'),
      ]) {
        await tester.runAsync(() => container.read(settingsProvider.notifier).setLanguage(entry.$1));
        await tester.pumpAndSettle();

        localFake.playedSources.clear();
        await tester.tap(find.byKey(const Key('fixed_bar_yes')));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
        await tester.tap(find.byKey(const Key('sentence_popup_close')));
        await tester.pump();

        expect(
          localFake.playedSources,
          [entry.$2],
          reason: 'Fixed tile tap failed to play ${entry.$2} for ${entry.$1}',
        );
      }
    });
  });
}
