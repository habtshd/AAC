import 'dart:io';

import 'package:ethiopian_aac/services/voice_pack_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(int seed, [int length = 4096]) =>
    Uint8List.fromList(List.generate(length, (i) => (seed + i) % 251));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // One folder for the whole file: the store remembers its root path.
  late Directory root;
  const pack = 'om_female';
  Directory packDir() => Directory('${root.path}/voice_packs/$pack');
  List<String> names() => [
        for (final f in packDir().listSync()) f.uri.pathSegments.last,
      ];

  setUpAll(() {
    root = Directory.systemTemp.createTempSync('aac_store_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => root.path,
    );
  });
  tearDown(() => deleteVoicePack(pack));
  tearDownAll(() => root.deleteSync(recursive: true));

  test('reading a missing pack finds nothing and creates no folder', () async {
    expect(await readVoicePackBytes(pack, 'a.mp3'), isNull);
    expect(await readVoicePackSource(pack, 'a.mp3'), isNull);
    expect(await hasVoicePackFile(pack, 'a.mp3'), isFalse);
    expect(await isVoicePackDownloaded(pack), isFalse);
    expect(await downloadedVoicePackVersion(pack), isNull);
    await deleteVoicePack(pack);
    expect(packDir().existsSync(), isFalse);
  });

  test('many clips saved at once are all intact', () async {
    await Future.wait([
      for (var i = 0; i < 300; i++)
        storeVoicePackFile(pack, 'c$i.mp3', _bytes(i)),
    ]);
    for (var i = 0; i < 300; i++) {
      expect(await readVoicePackBytes(pack, 'c$i.mp3'), _bytes(i));
    }
    expect(names(), hasLength(300));
    expect(names().where((n) => n.endsWith('.part')), isEmpty);
  });

  test('simultaneous saves of one clip leave one intact file', () async {
    for (var round = 0; round < 20; round++) {
      // Different contents and lengths, so a mixed file would be noticed.
      final versions = [
        for (var i = 0; i < 4; i++) _bytes(i * 50, 20000 + i * 5000),
      ];
      await Future.wait([
        for (final v in versions) storeVoicePackFile(pack, 'a.mp3', v),
      ]);
      expect(await readVoicePackBytes(pack, 'a.mp3'),
          anyOf([for (final v in versions) equals(v)]));
      expect(names(), ['a.mp3']);
    }
  });

  test('a deleted pack can be saved again', () async {
    await storeVoicePackFile(pack, 'a.mp3', _bytes(1));
    await storeVoicePackFile(pack, kVoicePackCompleteMarker, _bytes(65, 2));
    expect(await downloadedVoicePackVersion(pack), 'AB');

    await deleteVoicePack(pack);
    expect(packDir().existsSync(), isFalse);
    expect(await isVoicePackDownloaded(pack), isFalse);

    await storeVoicePackFile(pack, 'a.mp3', _bytes(2));
    expect(await readVoicePackBytes(pack, 'a.mp3'), _bytes(2));
  });

  test('a folder removed behind the store is created again', () async {
    await storeVoicePackFile(pack, 'a.mp3', _bytes(1));
    packDir().deleteSync(recursive: true);
    await Future.wait([
      for (var i = 0; i < 8; i++)
        storeVoicePackFile(pack, 'c$i.mp3', _bytes(i)),
    ]);
    expect(names(), hasLength(8));
  });

  test('a failed save reports the error and leaves no temporary file',
      () async {
    // A folder in the clip's place makes the final rename fail.
    Directory('${packDir().path}/a.mp3/x').createSync(recursive: true);
    await expectLater(storeVoicePackFile(pack, 'a.mp3', _bytes(1)),
        throwsA(isA<FileSystemException>()));
    expect(names().where((n) => n.endsWith('.part')), isEmpty);
  });
}
