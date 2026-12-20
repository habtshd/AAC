import 'dart:io';
import 'dart:typed_data';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/services/asset_registry.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'audio_validation_test.dart' show FakeAudioPlayer;

/// Records server male-voice requests; answers with [reply].
class _FakeServer {
  _FakeServer([this.reply]);
  final Uint8List? reply;
  final calls = <String>[];
  Future<Uint8List?> call(String text, String language) async {
    calls.add('$language:$text');
    return reply;
  }
}

Item _item(String lang) => Item(
      id: 1,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      labelOm: 'Bishaan',
      labelTi: 'ማይ',
      audioPath: 'audio/$lang/water.mp3',
    );

({AudioService audio, FakeAudioPlayer player, _FakeServer server}) _service(
  String lang,
  Set<String> assets, {
  String gender = 'male',
  Uint8List? serverReply,
}) {
  final player = FakeAudioPlayer();
  final server = _FakeServer(serverReply);
  final audio = AudioService(
    player: player,
    assetRegistry: AssetRegistry(preloadedAssetPaths: assets),
    maleVoiceFetcher: server.call,
  )
    ..language = lang
    ..voiceGender = gender;
  addTearDown(audio.dispose);
  return (audio: audio, player: player, server: server);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final lang in ['am', 'om', 'ti']) {
    group('male voice, $lang', () {
      test('plays the bundled _male clip and never calls the server', () async {
        final s = _service(lang, {
          'audio/$lang/water.mp3',
          'audio/$lang/water_male.mp3',
        });
        expect(await s.audio.speak([_item(lang)]), isTrue);
        expect(s.player.playedSources, ['audio/$lang/water_male.mp3']);
        expect(s.server.calls, isEmpty);
      });

      test('without a _male clip, tries the server then plays female', () async {
        final s = _service(lang, {'audio/$lang/water.mp3'});
        expect(await s.audio.speak([_item(lang)]), isTrue);
        expect(s.server.calls, hasLength(1));
        expect(s.player.playedSources, ['audio/$lang/water.mp3']);
      });

      test('without a _male clip, plays the server voice when it answers', () async {
        final s = _service(lang, {'audio/$lang/water.mp3'},
            serverReply: Uint8List.fromList([1, 2, 3]));
        expect(await s.audio.speak([_item(lang)]), isTrue);
        expect(s.server.calls, hasLength(1));
        // BytesSource has no path; the fake records an empty string.
        expect(s.player.playedSources, ['']);
      });

      test('female voice never picks a _male clip', () async {
        final s = _service(lang, {
          'audio/$lang/water.mp3',
          'audio/$lang/water_male.mp3',
        }, gender: 'female');
        expect(await s.audio.speak([_item(lang)]), isTrue);
        expect(s.player.playedSources, ['audio/$lang/water.mp3']);
        expect(s.server.calls, isEmpty);
      });
    });
  }

  for (final lang in ['en', 'om', 'ti']) {
    test('male $lang sentence plays the bundled sent_*_male clip', () async {
      final s = _service(lang, {
        'audio/am/sent_test.mp3',
        'audio/$lang/sent_test.mp3',
        'audio/$lang/sent_test_male.mp3',
      });
      final ok = await s.audio.speakSentence('a test sentence', audioPath: 'audio/am/sent_test.mp3');
      expect(ok, isTrue);
      expect(s.player.playedSources, ['audio/$lang/sent_test_male.mp3']);
      expect(s.server.calls, isEmpty);
    });
  }

  test('male am sentence plays the bundled sent_*_male clip', () async {
    final s = _service('am', {'audio/am/sent_test.mp3', 'audio/am/sent_test_male.mp3'});
    final ok = await s.audio.speakSentence('ሙከራ', audioPath: 'audio/am/sent_test.mp3');
    expect(ok, isTrue);
    expect(s.player.playedSources, ['audio/am/sent_test_male.mp3']);
    expect(s.server.calls, isEmpty);
  });

  test('male om sentence without a _male clip asks the server with the Oromo text', () async {
    final s = _service('om', {'audio/am/sent_test.mp3', 'audio/om/sent_test.mp3'});
    final ok = await s.audio.speakSentence('Bishaan nan barbaada', audioPath: 'audio/am/sent_test.mp3');
    expect(ok, isTrue);
    expect(s.server.calls, ['om:Bishaan nan barbaada']);
    expect(s.player.playedSources, ['audio/om/sent_test.mp3']);
  });

  // Turns on once the am/om/ti male clips are generated
  // (scripts/generate_male_voices.py --run).
  final generated = File('assets/audio/am/water_male.mp3').existsSync() &&
      File('assets/audio/om/water_male.mp3').existsSync() &&
      File('assets/audio/ti/water_male.mp3').existsSync();
  test(
    'every seed item resolves to a bundled _male clip in am, en, om and ti',
    () async {
      final repo = await InMemoryRepository.loadFromSeed();
      final items = await repo.allItems();
      for (final lang in ['am', 'en', 'om', 'ti']) {
        final player = FakeAudioPlayer();
        final server = _FakeServer();
        final audio = AudioService(player: player, maleVoiceFetcher: server.call)
          ..language = lang
          ..voiceGender = 'male';
        final notMale = <String>[];
        for (final item in items) {
          player.playedSources.clear();
          await audio.speak([item]);
          final played = player.playedSources.isEmpty ? '' : player.playedSources.last;
          if (!played.contains('_male.')) notMale.add('${item.slug} -> $played');
        }
        audio.dispose();
        expect(server.calls, isEmpty, reason: '$lang called the server');
        expect(notMale, isEmpty, reason: 'No bundled male clip in $lang: $notMale');
      }
    },
    skip: generated
        ? false
        : 'am/om/ti male clips are not generated yet: run scripts/generate_male_voices.py --run',
  );
}
