import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/voice_pack_service.dart';
import 'package:ethiopian_aac/services/voice_pack_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

ResponseBody _bytes(String text, {String type = 'audio/mpeg'}) =>
    ResponseBody.fromBytes(utf8.encode(text), 200, headers: {
      Headers.contentTypeHeader: [type]
    });

ResponseBody _status(int code, [Map<String, List<String>> headers = const {}]) =>
    ResponseBody.fromString('', code, headers: headers);

/// Serves clips named in [names] whose content is their own name, unless
/// [reply] answers for that clip. [reply] gets the request number of the clip.
class _FakeServer implements HttpClientAdapter {
  _FakeServer(this.names);

  final List<String> names;
  ResponseBody? Function(String name, int nth)? reply;
  final Map<String, List<Uri>> requests = {};
  int active = 0;
  int maxActive = 0;

  int get clipRequests => requests.values.fold(0, (n, l) => n + l.length);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
      Future<void>? cancel) async {
    final path = options.uri.path;
    if (path.endsWith('/manifest')) {
      return ResponseBody.fromString(
          jsonEncode({
            'version': 'v7',
            'files': [
              for (final n in names)
                {
                  'name': n,
                  'size': n.length,
                  'sha256': sha256.convert(utf8.encode(n)).toString(),
                }
            ],
          }),
          200);
    }
    final name = path.split('/').last;
    final seen = requests.putIfAbsent(name, () => [])..add(options.uri);
    final nth = seen.length;
    maxActive = max(maxActive, ++active);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    active--;
    return reply?.call(name, nth) ?? _bytes(name);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const pack = 'om_female';
  // The store remembers its folder, so all tests share one and clear the pack.
  final dir = Directory.systemTemp.createTempSync('aac_download_');
  var tokenReads = 0;

  setUp(() async {
    tokenReads = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    await deleteVoicePack(pack);
  });
  tearDownAll(() => dir.deleteSync(recursive: true));

  VoicePackService serviceFor(_FakeServer server) => VoicePackService(
        dio: Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = server,
        authTokenProvider: () async {
          tokenReads++;
          return 'token';
        },
      );

  List<String> clips(int n) => [for (var i = 0; i < n; i++) 'clip$i.mp3'];

  Future<String?> stored(String name) async {
    final bytes = await readVoicePackBytes(pack, name);
    return bytes == null ? null : utf8.decode(bytes);
  }

  Matcher status(int code) => throwsA(isA<DioException>()
      .having((e) => e.response?.statusCode, 'status', code));

  test('clips download several at a time with rising progress', () async {
    final server = _FakeServer(clips(40));
    final done = <int>[];
    await serviceFor(server)
        .downloadPack(pack, onProgress: (p) => done.add(p.completedFiles));
    expect(server.maxActive, inInclusiveRange(2, 8));
    expect(done, [for (var i = 1; i <= 40; i++) i]);
    expect(server.clipRequests, 40);
    expect(tokenReads, 1);
    expect(await downloadedVoicePackVersion(pack), 'v7');
  });

  test('the same unexpected content twice is accepted', () async {
    final server = _FakeServer(clips(3))
      ..reply = (name, _) => name == 'clip1.mp3' ? _bytes('re-recorded') : null;
    await serviceFor(server).downloadPack(pack);
    expect(await stored('clip1.mp3'), 're-recorded');
    expect(await downloadedVoicePackVersion(pack), 'v7');
    final urls = server.requests['clip1.mp3']!;
    expect(urls, hasLength(2));
    expect(urls[0].queryParameters.keys, ['v']);
    expect(urls[1].queryParameters.keys, ['v', 'r']);
    expect(urls[1].queryParameters['v'], urls[0].queryParameters['v']);
  });

  test('a damaged transfer is downloaded again', () async {
    final server = _FakeServer(clips(3))
      ..reply = (name, nth) =>
          name == 'clip1.mp3' && nth <= 2 ? _bytes('damaged $nth') : null;
    await serviceFor(server).downloadPack(pack);
    expect(await stored('clip1.mp3'), 'clip1.mp3');
    expect(await downloadedVoicePackVersion(pack), 'v7');
  });

  test('always differing content fails and is never saved', () async {
    final server = _FakeServer(clips(3))
      ..reply = (name, nth) =>
          name == 'clip1.mp3' ? _bytes('damaged $nth') : null;
    await expectLater(serviceFor(server).downloadPack(pack),
        throwsA(isA<StateError>()));
    expect(await stored('clip1.mp3'), isNull);
    expect(await stored('clip2.mp3'), 'clip2.mp3');
    expect(await downloadedVoicePackVersion(pack), isNull);
  });

  test('a web page is not accepted as a clip', () async {
    final server = _FakeServer(clips(1))
      ..reply = (_, __) => _bytes('<html>sign in</html>', type: 'text/html');
    await expectLater(serviceFor(server).downloadPack(pack),
        throwsA(isA<StateError>()));
    expect(await stored('clip0.mp3'), isNull);
  });

  test('a missing clip fails the pack but the others are saved', () async {
    final names = clips(20);
    final server = _FakeServer(names)
      ..reply = (name, _) => name == 'clip0.mp3' ? _status(404) : null;
    await expectLater(serviceFor(server).downloadPack(pack), status(404));
    for (final name in names.skip(1)) {
      expect(await stored(name), name);
    }
    expect(server.requests['clip0.mp3'], hasLength(2));
    expect(await downloadedVoicePackVersion(pack), isNull);
  });

  test('a clip that fails at first is fetched in the second pass', () async {
    final server = _FakeServer(clips(5))
      ..reply =
          (name, nth) => name == 'clip0.mp3' && nth == 1 ? _status(404) : null;
    await serviceFor(server).downloadPack(pack);
    expect(await stored('clip0.mp3'), 'clip0.mp3');
    expect(await downloadedVoicePackVersion(pack), 'v7');
  });

  test('a refused account stops the pack at once', () async {
    final server = _FakeServer(clips(60))..reply = (_, __) => _status(403);
    await expectLater(serviceFor(server).downloadPack(pack), status(403));
    expect(server.clipRequests, lessThanOrEqualTo(8));
    expect(await downloadedVoicePackVersion(pack), isNull);
  });

  test('a server that is down stops the pack instead of trying every clip',
      () async {
    final server = _FakeServer(clips(60))..reply = (_, __) => _status(503);
    await expectLater(serviceFor(server).downloadPack(pack), status(503));
    // Up to 7 workers may start one more clip before the 8th failure stops all.
    expect(server.clipRequests, lessThan(8 * 5 + 8));
  });

  test('a 429 waits as long as the server asks', () async {
    final server = _FakeServer(clips(1))
      ..reply = (_, nth) => nth == 1
          ? _status(429, {
              'retry-after': ['1']
            })
          : null;
    final watch = Stopwatch()..start();
    await serviceFor(server).downloadPack(pack);
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(950));
    expect(await stored('clip0.mp3'), 'clip0.mp3');
  });

  test('cancel stops every worker and writes no marker', () async {
    final server = _FakeServer(clips(60));
    final cancel = CancelToken();
    var reports = 0;
    await expectLater(
      serviceFor(server).downloadPack(pack, cancelToken: cancel,
          onProgress: (_) {
        if (++reports == 3) cancel.cancel();
      }),
      throwsA(isA<DioException>()
          .having((e) => e.type, 'type', DioExceptionType.cancel)),
    );
    final sent = server.clipRequests;
    expect(sent, lessThan(30));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.clipRequests, sent);
    expect(await downloadedVoicePackVersion(pack), isNull);
  });

  test('cancel does not wait for a retry pause', () async {
    final server = _FakeServer(clips(1))
      ..reply = (_, __) => _status(429, {
            'retry-after': ['30']
          });
    final cancel = CancelToken();
    final watch = Stopwatch()..start();
    final download = expectLater(
        serviceFor(server).downloadPack(pack, cancelToken: cancel),
        throwsA(isA<DioException>()));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    cancel.cancel();
    await download;
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('resume skips stored clips and replaces damaged ones', () async {
    final server = _FakeServer(clips(6));
    for (final name in ['clip0.mp3', 'clip1.mp3']) {
      await storeVoicePackFile(
          pack, name, Uint8List.fromList(utf8.encode(name)));
    }
    await storeVoicePackFile(
        pack, 'clip2.mp3', Uint8List.fromList(utf8.encode('broken')));
    final skipped = <String?>{};
    await serviceFor(server).downloadPack(pack, onProgress: (p) {
      if (p.skipped) skipped.add(p.currentFile);
    });
    expect(skipped, {'clip0.mp3', 'clip1.mp3'});
    expect(server.requests.keys.toSet(),
        {'clip2.mp3', 'clip3.mp3', 'clip4.mp3', 'clip5.mp3'});
    expect(await stored('clip2.mp3'), 'clip2.mp3');
    expect(await downloadedVoicePackVersion(pack), 'v7');
  });
}
