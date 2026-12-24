import 'package:flutter/foundation.dart';

import '../data/tile_repository.dart';
import 'audio_service.dart';
import 'sentence_builder.dart';

/// Structured outcome from [CommunicatorSpeechService] playback.
class SpeechPlaybackResult {
  const SpeechPlaybackResult({
    required this.played,
    required this.source,
    this.sentence,
    this.resolvedPath,
  });

  /// Whether audio or TTS playback succeeded.
  final bool played;

  /// Resolution path used: `'custom_recording'`, `'response_clip'`,
  /// `'bundled_sentence'`, `'word_clip'`, `'tts'`, or `'none'`.
  final String source;

  /// Grammar-built sentence (if playback was triggered from a tile/sentence).
  final BuiltSentence? sentence;

  /// File or asset path when a recorded clip was played.
  final String? resolvedPath;
}

/// Phase 3 speech orchestrator for communicator tiles across all four languages
/// (`en`, `am`, `om`, `ti`):
/// - Custom words play the active language's custom recording if present, or TTS.
/// - `response` tiles play response clips first, then bundled sentences, then TTS.
/// - Grammatical templates (`request`, `need`, `action`, `feeling`, `pain`, `place`)
///   play bundled `sent_<hash>` clips first, then a voice (server male voice or
///   device TTS), then the word's own recording when no voice is available.
class CommunicatorSpeechService {
  CommunicatorSpeechService({
    required AudioService audioService,
    SentenceBuilder sentenceBuilder = const SentenceBuilder(),
  })  : _audioService = audioService,
        _sentenceBuilder = sentenceBuilder;

  final AudioService _audioService;
  final SentenceBuilder _sentenceBuilder;
  int _sequenceGen = 0;

  ValueNotifier<bool> get isSpeaking => _audioService.speaking;

  String get language => _audioService.language;

  set language(String value) => _audioService.language = value;

  Future<void> stop() {
    _sequenceGen++;
    return _audioService.stop();
  }

  /// Speaks a [ResolvedExpression] using explicit context recording first,
  /// then bundled/word/TTS playback via [speakSentence], never fabricating audio.
  Future<SpeechPlaybackResult> speakResolvedExpression(
    ResolvedExpression resolved,
  ) async {
    if (!resolved.isAvailable || resolved.sentence == null) {
      return const SpeechPlaybackResult(played: false, source: 'none');
    }
    final built = resolved.sentence!;
    final lang = _normalizeLang(built.language);
    final explicit = resolved.explicitAudioPath?.trim();
    if (explicit != null &&
        explicit.isNotEmpty &&
        await _audioService.canPlayPath(explicit, language: lang)) {
      final played = await _audioService.playSinglePath(
        explicit,
        displayLabel: built.text,
        languageOverride: lang,
      );
      if (played) {
        return SpeechPlaybackResult(
          played: true,
          source: 'context_recording',
          sentence: built,
          resolvedPath: explicit,
        );
      }
    }
    // A sentence written for this word (by a caregiver) may say more than, or
    // the opposite of, the word, so the word alone must not stand in for it.
    return speakSentence(
      built,
      tile: resolved.tile,
      wordFallback: resolved.source != 'context_expression',
    );
  }

