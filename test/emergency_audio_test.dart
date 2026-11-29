import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';

/// Test double for [AudioPlayer] tracking calls, contexts, and sources.
class TestEmergencyAudioPlayer extends Fake implements AudioPlayer {
  final List<String> log = [];
  final List<Source> playedSources = [];
  final List<AudioContext> contextHistory = [];
  final StreamController<void> _completeController = StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController = StreamController<PlayerState>.broadcast();

  bool autoComplete = true;
  String? failOnSource;
  AudioContext? currentContext;

  void completeCurrent() {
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
  Future<void> setAudioContext(AudioContext context) async {
    currentContext = context;
    contextHistory.add(context);
    log.add('setAudioContext:focus=${context.android.audioFocus},usage=${context.android.usageType}');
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
    playedSources.add(source);
    if (source is AssetSource) {
      log.add('play_asset:${source.path}');
    } else if (source is BytesSource) {
      log.add('play_bytes:${source.bytes.length}');
    } else if (source is DeviceFileSource) {
      log.add('play_file:${source.path}');
    }

    if (failOnSource != null) {
      if (source is AssetSource && source.path.contains(failOnSource!)) {
        throw Exception('Simulated asset playback failure: ${source.path}');
      }
    }

    _stateController.add(PlayerState.playing);
    if (autoComplete) {
      scheduleMicrotask(completeCurrent);
    }
  }

  @override
  Future<void> dispose() async {
    log.add('player_dispose');
    await _completeController.close();
    await _stateController.close();
  }
}

/// Test double for [TtsService] with controllable availability and status.
class FakeEmergencyTtsService implements TtsService {
  FakeEmergencyTtsService({
    this.amharicAvailable = true,
  });

