import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/communicator_speech_service.dart';
import 'package:ethiopian_aac/services/sentence_builder.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:flutter/foundation.dart';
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

class _RecordingTtsService implements TtsService {
  _RecordingTtsService({Set<String>? supportedLanguages})
      : supportedLanguages =
            supportedLanguages ?? const <String>{'en', 'am', 'om', 'ti'};

  final Set<String> supportedLanguages;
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
  final ValueNotifier<String?> lastVisualFeedback =
      ValueNotifier<String?>(null);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) => switch (language) {
        'en' => englishStatusNotifier,
        'om' => _omNotifier,
        'ti' => _tiNotifier,
        _ => statusNotifier,
      };

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      supportedLanguages.contains(language)
          ? TtsVoiceStatus.available
          : TtsVoiceStatus.notSupported;

  @override
  Future<bool> isLanguageAvailable(String language) async =>
      supportedLanguages.contains(language);

  @override
  Future<bool> isAmharicAvailable() => isLanguageAvailable('am');

  @override
  Future<bool> openTtsSettings() async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    if (!supportedLanguages.contains(language)) return false;
    isSpeaking.value = true;
    spoken.add((language, text));
    isSpeaking.value = false;
    return true;
  }

  @override
  Future<void> stop() async {
    isSpeaking.value = false;
  }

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const builder = SentenceBuilder();

  late InMemoryRepository repository;
  late TileRepository tileRepo;

  setUp(() async {
    repository = await InMemoryRepository.loadFromSeed();
    tileRepo = TileRepository(repository: repository);
  });

  group('SentenceBuilder grammar and bundled mapping', () {
    test('covers all 7 template types in en, am, om, ti', () {
      const requestTile = CommunicationTile(
        tileKey: 't_req',
        slug: 'cookie',
        labelEn: 'Cookie',
        labelAm: 'ብስኩት',
        labelOm: 'Biskootii',
        labelTi: 'ብስኩት',
        communicatorCategory: 'food',
        templateType: 'request',
        articleByLang: {'en': 'a'},
      );
      expect(builder.build(requestTile, language: 'en').text, 'I want a cookie.');
      expect(builder.build(requestTile, language: 'am').text, 'ብስኩት እፈልጋለሁ');
      expect(builder.build(requestTile, language: 'om').text, 'Biskootii nan barbaada');
      expect(builder.build(requestTile, language: 'ti').text, 'ብስኩት ይደሊ');

      const needTile = CommunicationTile(
        tileKey: 't_need',
        slug: 'break',
        labelEn: 'Break',
        labelAm: 'እረፍት',
        labelOm: 'Boqonnaa',
        labelTi: 'ዕረፍቲ',
        communicatorCategory: 'feelings',
        templateType: 'need',
        articleByLang: {'en': 'a'},
      );
      expect(builder.build(needTile, language: 'en').text, 'I need a break.');
      expect(builder.build(needTile, language: 'am').text, 'እረፍት እፈልጋለሁ');
      expect(builder.build(needTile, language: 'om').text, 'Boqonnaa nan barbaada');
      expect(builder.build(needTile, language: 'ti').text, 'ዕረፍቲ የድልየኒ');

      const actionTile = CommunicationTile(
        tileKey: 't_act',
        slug: 'eat_action',
        labelEn: 'Eat',
        labelAm: 'መብላት',
        labelOm: 'Nyaachuu',
        labelTi: 'ምብላዕ',
        communicatorCategory: 'actions',
        templateType: 'action',
      );
      expect(builder.build(actionTile, language: 'en').text, 'I want to eat.');
      expect(builder.build(actionTile, language: 'am').text, 'መብላት እፈልጋለሁ');
      expect(builder.build(actionTile, language: 'om').text, 'Nyaachuu nan barbaada');
      expect(builder.build(actionTile, language: 'ti').text, 'ምብላዕ ይደሊ');

      const feelingTile = CommunicationTile(
        tileKey: 't_feel',
        slug: 'calm',
        labelEn: 'Calm',
        labelAm: 'ሰላም',
        labelOm: 'Nagaa',
        labelTi: 'ሰላም',
        communicatorCategory: 'feelings',
        templateType: 'feeling',
      );
      expect(builder.build(feelingTile, language: 'en').text, 'I feel calm.');
      expect(builder.build(feelingTile, language: 'am').text, 'ሰላም');
      expect(builder.build(feelingTile, language: 'om').text, "Nagaa natti dhaga'ama");
      expect(builder.build(feelingTile, language: 'ti').text, 'ሰላም ይስምዓኒ');

      const painTile = CommunicationTile(
        tileKey: 't_pain',
        slug: 'stomach',
        labelEn: 'Stomach',
        labelAm: 'ሆድ',
        labelOm: 'Garaa',
        labelTi: 'ከብዲ',
        communicatorCategory: 'pain',
        templateType: 'pain',
      );
      expect(builder.build(painTile, language: 'en').text, 'My stomach hurts.');
      expect(builder.build(painTile, language: 'am').text, 'ሆዴን አመመኝ');
      expect(builder.build(painTile, language: 'om').text, 'Garaa na dhukkube');
      expect(builder.build(painTile, language: 'ti').text, 'ከብዲ ኣሕሚሙኒ');
      expect(
        builder.build(painTile, language: 'am').bundledSentRelativePath,
        'audio/am/sent_146f9477.mp3',
      );

      const placeTile = CommunicationTile(
        tileKey: 't_place',
        slug: 'toilet',
        labelEn: 'Toilet',
        labelAm: 'ሽንት ቤት',
        labelOm: 'Mana fincaanii',
        labelTi: 'ሽቓቕ',
        communicatorCategory: 'places',
        templateType: 'place',
        articleByLang: {'en': 'the'},
      );
      expect(builder.build(placeTile, language: 'en').text, 'I want to go to the toilet.');
      expect(builder.build(placeTile, language: 'am').text, 'ወደ ሽንት ቤት መሄድ እፈልጋለሁ');
      expect(builder.build(placeTile, language: 'om').text, 'Mana fincaanii deemuu nan barbaada');
      expect(builder.build(placeTile, language: 'ti').text, 'ሽቓቕ ምኻድ ይደሊ');
      expect(
        builder.build(placeTile, language: 'en').bundledSentRelativePath,
        'audio/en/sent_069bbd8b.mp3',
      );

      const responseTile = CommunicationTile(
        tileKey: 't_resp',
        slug: 'maybe',
        labelEn: 'Maybe.',
        labelAm: 'ምናልባት',
        labelOm: 'Tarii',
        labelTi: 'ምናልባት',
        communicatorCategory: 'responses',
        templateType: 'response',
      );
      expect(builder.build(responseTile, language: 'en').text, 'Maybe.');
      expect(builder.build(responseTile, language: 'am').text, 'ምናልባት');
      expect(builder.build(responseTile, language: 'om').text, 'Tarii');
      expect(builder.build(responseTile, language: 'ti').text, 'ምናልባት');
    });

    test('handles English plurals, articles, and overrides cleanly', () {
      const pluralFood = CommunicationTile(
        tileKey: 't_plural',
        slug: 'apple',
        labelEn: 'Apple',
        labelAm: 'ፖም',
        communicatorCategory: 'food',
        templateType: 'request',
        articleByLang: {'en': 'an'},
        isPluralByLang: {'en': true},
      );
      expect(builder.build(pluralFood, language: 'en').text, 'I want apples.');

      const singleApple = CommunicationTile(
        tileKey: 't_apple',
        slug: 'apple',
        labelEn: 'Apple',
        labelAm: 'ፖም',
        communicatorCategory: 'food',
        templateType: 'request',
        articleByLang: {'en': 'an'},
        isPluralByLang: {'en': false},
      );
      expect(builder.build(singleApple, language: 'en').text, 'I want an apple.');

      const teethPain = CommunicationTile(
        tileKey: 't_teeth',
        slug: 'teeth',
        labelEn: 'Teeth',
        labelAm: 'ጥርስ',
        communicatorCategory: 'pain',
        templateType: 'pain',
      );
      expect(builder.build(teethPain, language: 'en').text, 'My teeth hurt.');
      expect(
        builder.build(teethPain, language: 'am').bundledSentRelativePath,
        isNotNull,
      );

      final customPreview = builder.previewAllLanguages(
        const CustomWordInput(
          labelEn: 'Mango',
          labelAm: 'ማንጎ',
          labelOm: 'Maangoo',
          labelTi: 'ማንጎ',
          communicatorCategory: 'food',
          templateType: 'request',
          articleEn: 'a',
          sentenceOverrideEn: 'Please give me sweet mango.',
        ),
      );
      expect(customPreview['en']!.text, 'Please give me sweet mango.');
      expect(customPreview['en']!.usedOverride, isTrue);
      expect(customPreview['am']!.text, 'ማንጎ እፈልጋለሁ');
      expect(customPreview['om']!.text, 'Maangoo nan barbaada');
      expect(customPreview['ti']!.text, 'ማንጎ ይደሊ');
      expect(customPreview['am']!.bundledSentRelativePath, isNull);
    });

    test('builds sentences for single toilet tile and active audio-backed extra tiles', () async {
      final toilet = await tileRepo.getTileBySlug('places.toilet');
      expect(toilet, isNotNull);
      for (final lang in kCommunicatorLanguages) {
        final built = builder.build(toilet!, language: lang);
        expect(built.bundledSentRelativePath, 'audio/$lang/sent_069bbd8b.mp3');
      }

      for (final slug in const ['resp_ok', 'resp_is', 'resp_is_not']) {
        final tile = await tileRepo.getTileBySlug(slug);
        expect(tile, isNotNull, reason: 'Missing audio-backed tile $slug');
        for (final lang in kCommunicatorLanguages) {
          final built = builder.build(tile!, language: lang);
          expect(built.text.trim(), isNotEmpty);
        }
      }
    });
  });

  group('CommunicatorSpeechService playback & TTS fallback', () {
    late _RecordingAudioPlayer player;
    late _RecordingTtsService tts;
    late AudioService audioService;
    late CommunicatorSpeechService speech;

    setUp(() {
      player = _RecordingAudioPlayer();
      tts = _RecordingTtsService();
      audioService = AudioService(
        ttsService: tts,
        player: player,
      );
      speech = CommunicatorSpeechService(audioService: audioService);
    });

    tearDown(() {
      audioService.dispose();
    });

    test('plays bundled sent_* clips for toilet in all four languages', () async {
      final toilet = (await tileRepo.getTileBySlug('places.toilet'))!;

      final enRes = await speech.speakTile(toilet, languageOverride: 'en');
      expect(enRes.played, isTrue);
      expect(enRes.source, 'bundled_sentence');
      expect(enRes.resolvedPath, 'audio/en/sent_069bbd8b.mp3');

      final amRes = await speech.speakTile(toilet, languageOverride: 'am');
      expect(amRes.played, isTrue);
      expect(amRes.source, 'bundled_sentence');
      expect(amRes.resolvedPath, 'audio/am/sent_069bbd8b.mp3');

      final tiRes = await speech.speakTile(toilet, languageOverride: 'ti');
      expect(tiRes.played, isTrue);
      expect(tiRes.source, 'bundled_sentence');
      expect(tiRes.resolvedPath, 'audio/ti/sent_069bbd8b.mp3');

      final omRes = await speech.speakTile(toilet, languageOverride: 'om');
      expect(omRes.played, isTrue);
      expect(omRes.source, 'bundled_sentence');
      expect(omRes.resolvedPath, 'audio/om/sent_069bbd8b.mp3');
    });

    test('plays bundled sentence clips for stomach pain and injera across languages', () async {
      final stomach = (await tileRepo.getTileBySlug('body.stomach'))!;
      final resStomachOm = await speech.speakTile(stomach, languageOverride: 'om');
      expect(resStomachOm.played, isTrue);
      expect(resStomachOm.source, 'bundled_sentence');
      expect(resStomachOm.resolvedPath, 'audio/om/sent_146f9477.mp3');

      final injera = (await tileRepo.getTileBySlug('food.injera'))!;
      final resInjeraEn = await speech.speakTile(injera, languageOverride: 'en');
      expect(resInjeraEn.played, isTrue);
      expect(resInjeraEn.source, 'bundled_sentence');
      expect(resInjeraEn.resolvedPath, 'audio/en/sent_e80fbfcd.mp3');
    });

    test('response tiles play human clips and missing assets fall back to TTS cleanly', () async {
      final yes = (await tileRepo.getTileBySlug('home.yes'))!;
      final yesRes = await speech.speakTile(yes, languageOverride: 'en');
      expect(yesRes.played, isTrue);
      expect(yesRes.source, 'response_clip');
      expect(
        yesRes.resolvedPath,
        anyOf('audio/en/yes.mp3', 'audio/en/resp_yes.mp3'),
      );

      const missingClipTile = CommunicationTile(
        tileKey: 'custom:missing_clip_test',
        slug: 'missing_clip_test',
        labelEn: 'Missing Clip',
        labelAm: 'ሙከራ',
        labelOm: 'Yaalii',
        labelTi: 'ፈተነ',
        communicatorCategory: 'responses',
        templateType: 'response',
        isCustom: true,
      );
      for (final lang in kCommunicatorLanguages) {
        final res = await speech.speakTile(missingClipTile, languageOverride: lang);
        expect(res.played, isTrue);
        expect(res.source, 'tts');
      }
      expect(tts.spoken.map((e) => e.$1).toList(), kCommunicatorLanguages);
    });

    test('custom words play active-language recording if present, else TTS in all 4 languages', () async {
      final tempDir = await Directory.systemTemp.createTemp('aac_phase3_custom_');
      addTearDown(() async {
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final audioByLang = <String, String>{};
      for (final lang in kCommunicatorLanguages) {
        final f = File('${tempDir.path}/custom_$lang.mp3');
        await f.writeAsBytes(const <int>[1, 2, 3, 4]);
        audioByLang[lang] = f.path;
      }

      final recordedCustom = CommunicationTile(
        tileKey: 'custom_101',
        customId: 101,
        slug: 'custom_101',
        labelEn: 'Mango',
        labelAm: 'ማንጎ',
        labelOm: 'Maangoo',
        labelTi: 'ማንጎ',
        audioByLang: audioByLang,
        communicatorCategory: 'food',
        templateType: 'request',
        articleByLang: const {'en': 'a'},
        isCustom: true,
      );

      for (final lang in kCommunicatorLanguages) {
        final res = await speech.speakTile(recordedCustom, languageOverride: lang);
        expect(res.played, isTrue);
        expect(res.source, 'custom_recording');
        expect(res.resolvedPath, audioByLang[lang]);
      }
      expect(tts.spoken, isEmpty);

      // Now test partial custom recordings (only English has a file; am/om/ti must use TTS)
      final partialCustom = CommunicationTile(
        tileKey: 'custom_102',
        customId: 102,
        slug: 'custom_102',
        labelEn: 'Juice',
        labelAm: 'ጁስ',
        labelOm: 'Cuunfaa',
        labelTi: 'ጽማቕ',
        audioByLang: {'en': audioByLang['en']!},
        communicatorCategory: 'drink',
        templateType: 'request',
        isCustom: true,
      );

      final enOnly = await speech.speakTile(partialCustom, languageOverride: 'en');
      expect(enOnly.source, 'custom_recording');
      expect(enOnly.resolvedPath, audioByLang['en']);

      for (final lang in const ['am', 'om', 'ti']) {
        final res = await speech.speakTile(partialCustom, languageOverride: lang);
        expect(res.played, isTrue);
        expect(res.source, 'tts');
      }
      expect(tts.spoken, <(String, String)>[
        ('am', 'ጁስ እፈልጋለሁ'),
        ('om', 'Cuunfaa nan barbaada'),
        ('ti', 'ጽማቕ ይደሊ'),
      ]);
    });

    test('MethodChannelTtsService exposes status notifiers for all 4 languages', () {
      final service = MethodChannelTtsService();
      addTearDown(service.dispose);

      expect(service.statusFor('am'), same(service.statusNotifier));
      expect(service.statusFor('en'), same(service.englishStatusNotifier));
      expect(service.statusFor('om'), isNot(same(service.statusNotifier)));
      expect(service.statusFor('ti'), isNot(same(service.statusNotifier)));
      expect(service.statusFor('om'), isNot(same(service.statusFor('ti'))));
    });
  });

  group('No speech engine (the website): the word recording plays', () {
    late _RecordingAudioPlayer player;
    late AudioService audioService;
    late CommunicatorSpeechService speech;

    setUp(() {
      player = _RecordingAudioPlayer();
      audioService = AudioService(
        ttsService: _RecordingTtsService(supportedLanguages: const <String>{}),
        player: player,
      );
      speech = CommunicatorSpeechService(audioService: audioService);
    });

    tearDown(() {
      audioService.dispose();
    });

    Future<SpeechPlaybackResult> tap(CommunicationTile tile, String lang) =>
        speech.speakSentence(builder.build(tile, language: lang), tile: tile);

    test('Help, feelings and verbs are not silent in any language', () async {
      for (final slug in const [
        'home.help_me', 'home.go', 'home.open', 'home.close', 'actions.sleep',
        'feelings.hungry', 'feelings.thirsty', 'feelings.tired',
        'feelings.sleepy', 'feelings.sad', 'people.neighbor', 'home.ate',
      ]) {
        final tile = (await tileRepo.getTileByKey(slug))!;
        for (final lang in kCommunicatorLanguages) {
          player.playedSources.clear();
          final res = await tap(tile, lang);
          final word = slug.split('.').last;
          expect(res.played, isTrue, reason: '$slug $lang');
          expect(player.playedSources, hasLength(1), reason: '$slug $lang');
          if (res.source == 'word_clip') {
            expect(res.resolvedPath, 'audio/$lang/$word.mp3');
          }
        }
      }
    });

    test('every seed tile with a word recording makes a sound', () async {
      final silent = <String>[];
      for (final tile in await tileRepo.getSearchableTiles()) {
        for (final lang in kCommunicatorLanguages) {
          final word = tile.slug.split('.').last;
          if (!await audioService.hasAssetClip('audio/$lang/$word.mp3')) continue;
          final res = await tap(tile, lang);
          if (!res.played) silent.add('${tile.tileKey} $lang');
        }
      }
      expect(silent, isEmpty);
    });

    test('a written sentence is never replaced by the bare word', () async {
      final tile = (await tileRepo.getTileByKey('feelings.hungry'))!;
      final res = await speech.speakResolvedExpression(
        builder.resolveForIntention(
          tile,
          intention: CommunicationIntention.request,
          language: 'en',
          contextExpression: const ContextExpression(
            tileKey: 'feelings.hungry',
            intention: 'request',
            textEn: 'I am not hungry',
            isCustomOverride: true,
          ),
        ),
      );
      expect(res.played, isFalse);
      expect(player.playedSources, isEmpty);
    });

    test('a device voice still says the whole sentence', () async {
      final tts = _RecordingTtsService();
      final voicePlayer = _RecordingAudioPlayer();
      final service = AudioService(ttsService: tts, player: voicePlayer);
      addTearDown(service.dispose);
      const tile = CommunicationTile(
        tileKey: 'objects.lamp',
        slug: 'objects.lamp',
        labelAm: 'ፋኖስ',
        communicatorCategory: 'requests_objects',
        templateType: 'request',
      );
      final res = await CommunicatorSpeechService(audioService: service)
          .speakSentence(builder.build(tile, language: 'am'), tile: tile);
      expect(res.source, 'tts');
      expect(tts.spoken, <(String, String)>[('am', 'ፋኖስ እፈልጋለሁ')]);
      expect(voicePlayer.playedSources, isEmpty);
    });
  });
}