  /// Speaks a sequence of [ResolvedExpression] tokens sequentially, cancelling
  /// any prior sequence if called rapidly.
  Future<bool> speakResolvedSequence(
    List<ResolvedExpression> expressions, {
    int gapMs = 80,
  }) async {
    final available =
        expressions.where((e) => e.isAvailable && e.sentence != null).toList();
    if (available.isEmpty) return false;

    final gen = ++_sequenceGen;
    var anyPlayed = false;
    for (int i = 0; i < available.length; i++) {
      if (gen != _sequenceGen) return anyPlayed;
      final res = await speakResolvedExpression(available[i]);
      if (res.played) anyPlayed = true;
      if (gen != _sequenceGen) return anyPlayed;
      if (i < available.length - 1 && gapMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: gapMs));
      }
    }
    return anyPlayed;
  }

  /// Builds the sentence for [tile] in [languageOverride] (or active language)
  /// and speaks it according to Phase 3 resolution rules.
  /// Speaks only the word of [tile] (its own word clip, else TTS of the label).
  /// Used by the Words hub so taps say "X", not "I want X".
  Future<SpeechPlaybackResult> speakWordOnly(
    CommunicationTile tile, {
    String? languageOverride,
  }) async {
    final lang = _normalizeLang(languageOverride ?? _audioService.language);
    final label = tile.displayLabel(lang);
    final clip = await _findFirstPlayableWordClip(tile, lang);
    if (clip != null) {
      final played = await _audioService.playSinglePath(
        clip,
        displayLabel: label,
        languageOverride: lang,
      );
      if (played) {
        return SpeechPlaybackResult(
          played: true,
          source: 'word_clip',
          resolvedPath: clip,
        );
      }
    }
    final ttsOk = await _audioService.speakTtsOnly(
      label,
      languageOverride: lang,
    );
    return SpeechPlaybackResult(
      played: ttsOk,
      source: ttsOk ? 'tts' : 'none',
    );
  }

  Future<SpeechPlaybackResult> speakTile(
    CommunicationTile tile, {
    String? languageOverride,
  }) async {
    final lang = _normalizeLang(languageOverride ?? _audioService.language);
    final built = _sentenceBuilder.build(tile, language: lang);

    // 1. Custom words: active-language custom recording if present, else TTS.
    if (tile.isCustom) {
      final customAudio = tile.audioFor(lang);
      if (customAudio != null &&
          customAudio.trim().isNotEmpty &&
          await _audioService.canPlayPath(customAudio, language: lang)) {
        final played = await _audioService.playSinglePath(
          customAudio,
          displayLabel: built.text,
          languageOverride: lang,
        );
        if (played) {
          return SpeechPlaybackResult(
            played: true,
            source: 'custom_recording',
            sentence: built,
            resolvedPath: customAudio,
          );
        }
      }

      final fallbackText =
          built.text.trim().isNotEmpty ? built.text : tile.displayLabel(lang);
      final ttsOk = await _audioService.speakTtsOnly(
        fallbackText,
        languageOverride: lang,
      );
      return SpeechPlaybackResult(
        played: ttsOk,
        source: ttsOk ? 'tts' : 'none',
        sentence: built,
      );
    }

    // 2. Response / speak-as-is tiles: prefer human response clips.
    if (built.templateType == 'response') {
      final responseClip = await _findFirstPlayableWordClip(tile, lang);
      if (responseClip != null) {
        final played = await _audioService.playSinglePath(
          responseClip,
          displayLabel: built.text,
          languageOverride: lang,
        );
        if (played) {
          return SpeechPlaybackResult(
            played: true,
            source: 'response_clip',
            sentence: built,
            resolvedPath: responseClip,
          );
        }
      }

      final sentPath = built.bundledSentRelativePath;
      if (sentPath != null && await _audioService.hasAssetClip(sentPath)) {
        final played = await _audioService.playSinglePath(
          sentPath,
          displayLabel: built.text,
          languageOverride: lang,
        );
        if (played) {
          return SpeechPlaybackResult(
            played: true,
            source: 'bundled_sentence',
            sentence: built,
            resolvedPath: sentPath,
          );
        }
      }

      final ttsOk = await _audioService.speakTtsOnly(
        built.text,
        languageOverride: lang,
      );
      return SpeechPlaybackResult(
        played: ttsOk,
        source: ttsOk ? 'tts' : 'none',
        sentence: built,
      );
    }

    // 3. Sentence templates: bundled `sent_<hash>` clip first, then single-clause
    // word clip if applicable (e.g., emergency/help), then TTS fallback.
    return _speakBuiltTemplateSentence(built, tile: tile);
  }

  /// Speaks an already built [BuiltSentence], optionally tied to [tile].
  Future<SpeechPlaybackResult> speakSentence(
    BuiltSentence built, {
    CommunicationTile? tile,
    bool wordFallback = true,
  }) async {
    if (tile != null && (tile.isCustom || built.templateType == 'response')) {
      return speakTile(tile, languageOverride: built.language);
    }
    return _speakBuiltTemplateSentence(
      built,
      tile: tile,
      wordFallback: wordFallback,
    );
  }

  Future<SpeechPlaybackResult> _speakBuiltTemplateSentence(
    BuiltSentence built, {
    CommunicationTile? tile,
    bool wordFallback = true,
  }) async {
    final lang = _normalizeLang(built.language);
    final sentPath = built.bundledSentRelativePath;
    if (sentPath != null && await _audioService.hasAssetClip(sentPath)) {
      final played = await _audioService.playSinglePath(
        sentPath,
        displayLabel: built.text,
        languageOverride: lang,
      );
      if (played) {
        return SpeechPlaybackResult(
          played: true,
          source: 'bundled_sentence',
          sentence: built,
          resolvedPath: sentPath,
        );
      }
    }

    final wordClip =
        tile == null ? null : await _findFirstPlayableWordClip(tile, lang);
    if (tile != null &&
        wordClip != null &&
        _allowsSingleWordClipFallback(tile, built)) {
      final played = await _audioService.playSinglePath(
        wordClip,
        displayLabel: built.text,
        languageOverride: lang,
      );
      if (played) {
        return SpeechPlaybackResult(
          played: true,
          source: 'word_clip',
          sentence: built,
          resolvedPath: wordClip,
        );
      }
    }

    // No recording of the whole sentence: a voice says it, or, without any
    // voice (always the case on the web), the word's own recording plays.
    final spokenBy = await _audioService.speakTextOrClip(
      built.text,
      languageOverride: lang,
      fallbackClip: wordFallback ? wordClip : null,
    );
    return SpeechPlaybackResult(
      played: spokenBy != SpokenBy.nothing,
      source: switch (spokenBy) {
        SpokenBy.voice => 'tts',
        SpokenBy.clip => 'word_clip',
        SpokenBy.nothing => 'none',
      },
      sentence: built,
      resolvedPath: spokenBy == SpokenBy.clip ? wordClip : null,
    );
  }

  static String _normalizeLang(String raw) {
    final clean = raw.trim().toLowerCase();
    return kCommunicatorLanguages.contains(clean) ? clean : 'am';
  }

  static bool _allowsSingleWordClipFallback(
    CommunicationTile tile,
    BuiltSentence built,
  ) {
    final bare = _bareSlug(tile.slug);
    if (bare == 'help' ||
        bare == 'help_me' ||
        bare == 'requests_help' ||
        bare == 'emergency_help' ||
        bare == 'pain_shortcut' ||
        bare == 'general_pain') {
      return true;
    }
    return _spokenKey(built.text) ==
        _spokenKey(tile.displayLabel(built.language));
  }

  /// Punctuation at the end does not change the words: "I ate." is "I ate".
  static String _spokenKey(String text) =>
      text.trim().toLowerCase().replaceAll(RegExp(r'[.!?።፣؟\s]+$'), '');

  Future<String?> _findFirstPlayableWordClip(
    CommunicationTile tile,
    String lang,
  ) async {
    for (final candidate in _candidateWordClips(tile, lang)) {
      if (await _audioService.canPlayPath(candidate, language: lang)) {
        return candidate;
      }
    }
    return null;
  }

  static List<String> _candidateWordClips(
    CommunicationTile tile,
    String lang,
  ) {
    final candidates = <String>{};

    final explicit = tile.audioFor(lang)?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      candidates.add(explicit);
      if (explicit.startsWith('audio/') && !explicit.startsWith('audio/$lang/')) {
        final fileName = explicit.split('/').last;
        candidates.add('audio/$lang/$fileName');
      }
    }

    final bare = _bareSlug(tile.slug);
    if (bare.isNotEmpty) {
      final slugBases = <String>{
        bare,
        if (bare.startsWith('resp_')) bare.substring(5),
        if (!bare.startsWith('resp_') &&
            (bare == 'yes' || bare == 'no' || bare == 'ok' || bare == 'is' || bare == 'is_not' || bare == 'why'))
          'resp_$bare',
        if (bare == 'pain_shortcut' || bare == 'general_pain') 'pain_shortcut',
        if (bare == 'pain_shortcut' || bare == 'general_pain') 'sick',
        if (bare == 'resp_ok') 'good',
        if (bare == 'emergency_help' || bare == 'help' || bare == 'requests_help')
          'help_me',
      };
      for (final base in slugBases) {
        candidates.add('audio/$lang/$base.mp3');
        candidates.add('audio/$lang/$base.wav');
      }
    }

    return candidates.toList(growable: false);
  }

  static String _bareSlug(String slug) {
    final clean = slug.trim();
    return clean.contains('.') ? clean.split('.').last : clean;
  }
}
