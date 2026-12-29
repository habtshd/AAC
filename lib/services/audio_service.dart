import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../data/free_tier_limits.dart';
import '../data/models.dart';
import 'asset_registry.dart';
import 'tts_service.dart';
import 'account_api.dart';
import 'male_voice_store.dart';
import 'voice_pack_store.dart';

/// State of emergency phrase playback.
enum EmergencyPlaybackStatus {
  idle,
  playing,
  completed,
  failed,
}

/// What [AudioService.speakTextOrClip] used to speak.
enum SpokenBy { voice, clip, nothing }

/// Generates a clean 16-bit PCM mono WAV alert chime (two-tone: 880 Hz + 1320 Hz)
/// in standard RIFF WAV bytes with smooth sine envelopes to prevent speaker pops.
Uint8List generateAlertChime() {
  const sampleRate = 16000;
  const tone1Duration = 0.12; // 120ms
  const tone2Duration = 0.14; // 140ms
  const gapDuration = 0.04;   // 40ms
  const totalDuration = tone1Duration + gapDuration + tone2Duration;
  final numSamples = (sampleRate * totalDuration).round();

  final pcmData = ByteData(numSamples * 2);

  for (int i = 0; i < numSamples; i++) {
    final t = i / sampleRate;
    double sample = 0.0;
    if (t < tone1Duration) {
      // 880 Hz (A5)
      final envelope = math.sin((t / tone1Duration) * math.pi);
      sample = math.sin(2 * math.pi * 880 * t) * envelope;
    } else if (t >= tone1Duration + gapDuration && t < totalDuration) {
      // 1320 Hz (E6)
      final t2 = t - (tone1Duration + gapDuration);
      final envelope = math.sin((t2 / tone2Duration) * math.pi);
      sample = math.sin(2 * math.pi * 1320 * t2) * envelope;
    }
    final intSample = (sample * 24000).clamp(-32768, 32767).toInt();
    pcmData.setInt16(i * 2, intSample, Endian.little);
  }

  // RIFF WAV Header (44 bytes)
  final byteLength = pcmData.lengthInBytes;
  final header = ByteData(44);
  header.setUint8(0, 0x52); header.setUint8(1, 0x49); header.setUint8(2, 0x46); header.setUint8(3, 0x46); // "RIFF"
  header.setUint32(4, 36 + byteLength, Endian.little);
  header.setUint8(8, 0x57); header.setUint8(9, 0x41); header.setUint8(10, 0x56); header.setUint8(11, 0x45); // "WAVE"
  header.setUint8(12, 0x66); header.setUint8(13, 0x6D); header.setUint8(14, 0x74); header.setUint8(15, 0x20); // "fmt "
  header.setUint32(16, 16, Endian.little); // Subchunk1Size
  header.setUint16(20, 1, Endian.little);  // AudioFormat (PCM)
  header.setUint16(22, 1, Endian.little);  // NumChannels (1 mono)
  header.setUint32(24, sampleRate, Endian.little); // SampleRate
  header.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
  header.setUint16(32, 2, Endian.little);  // BlockAlign
  header.setUint16(34, 16, Endian.little); // BitsPerSample
  header.setUint8(36, 0x64); header.setUint8(37, 0x61); header.setUint8(38, 0x74); header.setUint8(39, 0x61); // "data"
  header.setUint32(40, byteLength, Endian.little);

  final wavBytes = Uint8List(44 + byteLength);
  wavBytes.setRange(0, 44, header.buffer.asUint8List());
  wavBytes.setRange(44, 44 + byteLength, pcmData.buffer.asUint8List());
  return wavBytes;
}

/// Plays recorded Amharic voice clips one after another so any composed sentence is speakable.
///
/// Ensures rock-solid reliability:
/// - Priority 1: High quality human-recorded Amharic voice clips.
/// - Priority 2: Offline on-device Amharic Text-To-Speech (TTS) for typed Fidel text and unrecorded words.
/// - Priority 3: Accessible visual feedback if speech cannot be produced audibly.
/// - Validates file existence and non-zero byte size to avoid playing corrupt audio.
/// - Prevents overlapping playback via generational cancellation.
/// - Rapid repeated taps predictably interrupt previous playback and restart immediately.
/// - Strict sequential (FIFO) sentence playback following word order.
/// - Prevents duplicate speech (never calls TTS for an item that has a recorded clip).
/// - Never speaks Amharic text through an unrelated language voice (e.g. English).
/// - Emergency audio requests transient Android audio focus to pause background media,
///   releasing focus immediately upon completion.
/// - Returns a [Future<bool>] from [speak] indicating whether any audio actually played,
///   preventing silent failures from being mistaken for successful speech.
/// Fetches the server male voice for [text] (Addis AI through the Worker).
typedef MaleVoiceFetcher = Future<Uint8List?> Function(String text, String language);

class AudioService {
  AudioService({
    AudioPlayer? player,
    TtsService? ttsService,
    AssetRegistry? assetRegistry,
    MaleVoiceFetcher? maleVoiceFetcher,
  })  : _player = player ?? AudioPlayer(),
        _ttsService = ttsService ?? MethodChannelTtsService(),
        _assetRegistry = assetRegistry,
        _fetchMaleVoice = maleVoiceFetcher ??
            ((text, language) => AccountApi().maleVoice(text, language)) {
    _initFuture = _initPlayer();
  }

  final AudioPlayer _player;
  final TtsService _ttsService;
  final AssetRegistry? _assetRegistry;
  final MaleVoiceFetcher _fetchMaleVoice;
  final Map<String, bool> _assetExists = {};

  /// 'male' prefers `<name>_male.<ext>` clips and falls back to the female clip.
  String voiceGender = 'female';

