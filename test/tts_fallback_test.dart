import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';

/// Test double for [AudioPlayer].
class FakeAudioPlayer extends Fake implements AudioPlayer {
  FakeAudioPlayer({List<String>? log}) : log = log ?? [];

  final List<String> playedSources = [];
  final List<String> log;
  final StreamController<void> _completeController = StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController = StreamController<PlayerState>.broadcast();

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
    log.add('player_stop');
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
    }
    log.add('player_play:$sourcePath');
    playedSources.add(sourcePath);

    _stateController.add(PlayerState.playing);
    scheduleMicrotask(() {
      _stateController.add(PlayerState.completed);
      _completeController.add(null);
    });
  }

  @override
  Future<void> dispose() async {
    log.add('player_dispose');
    await _completeController.close();
    await _stateController.close();
  }
}

/// Test double for [TtsService].
class FakeTtsService implements TtsService {
  FakeTtsService({
    TtsVoiceStatus initialStatus = TtsVoiceStatus.available,
    List<String>? log,
  }) : log = log ?? [] {
    statusNotifier.value = initialStatus;
  }

  final List<String> spokenTexts = [];
  final List<String> log;
  bool autoComplete = true;
  Completer<void>? pendingCompleter;

  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.notInitialized);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.notInitialized);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      statusNotifier.value;

  @override
  Future<bool> isAmharicAvailable() async =>
      statusNotifier.value == TtsVoiceStatus.available;

  @override
  Future<bool> isLanguageAvailable(String language) async =>
      statusNotifier.value == TtsVoiceStatus.available;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    log.add('tts_speak:$trimmed');
    spokenTexts.add(trimmed);

    if (statusNotifier.value != TtsVoiceStatus.available) {
      lastVisualFeedback.value = 'ድምፅ አልተገኘም: "$trimmed"';
      return false;
    }

    isSpeaking.value = true;
    if (autoComplete) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      isSpeaking.value = false;
      return true;
    } else {
      pendingCompleter = Completer<void>();
      await pendingCompleter!.future;
      isSpeaking.value = false;
      return true;
    }
  }

  @override
  Future<void> stop() async {
    log.add('tts_stop');
    if (pendingCompleter?.isCompleted == false) {
      pendingCompleter!.complete();
    }
    isSpeaking.value = false;
  }

  @override
  Future<void> openTtsSettings() async {
    log.add('openTtsSettings');
  }

  @override
  void dispose() {
    log.add('tts_dispose');
    statusNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> sharedLog;
  late FakeAudioPlayer fakePlayer;
  late FakeTtsService fakeTts;
  late AudioService audioService;

  setUp(() {
    sharedLog = [];
    fakePlayer = FakeAudioPlayer(log: sharedLog);
    fakeTts = FakeTtsService(log: sharedLog);
    audioService = AudioService(player: fakePlayer, ttsService: fakeTts);
  });

  tearDown(() {
    audioService.dispose();
  });

  group('Phase 3: Offline Amharic TTS Fallback and Speech Hierarchy Tests', () {
    const recordedYesItem = Item(
      id: 1,
      categoryId: 1,
      slug: 'home.yes',
      labelAm: 'አዎ',
      labelEn: 'Yes',
      audioPath: 'audio/am/yes.mp3',
    );

    const recordedWaterItem = Item(
      id: 2,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      audioPath: 'audio/am/water.mp3',
    );

    const typedFidelItem = Item(
      id: -101,
      categoryId: 1,
      labelAm: 'ሰላም',
      labelEn: 'Selam',
      ttsText: 'ሰላም',
      wordType: 'typed',
    );

    const customUnrecordedItem = Item(
      id: 50,
      categoryId: 2,
      labelAm: 'መጽሐፍ',
      labelEn: 'Book',
      audioPath: null, // No voice recording
      isCustom: true,
    );

    test('1. Recorded word: plays recorded clip and NEVER calls TTS (prevents duplicate speech)', () async {
      expect(await audioService.hasClip(recordedYesItem), isTrue);

      final result = await audioService.speak([recordedYesItem]);
      expect(result, isTrue);

      // Recorded audio played
      expect(fakePlayer.playedSources, ['audio/am/yes.mp3']);

      // TTS was NOT called for recorded word (prevents duplicate audio)
      expect(fakeTts.spokenTexts, isEmpty);
      expect(fakeTts.log, isNot(contains(startsWith('tts_speak'))));
    });

    test('2. Typed Amharic Fidel text: uses offline Amharic TTS when available', () async {
      expect(await audioService.hasClip(typedFidelItem), isFalse);

      final result = await audioService.speak([typedFidelItem]);
      expect(result, isTrue);

      // Player was not used for unrecorded item
      expect(fakePlayer.playedSources, isEmpty);

      // TTS synthesized the typed Fidel text
      expect(fakeTts.spokenTexts, ['ሰላም']);
    });

    test('3. Custom word without recording: speaks through offline Amharic TTS', () async {
      expect(await audioService.hasClip(customUnrecordedItem), isFalse);

      final result = await audioService.speak([customUnrecordedItem]);
      expect(result, isTrue);

      expect(fakePlayer.playedSources, isEmpty);
      expect(fakeTts.spokenTexts, ['መጽሐፍ']);
    });

    test('4. Device without Amharic TTS: does NOT crash, skips speech, and provides accessible visual feedback', () async {
      fakeTts.statusNotifier.value = TtsVoiceStatus.missingData;

      expect(await fakeTts.isAmharicAvailable(), isFalse);

      final result = await audioService.speak([typedFidelItem]);
      // Speech could not be produced audibly
      expect(result, isFalse);
      expect(fakePlayer.playedSources, isEmpty);
      expect(fakeTts.spokenTexts, isEmpty);

      // Accessible visual feedback was triggered
      expect(audioService.visualFeedbackNotifier.value, isNotNull);
      expect(audioService.visualFeedbackNotifier.value, contains('ሰላም'));
      expect(audioService.visualFeedbackNotifier.value, contains('Amharic voice not installed'));
    });

    test('5. Device with unsupported engine or network-required voice: rejects speech and triggers visual feedback', () async {
      fakeTts.statusNotifier.value = TtsVoiceStatus.networkRequired;

      final result = await audioService.speak([customUnrecordedItem]);
      expect(result, isFalse);
      expect(fakePlayer.playedSources, isEmpty);
      expect(fakeTts.spokenTexts, isEmpty);
      expect(audioService.visualFeedbackNotifier.value, contains('መጽሐፍ'));
    });

    test('6. Empty input: returns false immediately without playing audio or calling TTS', () async {
      const emptyItem = Item(
        id: -999,
        categoryId: 1,
        labelAm: '   ',
        audioPath: null,
      );

      final resultEmptyList = await audioService.speak([]);
      expect(resultEmptyList, isFalse);

      final resultEmptyText = await audioService.speak([emptyItem]);
      expect(resultEmptyText, isFalse);

      expect(fakePlayer.playedSources, isEmpty);
      expect(fakeTts.spokenTexts, isEmpty);
    });

    test('7. Rapid repeated speech: cancels previous speech generation and restarts immediately', () async {
      fakeTts.autoComplete = false; // In-flight speech

      final f1 = audioService.speak([typedFidelItem], gapMs: 50);
      // Allow event loop to start TTS utterance
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(fakeTts.isSpeaking.value, isTrue);

      // Rapidly trigger another speech call, interrupting the in-flight TTS utterance
      final f2 = audioService.speak([recordedYesItem], gapMs: 10);

      final results = await Future.wait([f1, f2]);
      expect(results.last, isTrue);

      // TTS stop was called on interruption
      expect(fakeTts.log, contains('tts_stop'));
    });

    test('8. Sentence containing recorded and unrecorded words: plays in exact FIFO order', () async {
      // Sentence: [አዎ (recorded), ሰላም (typed/TTS), ውሃ (recorded)]
      final sentence = [recordedYesItem, typedFidelItem, recordedWaterItem];

      final played = await audioService.speak(sentence, gapMs: 10);
      expect(played, isTrue);

      // Both recorded words played in correct order
      expect(fakePlayer.playedSources, [
        'audio/am/yes.mp3',
        'audio/am/water.mp3',
      ]);

      // Unrecorded word spoke via TTS
      expect(fakeTts.spokenTexts, ['ሰላም']);

      // Exact combined sequence of calls in chronological order:
      // 1. player_play: audio/am/yes.mp3
      // 2. tts_speak: ሰላም
      // 3. player_play: audio/am/water.mp3
      final speechActions = sharedLog
          .where((l) => l.startsWith('player_play:') || l.startsWith('tts_speak:'))
          .toList();

      expect(speechActions, [
        'player_play:audio/am/yes.mp3',
        'tts_speak:ሰላም',
        'player_play:audio/am/water.mp3',
      ]);
    });

    test('9. Sentence with unrecorded word when TTS unavailable: plays recorded words and triggers visual feedback', () async {
      fakeTts.statusNotifier.value = TtsVoiceStatus.notSupported;

      // Sentence: [አዎ (recorded), ሰላም (unrecorded - no TTS)]
      final sentence = [recordedYesItem, typedFidelItem];

      final played = await audioService.speak(sentence, gapMs: 10);
      // Returns true because at least one word was spoken aloud
      expect(played, isTrue);

      // Recorded word played
      expect(fakePlayer.playedSources, ['audio/am/yes.mp3']);

      // Visual feedback was triggered for the unspoken word
      expect(audioService.visualFeedbackNotifier.value, contains('ሰላም'));
    });
  });
}