  bool amharicAvailable;
  final List<String> spokenTexts = [];
  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);
  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);
  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier<TtsVoiceStatus>(TtsVoiceStatus.available);
  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;
  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier<String?>(null);

  @override
  Future<bool> isAmharicAvailable() async => amharicAvailable;

  @override
  Future<bool> isLanguageAvailable(String language) async => amharicAvailable;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    if (!amharicAvailable) return false;
    spokenTexts.add(text);
    isSpeaking.value = true;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    isSpeaking.value = false;
    return true;
  }

  @override
  Future<void> stop() async {
    isSpeaking.value = false;
  }

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async {
    final s = amharicAvailable ? TtsVoiceStatus.available : TtsVoiceStatus.missingData;
    statusNotifier.value = s;
    return s;
  }

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    isSpeaking.dispose();
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    lastVisualFeedback.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TestEmergencyAudioPlayer fakePlayer;
  late FakeEmergencyTtsService fakeTts;
  late AudioService audioService;

  setUp(() {
    fakePlayer = TestEmergencyAudioPlayer();
    fakeTts = FakeEmergencyTtsService(amharicAvailable: true);
    audioService = AudioService(player: fakePlayer, ttsService: fakeTts);
  });

  tearDown(() {
    audioService.dispose();
  });

  group('Phase 4: Emergency Communication Audio & Audio Focus Tests', () {
    const emergencyItemWithAudio = Item(
      id: -99,
      categoryId: 1,
      slug: 'help_me',
      labelAm: 'እርዳኝ!',
      labelEn: 'Help!',
      ttsText: 'እርዳኝ! እባካችሁ እርዳኝ!',
      audioPath: 'audio/am/help_me.mp3',
      wordType: 'emergency',
    );

    const normalItem = Item(
      id: 1,
      categoryId: 1,
      labelAm: 'አዎ',
      labelEn: 'Yes',
      audioPath: 'audio/am/yes.mp3',
      wordType: 'affirmation',
    );

    test('1. Normal speech playback uses standard audio context and ducking', () async {
      final success = await audioService.speak([normalItem]);
      expect(success, isTrue);

      // Verify that emergency context was NOT requested
      expect(
        fakePlayer.contextHistory.any(
          (c) => c.android.audioFocus == AndroidAudioFocus.gainTransient,
        ),
        isFalse,
      );

      // Verify no chime bytes were played
      expect(fakePlayer.playedSources.any((s) => s is BytesSource), isFalse);
    });

    test('2. Emergency playback requests transient focus, plays chime, and releases focus', () async {
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.idle);

      final success = await audioService.speakEmergency(
        item: emergencyItemWithAudio,
        withAlertTone: true,
      );

      expect(success, isTrue);
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.completed);

      // Verify audio focus requests:
      // First sets emergency context (gainTransient, alarm)
      expect(
        fakePlayer.contextHistory.any(
          (c) =>
              c.android.audioFocus == AndroidAudioFocus.gainTransient &&
              c.android.usageType == AndroidUsageType.alarm &&
              c.android.isSpeakerphoneOn == false, // Respects user volume/sound limits
        ),
        isTrue,
      );

      // Finally restores standard context (gainTransientMayDuck, media)
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
      expect(
        fakePlayer.currentContext?.android.usageType,
        AndroidUsageType.media,
      );

      // Verify chime tone played first via BytesSource
      expect(fakePlayer.playedSources.isNotEmpty, isTrue);
      expect(fakePlayer.playedSources.first, isA<BytesSource>());
      final chimeSource = fakePlayer.playedSources.first as BytesSource;
      expect(chimeSource.bytes.length, greaterThan(44)); // WAV header + PCM

      // Verify emergency phrase played second
      expect(fakePlayer.playedSources[1], isA<AssetSource>());
      expect((fakePlayer.playedSources[1] as AssetSource).path, 'audio/am/help_me.mp3');
    });

    test('2b. Emergency playback with alert tone disabled skips chime and plays voice immediately', () async {
      final success = await audioService.speakEmergency(
        item: emergencyItemWithAudio,
        withAlertTone: false,
      );

      expect(success, isTrue);
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.completed);

      // Verify no BytesSource was played
      expect(fakePlayer.playedSources.any((s) => s is BytesSource), isFalse);

      // First played source should be the voice asset directly
      expect(fakePlayer.playedSources.first, isA<AssetSource>());
      expect((fakePlayer.playedSources.first as AssetSource).path, 'audio/am/help_me.mp3');

      // Focus should still be released back to standard
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('3. Audio focus interruption immediately stops playback and restores standard focus', () async {
      fakePlayer.autoComplete = false; // Hold playback in-flight

      final emergencyFuture = audioService.speakEmergency(
        item: emergencyItemWithAudio,
        withAlertTone: true,
      );

      // Wait a microtask for playback to begin
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(audioService.speaking.value, isTrue);
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.playing);

      // An interruption occurs (e.g. user taps dismiss or phone call arrives)
      await audioService.stop();

      await emergencyFuture;

      expect(audioService.speaking.value, isFalse);
      // Audio focus must be restored to standard context
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('4. Rapid repeated emergency taps cancel previous runs and do not deadlock or loop', () async {
      fakePlayer.autoComplete = true;

      // Simulate rapid user panic taps (5 rapid presses)
      final future1 = audioService.speakEmergency(item: emergencyItemWithAudio, withAlertTone: true);
      final future2 = audioService.speakEmergency(item: emergencyItemWithAudio, withAlertTone: true);
      final future3 = audioService.speakEmergency(item: emergencyItemWithAudio, withAlertTone: true);
      final future4 = audioService.speakEmergency(item: emergencyItemWithAudio, withAlertTone: true);
      final future5 = audioService.speakEmergency(item: emergencyItemWithAudio, withAlertTone: true);

      final results = await Future.wait([future1, future2, future3, future4, future5]);

      // Earlier cancelled runs return false; the last run completes successfully
      expect(results[0], isFalse);
      expect(results[1], isFalse);
      expect(results[2], isFalse);
      expect(results[3], isFalse);
      expect(results[4], isTrue);

      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.completed);
      expect(audioService.speaking.value, isFalse);
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('5a. Missing emergency recording falls back to offline Amharic TTS and succeeds', () async {
      const emergencyNoAudio = Item(
        id: -99,
        categoryId: 1,
        labelAm: 'እርዳኝ!',
        ttsText: 'እርዳኝ! እባካችሁ እርዳኝ!',
        audioPath: null, // No recorded audio
        wordType: 'emergency',
      );

      final success = await audioService.speakEmergency(
        item: emergencyNoAudio,
        withAlertTone: true,
      );

      expect(success, isTrue);
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.completed);
      // Verified fallback to TTS
      expect(fakeTts.spokenTexts, contains('እርዳኝ! እባካችሁ እርዳኝ!'));

      // Context restored
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('5b. Missing emergency recording with no Amharic TTS sets failed status and releases focus', () async {
      fakeTts.amharicAvailable = false; // No offline Amharic voice installed

      const emergencyNoAudio = Item(
        id: -99,
        categoryId: 1,
        labelAm: 'እርዳኝ!',
        ttsText: 'እርዳኝ!',
        audioPath: null,
        wordType: 'emergency',
      );

      final success = await audioService.speakEmergency(
        item: emergencyNoAudio,
        withAlertTone: false, // Tone disabled, speech missing
      );

      expect(success, isFalse);
      expect(audioService.emergencyStatusNotifier.value, EmergencyPlaybackStatus.failed);
      expect(audioService.visualFeedbackNotifier.value, isNotNull);
      expect(audioService.visualFeedbackNotifier.value, contains('እርዳኝ!'));

      // Audio focus must still be released back to standard
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('6. App lifecycle interruption halts active emergency speech and cleans up', () async {
      fakePlayer.autoComplete = false;

      final speechFuture = audioService.speakEmergency(
        item: emergencyItemWithAudio,
        withAlertTone: true,
      );

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(audioService.speaking.value, isTrue);

      // Simulate AppLifecycleState.paused / inactive / hidden
      // (as performed by _BoardScreenState.didChangeAppLifecycleState)
      await audioService.stop();

      await speechFuture;

      expect(audioService.speaking.value, isFalse);
      expect(
        fakePlayer.currentContext?.android.audioFocus,
        AndroidAudioFocus.gainTransientMayDuck,
      );
    });

    test('7. Alert chime synthesizer produces valid RIFF WAV bytes with 44-byte header', () {
      final wavBytes = generateAlertChime();
      expect(wavBytes.length, greaterThan(44));

      // Validate RIFF header
      expect(String.fromCharCodes(wavBytes.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wavBytes.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(wavBytes.sublist(12, 16)), 'fmt ');
      expect(String.fromCharCodes(wavBytes.sublist(36, 40)), 'data');

      // Validate 16000 Hz, 1 channel, 16 bits
      final byteData = ByteData.sublistView(wavBytes);
      final channels = byteData.getUint16(22, Endian.little);
      final sampleRate = byteData.getUint32(24, Endian.little);
      final bitsPerSample = byteData.getUint16(34, Endian.little);

      expect(channels, 1);
      expect(sampleRate, 16000);
      expect(bitsPerSample, 16);
    });
  });
}