  /// The free plan speaks with the female voice only.
  String get _allowedVoice => FreeTierLimits.voicesLimited ? 'female' : voiceGender;
  late final Future<void> _initFuture;
  int _currentGen = 0;
  Completer<void>? _itemCompleter;
  bool _isDisposed = false;

  /// Active UI language. Sound playback is active for `'am'`, `'en'`, `'om'`,
  /// and `'ti'`.
  String language = 'am';

  bool get _hasAudioEnabled =>
      language == 'am' ||
      language == 'en' ||
      language == 'om' ||
      language == 'ti';

  /// Exposes the underlying [TtsService] for diagnostics and state queries.
  TtsService get ttsService => _ttsService;

  /// Indicates whether speech is currently in progress.
  final ValueNotifier<bool> speaking = ValueNotifier<bool>(false);

  /// Holds the last playback error message for diagnostics/logging, or null if healthy.
  final ValueNotifier<String?> lastPlaybackError = ValueNotifier<String?>(null);

  /// Notifies listeners when accessible visual feedback should be presented
  /// (e.g. when an unrecorded word or typed text cannot be spoken aloud).
  final ValueNotifier<String?> visualFeedbackNotifier = ValueNotifier<String?>(null);

  /// Emits the current state of emergency phrase playback for visual UI confirmation.
  final ValueNotifier<EmergencyPlaybackStatus> emergencyStatusNotifier =
      ValueNotifier<EmergencyPlaybackStatus>(EmergencyPlaybackStatus.idle);

