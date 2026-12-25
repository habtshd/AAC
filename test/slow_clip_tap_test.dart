import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Player extends Fake implements AudioPlayer {
  final List<Source> played = [];
  final _done = StreamController<void>.broadcast();

  @override
  Stream<void> get onPlayerComplete => _done.stream;

  @override
  Stream<PlayerState> get onPlayerStateChanged => const Stream.empty();

  @override
  Future<void> play(Source source,
      {double? volume,
      double? balance,
      AudioContext? ctx,
      Duration? position,
      PlayerMode? mode}) async {
    played.add(source);
    scheduleMicrotask(() => _done.add(null));
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> setAudioContext(AudioContext ctx) async {}

  @override
  Future<void> dispose() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => AudioService.cloudClip = null);

  test('a slow cloud clip never talks over a later tap', () async {
    final cloud = Completer<Uint8List?>();
    AudioService.cloudClip = (_, __) => cloud.future;
    final player = _Player();
    final audio = AudioService(player: player);

    final first =
        audio.playSinglePath('audio/en/zz_slow.mp3', displayLabel: 'slow');
    await audio.playSinglePath('audio/am/yes.mp3', displayLabel: 'yes');
    cloud.complete(Uint8List.fromList([1, 2, 3]));

    expect(await first, isTrue); // no fallback speech for the old tap
    expect(player.played.single, isA<AssetSource>());
  });

  test('a clip the cloud does not have is asked for once, not on every tap',
      () async {
    var asked = 0;
    AudioService.cloudClip = (_, __) async {
      asked++;
      return null;
    };
    final audio = AudioService(player: _Player());

    await audio.playSinglePath('audio/en/zz_missing.mp3', displayLabel: 'x');
    await audio.playSinglePath('audio/en/zz_missing.mp3', displayLabel: 'x');

    expect(asked, 1);
  });
}