  /// Standard audio context for non-emergency speech: uses the standard Android
  /// media stream so device volume buttons control speech reliably, with transient
  /// audio focus that gently ducks other audio.
  static final standardAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false,
      stayAwake: false,
      contentType: AndroidContentType.speech,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.duckOthers},
    ),
  );

  /// High-priority audio context for emergency phrases: requests transient exclusive focus,
  /// routing through the alarm/assistance stream so background media is paused.
  static final emergencyAudioContext = AudioContext(
    android: const AudioContextAndroid(
      isSpeakerphoneOn: false, // Respect device's user sound and volume controls
      stayAwake: true,
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.alarm,
      audioFocus: AndroidAudioFocus.gainTransient,
    ),
    iOS: AudioContextIOS(
      category: AVAudioSessionCategory.playback,
      options: const {AVAudioSessionOptions.duckOthers},
    ),
  );

  Future<void> _initPlayer() async {
    try {
      if (!kIsWeb) {
        await _player.setPlayerMode(PlayerMode.mediaPlayer);
        await _player.setAudioContext(standardAudioContext);
      }
    } catch (_) {
      // In tests or environments without native player, ignore error.
    }
  }

  String _resolveUrlSource(String path) => (kIsWeb && path.startsWith('/'))
      ? Uri.base.resolve(path).toString()
      : path;

  bool _isInlineOrBlobAudio(String path) =>
      path.startsWith('blob:') ||
      path.startsWith('data:audio/') ||
      path.startsWith('/api/media/') ||
      path.startsWith('https://') ||
      path.startsWith('http://');

  /// Determines if a path refers to a local file on the device filesystem.
  bool _isDeviceFile(String path) {
    if (kIsWeb || path.isEmpty) return false;
    return path.startsWith('/') ||
        path.startsWith(r'\') ||
        (path.length > 2 && path[1] == ':');
  }

  /// Speaks a sequence of [items] sequentially in exact order.
  ///
  /// Returns `true` if at least one audio clip was successfully played.
  /// Returns `false` if [items] is empty, all audio clips were missing/corrupt,
  /// or playback was superseded/cancelled before any sound played.
  Future<bool> speak(List<Item> items, {int gapMs = 80}) async {
    if (_isDisposed || items.isEmpty || !_hasAudioEnabled) {
      if (!_isDisposed) speaking.value = false;
      return false;
    }

    final gen = ++_currentGen;

    // Interrupt any active in-flight word completer immediately
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;

    speaking.value = true;

    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);

    // Check if superseded during stop
    if (gen != _currentGen || _isDisposed) return false;

    try {
      return await _playSequence(items, gen, gapMs: gapMs);
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }
  }

  /// Speaks a full sentence as **one continuous sound**:
  /// 1. Plays the bundled single-clip sentence `.mp3` if [audioPath] exists.
  /// 2. Otherwise speaks [sentenceText] in a single offline Amharic TTS utterance.
  /// 3. Falls back to [fallbackItems] only if neither is available.
  Future<bool> speakSentence(
    String sentenceText, {
    String? audioPath,
    List<Item> fallbackItems = const [],
    int gapMs = 80,
    bool fallbackToProvidedAudioPath = false,
  }) async {
    // Preserve sentence-ending punctuation (? / !) for natural TTS intonation,
    // while normalizing whitespace.
    final ttsText = sentenceText.replaceAll(RegExp(r'\s+'), ' ').trim();
    final cleanText =
        ttsText.replaceAll('?', '').replaceAll('!', '').trim();
    if (_isDisposed ||
        !_hasAudioEnabled ||
        (cleanText.isEmpty && fallbackItems.isEmpty)) {
      if (!_isDisposed) speaking.value = false;
      return false;
    }

    final gen = ++_currentGen;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    speaking.value = true;

    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);

    if (gen != _currentGen || _isDisposed) return false;

    try {
      if (audioPath != null && audioPath.isNotEmpty) {
        String? candidatePath = audioPath;
        if (language != 'am') {
          if (audioPath.startsWith('audio/am/') && audioPath.endsWith('.mp3')) {
            final base = audioPath.substring(9, audioPath.length - 4);
            final langMp3 = 'audio/$language/$base.mp3';
            final langWav = 'audio/$language/$base.wav';
            if (await _sourceForPath(langMp3) != null) {
              candidatePath = langMp3;
            } else if (await _sourceForPath(langWav) != null) {
              candidatePath = langWav;
            } else {
              candidatePath = fallbackToProvidedAudioPath ? audioPath : null;
            }
          } else if (!audioPath.startsWith('audio/$language/')) {
            candidatePath = fallbackToProvidedAudioPath ? audioPath : null;
          }
        }
        if (candidatePath != null) {
          final synthetic = Item(
            id: -1,
            categoryId: -1,
            labelAm: cleanText,
            labelEn: cleanText,
            labelOm: cleanText,
            labelTi: cleanText,
            audioPath: candidatePath,
          );
          final Source? source;
          if (language == 'am') {
            source = await _sourceFor(synthetic);
          } else {
            final clip = await _sourceForPath(candidatePath);
            source = clip == null && fallbackToProvidedAudioPath
                ? await _sourceFor(synthetic)
                : await _withMaleVoice(synthetic, language, clip);
          }
          if (gen != _currentGen || _isDisposed) return false;
          if (source != null) {
            return await _playSequence(
              [synthetic],
              gen,
              gapMs: 0,
              preResolvedSource: source,
            );
          }
        }
      }

      // For Afaan Oromoo and Tigrigna, prefer real recorded MP3 word clips and NEVER
      // fall back to generic device TTS (which lacks human Oromo/Tigrigna voices and
      // would sound robotic or speak in the wrong language).
      if (language == 'om' || language == 'ti') {
        if (fallbackItems.isNotEmpty) {
          final hasClip = await _hasAnyLanguageClip(fallbackItems, language);
          if (gen != _currentGen || _isDisposed) return false;
          if (hasClip) {
            return await _playSequence(
              fallbackItems,
              gen,
              gapMs: gapMs.clamp(0, 25),
            );
          }
        }
        if (cleanText.isNotEmpty) {
          _triggerVisualFeedback(cleanText);
        }
        return false;
      }

      if (ttsText.isNotEmpty && !FreeTierLimits.proOnlyLimited) {
        final ttsAvailable = await _ttsService.isLanguageAvailable(language);
        if (gen != _currentGen || _isDisposed) return false;
        if (ttsAvailable) {
          final ok = await _ttsService.speak(ttsText, language: language);
          if (ok) return true;
        }
      }

      if (fallbackItems.isNotEmpty) {
        return await _playSequence(fallbackItems, gen, gapMs: gapMs);
      }

      if (cleanText.isNotEmpty) {
        _triggerVisualFeedback(cleanText);
      }
      return false;
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }
  }

  Future<bool> _playSequence(
    List<Item> items,
    int gen, {
    int gapMs = 80,
    Source? preResolvedSource,
  }) async {
    bool playedAny = false;
    for (int i = 0; i < items.length; i++) {
      if (gen != _currentGen || _isDisposed) break;

      final item = items[i];
      final source = (preResolvedSource != null && i == 0)
          ? preResolvedSource
          : (language == 'am'
              ? await _sourceFor(item)
              : await _sourceForLanguage(item, language));

      if (gen != _currentGen || _isDisposed) break;
      if (source != null) {
        // Priority 1: High quality human-recorded voice clip
        final completer = Completer<void>();
        _itemCompleter = completer;

        StreamSubscription<void>? completeSub;
        StreamSubscription<PlayerState>? stateSub;

        void finish() {
          if (!completer.isCompleted) completer.complete();
        }

        completeSub = _player.onPlayerComplete.listen(
          (_) => finish(),
          onError: (_) => finish(),
          onDone: () => finish(),
          cancelOnError: true,
        );

        stateSub = _player.onPlayerStateChanged.listen(
          (state) {
            if (state == PlayerState.completed || state == PlayerState.stopped) {
              finish();
            }
          },
          onError: (_) => finish(),
          cancelOnError: true,
        );

        try {
          await _initFuture;
          await _player.play(source);
          playedAny = true;

          // Scale timeout dynamically so longer sentences never get cut off mid-word.
          final wordCount =
              item.primaryLabel(language).split(RegExp(r'\s+')).length;
          final timeoutMs = (3500 + wordCount * 1100).clamp(4500, 30000);
          await completer.future.timeout(
            Duration(milliseconds: timeoutMs),
            onTimeout: () {},
          );
        } catch (e) {
          if (!_isDisposed) {
            lastPlaybackError.value = 'Failed to play ${item.labelAm}: $e';
          }
        } finally {
          await completeSub.cancel();
          await stateSub.cancel();
          if (_itemCompleter == completer) {
            _itemCompleter = null;
          }
        }
      } else {
        // Priority 2: Offline on-device Text-To-Speech (TTS) fallback
        // (Disabled for Oromo so robotic/wrong-language Android TTS never mixes
        // with human Addis AI recordings.)
        final String text;
        if (language != 'am') {
          text = item.primaryLabel(language).trim();
        } else {
          text = (item.ttsText?.trim().isNotEmpty == true)
              ? item.ttsText!.trim()
              : item.labelAm.trim();
        }

        if (text.isNotEmpty) {
          final ttsAvailable = (FreeTierLimits.proOnlyLimited ||
                  language == 'om' ||
                  language == 'ti')
              ? false
              : await _ttsService.isLanguageAvailable(language);
          if (gen != _currentGen || _isDisposed) break;

          if (ttsAvailable) {
            try {
              final ttsSuccess =
                  await _ttsService.speak(text, language: language);
              if (ttsSuccess) {
                playedAny = true;
              } else {
                _triggerVisualFeedback(text);
              }
            } catch (e) {
              if (!_isDisposed) {
                lastPlaybackError.value = 'TTS failed for $text: $e';
              }
              _triggerVisualFeedback(text);
            }
          } else {
            // Priority 3: Accessible visual feedback if speech is unavailable
            _triggerVisualFeedback(text);
          }
        }
      }

      if (gen != _currentGen || _isDisposed) break;

      // Gap between words in a sentence
      if (gapMs > 0 && i < items.length - 1) {
        await Future<void>.delayed(Duration(milliseconds: gapMs));
      }
    }

    return playedAny;
  }

  /// Immediately interrupts any active speech playback.
  Future<void> stop() async {
    _currentGen++;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;

    final futures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      futures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(futures);

    if (!_isDisposed) {
      speaking.value = false;
    }
  }

  /// Plays the emergency communication phrase ("እርዳኝ!") with transient Android audio focus.
  ///
  /// - Requests transient audio focus ([AndroidAudioFocus.gainTransient]) with alarm usage.
  /// - Respects user volume controls without overriding hardware limits.
  /// - Optionally plays a gentle attention-getting alert chime before speaking.
  /// - Speaks the recorded emergency clip or falls back to Amharic TTS.
  /// - Releases audio focus immediately and restores standard audio context upon completion.
  /// - Emits status updates on [emergencyStatusNotifier] for accessible visual feedback.
  Future<bool> speakEmergency({
    Item? item,
    bool withAlertTone = true,
  }) async {
    if (_isDisposed || !_hasAudioEnabled) return false;

    final emergencyItem = item ??
        const Item(
          id: -99,
          categoryId: 1,
          slug: 'help_me',
          labelAm: 'እርዳኝ!',
          labelEn: 'Help!',
          labelOm: 'Na gargaaraa!',
          labelTi: 'ሓግዙኒ!',
          ttsText: 'እርዳኝ! እባካችሁ እርዳኝ!',
          audioPath: 'audio/am/help_me.mp3',
          wordType: 'emergency',
        );

    final gen = ++_currentGen;
    emergencyStatusNotifier.value = EmergencyPlaybackStatus.playing;

    // Interrupt any active in-flight word completer immediately
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;

    // Interrupt previous playback
    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);

    if (gen != _currentGen || _isDisposed) return false;

    speaking.value = true;
    bool playedAny = false;

    try {
      await _initFuture;
      // 1. Request transient audio focus for emergency communication
      if (!kIsWeb) {
        try {
          await _player.setAudioContext(emergencyAudioContext);
        } catch (_) {}
      }

      if (gen != _currentGen || _isDisposed) return false;

      // 2. Play alert chime if enabled
      if (withAlertTone) {
        try {
          final chimeBytes = generateAlertChime();
          final chimeCompleter = Completer<void>();
          final sub = _player.onPlayerComplete.listen((_) {
            if (!chimeCompleter.isCompleted) chimeCompleter.complete();
          });

          await _player.play(BytesSource(chimeBytes));
          await chimeCompleter.future.timeout(
            const Duration(milliseconds: 600),
            onTimeout: () {},
          );
          await sub.cancel();
          playedAny = true;
        } catch (_) {
          // If chime playback fails, proceed to emergency speech without crashing
        }
      }

      if (gen != _currentGen || _isDisposed) return false;

      // 3. Play the emergency phrase (recorded audio or TTS fallback)
      final speechSuccess = await _playSequence([emergencyItem], gen, gapMs: 60);
      if (speechSuccess) playedAny = true;

      if (!_isDisposed && gen == _currentGen) {
        emergencyStatusNotifier.value =
            playedAny ? EmergencyPlaybackStatus.completed : EmergencyPlaybackStatus.failed;
      }
    } catch (e) {
      if (!_isDisposed && gen == _currentGen) {
        lastPlaybackError.value = 'Emergency playback failed: $e';
        emergencyStatusNotifier.value = EmergencyPlaybackStatus.failed;
      }
    } finally {
      // 4. Properly release emergency audio focus and restore standard context
      if (!kIsWeb && !_isDisposed) {
        try {
          await _player.setAudioContext(standardAudioContext);
        } catch (_) {}
      }
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }

    return playedAny;
  }

  void _triggerVisualFeedback(String text, {String? languageOverride}) {
    if (_isDisposed) return;
    final lang = languageOverride ?? language;
    switch (lang) {
      case 'en':
        visualFeedbackNotifier.value =
            'No English voice available for "$text" (Install English TTS in Settings)';
        break;
      case 'om':
        visualFeedbackNotifier.value =
            'No Oromo audio for "$text". Please add the Oromo recording.';
        break;
      case 'ti':
        visualFeedbackNotifier.value =
            'No Tigrigna audio for "$text". Please add the Tigrigna recording.';
        break;
      default:
        visualFeedbackNotifier.value = 'የድምፅ ቅጂ አልተገኘም: "$text"';
        break;
    }
  }

  Future<bool> _hasAnyLanguageClip(List<Item> items, String lang) async {
    for (final item in items) {
      if (await _sourceForLanguage(item, lang) != null) return true;
    }
    return false;
  }

  /// Resolves a non-Amharic audio source (custom device recording or `assets/audio/<lang>/` clip).
  Future<Source?> _sourceForLanguage(Item item, String lang) async =>
      _withMaleVoice(item, lang, await _sourceForLanguageFemale(item, lang));

  Future<Source?> _sourceForLanguageFemale(Item item, String lang) async {
    final path = item.isCustom
        ? item.audioFor(lang)
        : (item.audioFor(lang) ?? item.audioPath);
    if (path != null && _isInlineOrBlobAudio(path)) {
      return UrlSource(_resolveUrlSource(path));
    }
    if (path != null && _isDeviceFile(path)) {
      try {
        final file = File(path);
        if (file.existsSync() && file.lengthSync() > 0) {
          return DeviceFileSource(path);
        }
      } catch (_) {}
    }

    if (path != null && path.isNotEmpty) {
      var norm = path.startsWith('assets/') ? path.substring(7) : path;
      if (norm.startsWith('audio/$lang/')) {
        final src = await _assetOrVoicePackSource(norm);
        if (src != null) return src;
      }
    }

    final s = item.slug ?? '';
    final cleanSlug = s.contains('.') ? s.split('.').last : s;
    if (cleanSlug.isNotEmpty) {
      final slugCandidates = <String>[
        cleanSlug,
        if (cleanSlug.startsWith('resp_')) cleanSlug.substring(5),
        if (cleanSlug == 'pain_shortcut') 'sick',
        if (cleanSlug == 'resp_ok') 'good',
      ];
      for (final slugCand in slugCandidates) {
        for (final ext in const ['mp3', 'wav']) {
          final candidate = 'audio/$lang/$slugCand.$ext';
          final src = await _assetOrVoicePackSource(candidate);
          if (src != null) return src;
        }
      }
    }
    return null;
  }

  /// Checks if an item has a playable, non-empty audio file either locally on device or bundled in assets.
  Future<bool> hasClip(Item item) async {
    if (_isDisposed) return false;
    final source = await _sourceFor(item);
    return source != null;
  }

  /// Checks whether a clip (relative to `assets/`, e.g. `audio/en/sent_123.mp3`)
  /// can be played: bundled, downloaded or fetched from the cloud.
  Future<bool> hasAssetClip(String assetPath) async {
    if (_isDisposed) return false;
    final norm = AssetRegistry.normalizeAssetPath(assetPath);
    if (!AssetRegistry.isValidRelativeAssetPath(norm)) return false;
    final cached = _assetExists[norm];
    if (cached == true) return true;
    if (cached == false) return await _assetOrVoicePackSource(norm) != null;
    final ok = await _checkAsset(norm);
    _assetExists[norm] = ok;
    return ok || await _assetOrVoicePackSource(norm) != null;
  }

  /// Checks whether [path] points to a playable device recording or bundled asset clip.
  Future<bool> canPlayPath(String path, {required String language}) async {
    if (_isDisposed || path.trim().isEmpty) return false;
    final trimmed = path.trim();
    if (_isInlineOrBlobAudio(trimmed)) return true;
    if (_isDeviceFile(trimmed)) {
      try {
        final file = File(trimmed);
        return file.existsSync() && file.lengthSync() > 0;
      } catch (_) {
        return false;
      }
    }
    return hasAssetClip(trimmed);
  }

  /// Resolves [path] to a recording, device file, bundled clip or voice pack
  /// clip, or null when nothing playable is there.
  Future<Source?> _sourceForPath(String path) async {
    if (_isInlineOrBlobAudio(path)) return UrlSource(_resolveUrlSource(path));
    if (_isDeviceFile(path)) {
      try {
        final file = File(path);
        if (file.existsSync() && file.lengthSync() > 0) {
          return DeviceFileSource(path);
        }
      } catch (_) {}
      return null;
    }
    return _assetOrVoicePackSource(
      path.startsWith('assets/') ? path.substring(7) : path,
    );
  }

  /// Plays a single pre-resolved device recording or bundled asset clip without falling back to TTS.
  Future<bool> playSinglePath(
    String path, {
    required String displayLabel,
    String? languageOverride,
  }) async {
    if (_isDisposed || !_hasAudioEnabled || path.trim().isEmpty) return false;
    final trimmed = path.trim();

    // Claim the turn before looking for the clip: it may come from the cloud,
    // and a slow earlier tap must never talk over a later one (or over Help).
    final gen = ++_currentGen;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    speaking.value = true;

    // A superseded tap reports success, so callers do not fall back to speech.
    bool superseded() => gen != _currentGen || _isDisposed;
    bool nothingToPlay() {
      if (!superseded()) speaking.value = false;
      return false;
    }

    Source? source = await _sourceForPath(trimmed);
    if (superseded()) return true;
    if (source == null) return nothingToPlay();

    // The board speaks through this method, so the male voice is applied here:
    // a bundled clip is swapped for the server male voice of the same text.
    final spoken = displayLabel.trim();
    if (spoken.isNotEmpty && source is AssetSource) {
      final lang = (languageOverride ?? language).trim();
      source = await _withMaleVoice(
        Item(
          id: -1,
          categoryId: -1,
          labelAm: spoken,
          labelEn: spoken,
          labelOm: spoken,
          labelTi: spoken,
        ),
        lang.isEmpty ? language : lang,
        source,
      );
      if (superseded()) return true;
      if (source == null) return nothingToPlay();
    }

    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);

    if (superseded()) return true;

    try {
      final label = displayLabel.trim().isEmpty ? trimmed : displayLabel.trim();
      final synthetic = Item(
        id: -1,
        categoryId: -1,
        labelAm: label,
        labelEn: label,
        labelOm: label,
        labelTi: label,
        audioPath: trimmed,
      );
      return await _playSequence(
        [synthetic],
        gen,
        gapMs: 0,
        preResolvedSource: source,
      );
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }
  }

  /// Plays a studio-recorded voice sample ("Hello, thank you") matching every
  /// combination of [languageOverride] (`am`, `en`, `om`, `ti`) and
  /// [genderOverride] (`female`, `male`). Respects subscription limits.
  Future<bool> playVoiceSample({
    String? languageOverride,
    String? genderOverride,
  }) async {
    if (_isDisposed) return false;
    final rawLang = (languageOverride ?? language).trim();
    final targetLang = FreeTierLimits.voicesLimited
        ? 'am'
        : (const {'am', 'en', 'om', 'ti'}.contains(rawLang) ? rawLang : 'am');
    final targetGender = FreeTierLimits.voicesLimited
        ? 'female'
        : ((genderOverride ?? voiceGender) == 'male' ? 'male' : 'female');

    final gen = ++_currentGen;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    speaking.value = true;

    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);
    if (gen != _currentGen || _isDisposed) return false;

    Future<Source?> resolveSampleClip(String slug) async {
      final isMale = targetGender == 'male';
      final filename = isMale ? '${slug}_male.mp3' : '$slug.mp3';
      if (!FreeTierLimits.voicesLimited &&
          !(targetLang == 'am' && !isMale)) {
        final packId = '${targetLang}_$targetGender';
        final stored = await readVoicePackSource(packId, filename);
        if (stored != null) return stored;
      }
      final assetPath = (targetLang == 'am' && isMale)
          ? 'audio/am_male/$filename'
          : 'audio/$targetLang/$filename';
      final exists = _assetExists[assetPath] ??= await _checkAsset(assetPath);
      if (exists) return AssetSource(assetPath);
      if (!FreeTierLimits.voicesLimited && cloudClip != null) {
        final packId = '${targetLang}_$targetGender';
        try {
          final bytes =
              await cloudClip!(packId, filename).timeout(maleVoiceWait);
          if (bytes != null && bytes.isNotEmpty) return BytesSource(bytes);
        } catch (_) {}
      }
      return null;
    }

    const sampleSlugs = ['hello', 'thank_you'];
    var playedAny = false;
    try {
      for (var i = 0; i < sampleSlugs.length; i++) {
        if (gen != _currentGen || _isDisposed) break;
        final src = await resolveSampleClip(sampleSlugs[i]);
        if (gen != _currentGen || _isDisposed) break;
        if (src == null) continue;
        const synthetic = Item(
          id: -1,
          categoryId: -1,
          labelAm: 'ሰላም',
          labelEn: 'Hello',
          labelOm: 'Akkam',
          labelTi: 'ሰላም',
        );
        final ok = await _playSequence(
          const [synthetic],
          gen,
          gapMs: 0,
          preResolvedSource: src,
        );
        if (ok) playedAny = true;
        if (i < sampleSlugs.length - 1 &&
            gen == _currentGen &&
            !_isDisposed) {
          await Future<void>.delayed(const Duration(milliseconds: 90));
        }
      }
      return playedAny;
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }
  }

  /// Speaks [text] directly via device TTS in [languageOverride] (or active [language]) for all four languages.
  Future<bool> speakTtsOnly(
    String text, {
    String? languageOverride,
  }) async =>
      await speakTextOrClip(text, languageOverride: languageOverride) ==
      SpokenBy.voice;

  /// Speaks [text] with the server male voice or device TTS. When neither can
  /// speak it (the web has no TTS), plays [fallbackClip] instead, so a tap is
  /// not silent while a recording of the word exists. A newer tap always wins:
  /// the fallback never plays over it.
  Future<SpokenBy> speakTextOrClip(
    String text, {
    String? languageOverride,
    String? fallbackClip,
  }) async {
    if (_isDisposed || !_hasAudioEnabled) return SpokenBy.nothing;
    final clean = text.trim();
    if (clean.isEmpty) return SpokenBy.nothing;
    final targetLang = (languageOverride ?? language).trim().isEmpty
        ? 'am'
        : (languageOverride ?? language).trim();

    final gen = ++_currentGen;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    speaking.value = true;

    final stopFutures = <Future<void>>[
      _player.stop().catchError((_) {}),
    ];
    if (_ttsService.isSpeaking.value) {
      stopFutures.add(_ttsService.stop().catchError((_) {}));
    }
    await Future.wait(stopFutures);

    if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;

    final synthetic = Item(
      id: -1,
      categoryId: -1,
      labelAm: clean,
      labelEn: clean,
      labelOm: clean,
      labelTi: clean,
    );

    try {
      // Male voice for Amharic, Oromo and Tigrinya comes from the server.
      if (_allowedVoice == 'male' &&
          (targetLang == 'am' || targetLang == 'om' || targetLang == 'ti')) {
        final male = await _serverMaleVoice(synthetic, targetLang);
        if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;
        if (male != null) {
          final ok = await _playSequence(
            [synthetic],
            gen,
            gapMs: 0,
            preResolvedSource: male,
          );
          return ok ? SpokenBy.voice : SpokenBy.nothing;
        }
      }

      final ttsAvailable = FreeTierLimits.proOnlyLimited
          ? false
          : await _ttsService.isLanguageAvailable(targetLang);
      if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;

      if (ttsAvailable) {
        final ok = await _ttsService.speak(clean, language: targetLang);
        if (ok) return SpokenBy.voice;
        if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;
      }

      if (fallbackClip != null) {
        final clip =
            await _preferMaleVoice(await _sourceForPath(fallbackClip.trim()));
        if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;
        if (clip != null &&
            await _playSequence(
              [synthetic],
              gen,
              gapMs: 0,
              preResolvedSource: clip,
            )) {
          return SpokenBy.clip;
        }
        if (gen != _currentGen || _isDisposed) return SpokenBy.nothing;
      }
      _triggerVisualFeedback(clean, languageOverride: targetLang);
      return SpokenBy.nothing;
    } catch (e) {
      if (!_isDisposed) {
        lastPlaybackError.value = 'TTS failed for $clean: $e';
        _triggerVisualFeedback(clean, languageOverride: targetLang);
      }
      return SpokenBy.nothing;
    } finally {
      if (gen == _currentGen && !_isDisposed) {
        speaking.value = false;
      }
    }
  }

  /// Resolves the playable [Source] for an item.
  ///
  /// Verifies file existence and non-zero size for local recordings,
  /// and bundle existence for asset audio clips.
  Future<Source?> _sourceFor(Item item) async =>
      _withMaleVoice(item, language, await _sourceForFemale(item));

  /// Male voice: a bundled `_male` clip plays offline in every language. For
  /// Amharic, Oromo and Tigrinya without one, the server voice (Addis AI) is
  /// tried next. Falls back to the female clip.
  Future<Source?> _withMaleVoice(Item item, String lang, Source? base) async {
    final bundled = await _preferMaleVoice(base);
    if (!identical(bundled, base)) return bundled;
    if (_allowedVoice == 'male' &&
        (lang == 'am' || lang == 'om' || lang == 'ti') &&
        (base == null || base is AssetSource)) {
      final male = await _serverMaleVoice(item, lang);
      if (male != null) return male;
    }
    return base;
  }

  final Map<String, Uint8List> _maleVoiceCache = {};

  Future<Source?> _serverMaleVoice(Item item, String language) async {
    final text = (switch (language) {
              'am' => item.labelAm,
              'om' => item.labelOm,
              _ => item.labelTi,
            } ??
            '')
        .trim();
    if (text.isEmpty) return null;
    final key = '$language:$text';
    var bytes = _maleVoiceCache[key] ?? await readStoredMaleVoice(key);
    if (bytes != null) {
      _maleVoiceCache[key] = bytes;
      return BytesSource(bytes);
    }
    // A tap must not hang on a slow network: wait a short while, then fall
    // back to the bundled clip. The download keeps going and is saved, so the
    // next tap of this word speaks at once.
    final pending = _maleVoiceDownloads[key] ??= _downloadMaleVoice(key, text, language);
    try {
      bytes = await pending.timeout(maleVoiceWait);
    } on TimeoutException {
      return null;
    }
    return bytes == null ? null : BytesSource(bytes);
  }

  /// How long a tap waits for the server male voice before using the bundled clip.
  static const maleVoiceWait = Duration(milliseconds: 2500);

  final Map<String, Future<Uint8List?>> _maleVoiceDownloads = {};

  Future<Uint8List?> _downloadMaleVoice(String key, String text, String language) async {
    try {
      final bytes = await _fetchMaleVoice(text, language);
      if (bytes != null) {
        _maleVoiceCache[key] = bytes;
        unawaited(storeMaleVoice(key, bytes));
      }
      return bytes;
    } finally {
      _maleVoiceDownloads.remove(key);
    }
  }

  /// Male voice: swap a clip for its `_male` twin from bundled assets or a
  /// downloaded PRO voice pack when available.
  Future<Source?> _preferMaleVoice(Source? source) async {
    if (_allowedVoice != 'male' || source is! AssetSource) return source;
    final path = source.path;
    final dot = path.lastIndexOf('.');
    if (!path.startsWith('audio/') || dot < 0) return source;
    final male = '${path.substring(0, dot)}_male${path.substring(dot)}';
    final resolved = await _assetOrVoicePackSource(male);
    return resolved ?? source;
  }

  /// Resolves an `audio/<lang>/<file>` path from bundled assets first, then
  /// from a downloaded PRO voice pack (APK folder or Web Cache Storage).
  Future<Source?> _assetOrVoicePackSource(String norm) async {
    if (FreeTierLimits.voicesLimited &&
        (norm.endsWith('_male.mp3') || !norm.startsWith('audio/am/'))) {
      return null;
    }
    // Amharic male clips live in their own folder, apart from the female ones.
    final places = <String>[
      if (norm.startsWith('audio/am/') && norm.endsWith('_male.mp3'))
        norm.replaceFirst('audio/am/', 'audio/am_male/'),
      norm,
    ];
    for (final place in places) {
      final ok = _assetExists[place] ??= await _checkAsset(place);
      if (ok) return AssetSource(place);
    }
    final pack = voicePackForAssetPath(norm);
    if (pack == null || FreeTierLimits.voicesLimited) return null;

    // Male voice: try the male clip before the female one outside the bundle.
    if (_allowedVoice == 'male' && !norm.endsWith('_male.mp3')) {
      final male = await _assetOrVoicePackSource(
        norm.replaceFirst(RegExp(r'\.mp3$'), '_male.mp3'),
      );
      if (male != null) return male;
    }
    final stored = await readVoicePackSource(pack.$1, pack.$2);
    if (stored != null) return stored;
    // Not downloaded: PRO users get the clip from the cloud (and keep it).
    final fetch = cloudClip;
    if (fetch == null || FreeTierLimits.voicesLimited) return null;
    // A clip the cloud just failed to give is not asked for again right away,
    // so the next tap of that word does not wait a second time.
    final missedAt = _cloudMisses[norm];
    if (missedAt != null && DateTime.now().difference(missedAt) < _missRetry) {
      return null;
    }
    try {
      final bytes = await fetch(pack.$1, pack.$2).timeout(maleVoiceWait);
      if (bytes != null) return BytesSource(bytes);
    } on TimeoutException {
      // Still downloading: it is saved when done, so the next tap may have it.
      return null;
    } catch (_) {}
    _cloudMisses[norm] = DateTime.now();
    return null;
  }

  final Map<String, DateTime> _cloudMisses = {};
  static const _missRetry = Duration(minutes: 1);

  /// Fetches one voice pack clip from the server. Set by `main()`.
  static Future<Uint8List?> Function(String packId, String filename)? cloudClip;

  Future<Source?> _sourceForFemale(Item item) async {
    final path = item.audioPath;

    if (path != null && _isInlineOrBlobAudio(path)) {
      return UrlSource(_resolveUrlSource(path));
    }

    // 1. Device file (e.g. custom recorded voice clip from MediaStore)
    if (path != null && _isDeviceFile(path)) {
      try {
        final file = File(path);
        if (file.existsSync() && file.lengthSync() > 0) {
          return DeviceFileSource(path);
        }
      } catch (_) {
        // Corrupted or inaccessible local file
      }

      // If custom file is invalid or missing, attempt fallback to seed asset if item has a slug
      final assetFallback = await _resolveAssetPath(item);
      return assetFallback != null ? AssetSource(assetFallback) : null;
    }

    // 2. Bundled seed asset clip
    final resolved = await _resolveAssetPath(item);
    return resolved != null ? AssetSource(resolved) : null;
  }

  /// Resolves the asset path for an item, normalizing prefixes and candidate slug variations.
  Future<String?> _resolveAssetPath(Item item) async {
    final raw = item.audioPath;
    final s = item.slug ?? '';
    final cleanSlug = s.contains('.') ? s.split('.').last : s;

    final candidates = <String>{};

    if (raw != null && raw.isNotEmpty && !_isDeviceFile(raw)) {
      var norm = raw;
      if (norm.startsWith('assets/')) {
        norm = norm.substring(7);
      }
      candidates.add(norm);

      if (!norm.contains('.')) {
        candidates.add('$norm.mp3');
        candidates.add('$norm.wav');
      } else {
        if (norm.endsWith('.mp3')) {
          candidates.add('${norm.substring(0, norm.length - 4)}.wav');
        } else if (norm.endsWith('.wav')) {
          candidates.add('${norm.substring(0, norm.length - 4)}.mp3');
        }
      }

      // Handle dot-prefixed category paths like "audio/am/home.yes.mp3" -> "audio/am/yes.mp3"
      final parts = norm.split('/');
      final filename = parts.last;
      if (filename.contains('.')) {
        final dotParts = filename.split('.');
        if (dotParts.length > 2) {
          final cleanFilename = '${dotParts[dotParts.length - 2]}.${dotParts.last}';
          final dir = parts.length > 1 ? parts.sublist(0, parts.length - 1).join('/') : 'audio/am';
          candidates.add('$dir/$cleanFilename');
        }
      }
    }

    if (cleanSlug.isNotEmpty) {
      candidates.add('audio/am/$cleanSlug.mp3');
      candidates.add('audio/am/$cleanSlug.wav');
      if (cleanSlug.startsWith('resp_')) {
        final stripped = cleanSlug.substring(5);
        candidates.add('audio/am/$stripped.mp3');
        candidates.add('audio/am/$stripped.wav');
      }
    }
    if (s.isNotEmpty) {
      candidates.add('audio/am/$s.mp3');
      candidates.add('audio/am/$s.wav');
    }

    // Fallback by Amharic label for quick-response panel items when slug/audioPath is set
    if ((raw != null && raw.isNotEmpty) || s.isNotEmpty) {
      const responseLabelAudio = <String, List<String>>{
        'አዎ': ['audio/am/resp_yes.mp3', 'audio/am/yes.mp3'],
        'አይ': ['audio/am/resp_no.mp3', 'audio/am/no.mp3'],
        'ነው': ['audio/am/resp_is.mp3'],
        'አይደለም': ['audio/am/resp_is_not.mp3'],
        'እሺ': ['audio/am/resp_ok.mp3'],
        'ለምን': ['audio/am/resp_why.mp3', 'audio/am/why.mp3'],
        'አመመኝ': ['audio/am/sick.mp3', 'audio/am/pain_shortcut.mp3'],
      };
      final labelFallbacks = responseLabelAudio[item.labelAm.trim()];
      if (labelFallbacks != null) {
        candidates.addAll(labelFallbacks);
      }
    }

    for (final c in candidates) {
      final cached = _assetExists[c];
      if (cached == true) return c;
      if (cached == null) {
        final ok = await _checkAsset(c);
        _assetExists[c] = ok;
        if (ok) return c;
      }
    }
    return null;
  }

  /// Verifies that the asset exists and is non-empty.
  Future<bool> _checkAsset(String path) async {
    if (!AssetRegistry.isValidRelativeAssetPath(path)) return false;
    final norm = AssetRegistry.normalizeAssetPath(path);
    final registryHit = _assetRegistry?.hasBundledAssetSync(norm);
    if (registryHit != null) return registryHit;
    try {
      final byteData = await rootBundle.load('assets/$norm');
      if (byteData.lengthInBytes <= 0) return false;
      // Guard against SPA HTML fallbacks being mistaken for bundled audio.
      if (byteData.getUint8(0) == 0x3C) return false;
      return true;
    } catch (_) {
      try {
        if (!kIsWeb) {
          final f = File('assets/$norm');
          return f.existsSync() && f.lengthSync() > 0;
        }
      } catch (_) {}
      return false;
    }
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _currentGen++;
    if (_itemCompleter?.isCompleted == false) {
      _itemCompleter!.complete();
    }
    _itemCompleter = null;
    try {
      _player.stop();
    } catch (_) {}
    try {
      _ttsService.stop();
    } catch (_) {}
    try {
      speaking.dispose();
    } catch (_) {}
    try {
      lastPlaybackError.dispose();
    } catch (_) {}
    try {
      visualFeedbackNotifier.dispose();
    } catch (_) {}
    try {
      emergencyStatusNotifier.dispose();
    } catch (_) {}
    try {
      _ttsService.dispose();
    } catch (_) {}
    try {
      _player.dispose();
    } catch (_) {}
  }
}
