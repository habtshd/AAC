import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/voice_pack_service.dart';
import 'package:ethiopian_aac/services/voice_pack_store.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/communicator_widgets.dart';
import 'package:ethiopian_aac/ui/voice_packs_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A small voice pack server; [clips] is what is published right now.
class _FakeServer implements HttpClientAdapter {
  String version = '1';
  Map<String, String> clips = {'a.mp3': 'old-a', 'b.mp3': 'old-b'};
  final List<String> fetched = [];
  int calls = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body,
      Future<void>? cancel) async {
    calls++;
    final path = options.uri.path;
    if (path.contains('/file/')) {
      final name = path.split('/').last;
      fetched.add(name);
      return ResponseBody.fromBytes(utf8.encode(clips[name]!), 200);
    }
    return ResponseBody.fromString(
        jsonEncode(path.endsWith('/manifest')
            ? {
                'version': version,
                'files': [
                  for (final e in clips.entries)
                    {
                      'name': e.key,
                      'size': e.value.length,
                      'sha256': sha256.convert(utf8.encode(e.value)).toString(),
                    }
                ],
              }
            : {
                'packs': [
                  {'id': 'om_female', 'version': version},
                  {'id': 'ti_female', 'version': version},
                ]
              }),
        200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('changed sounds are offered and only the changed clips are fetched',
      () async {
    final dir = Directory.systemTemp.createTempSync('aac_packs_');
    addTearDown(() => dir.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    final server = _FakeServer();
    final service = VoicePackService(
        dio: Dio(BaseOptions(baseUrl: 'http://test'))
          ..httpClientAdapter = server);

    // Nothing downloaded: no notice and no network call.
    expect(await service.packsWithUpdates(), isEmpty);
    expect(server.calls, 0);

    await service.downloadPack('om_female');
    expect(await service.packsWithUpdates(), isEmpty);

    // Same-length replacement, as a re-recorded clip can be.
    server
      ..version = 'v2'
      ..clips = {'a.mp3': 'new-a', 'b.mp3': 'old-b'}
      ..fetched.clear();
    expect(await service.packsWithUpdates(), {'om_female'});

    await service.downloadPack('om_female');
    expect(server.fetched, ['a.mp3']);
    expect(utf8.decode((await readVoicePackBytes('om_female', 'a.mp3'))!),
        'new-a');
    expect(await service.packsWithUpdates(), isEmpty);

    // A pack downloaded by an older app version counts as version 1.
    await storeVoicePackFile(
        'ti_female', kVoicePackCompleteMarker, Uint8List.fromList([1]));
    expect(await service.packsWithUpdates(), {'ti_female'});
    server.version = '1';
    expect(await service.packsWithUpdates(), {'om_female'});
  });

  testWidgets('the voice packs page marks an outdated pack and updates it',
      (tester) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('aac_packs_ui_');
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
      final server = _FakeServer();
      final service = VoicePackService(
          dio: Dio(BaseOptions(baseUrl: 'http://test'))
            ..httpClientAdapter = server);
      await service.downloadPack('om_female');
      server
        ..version = 'v2'
        ..clips = {'a.mp3': 'new-a', 'b.mp3': 'old-b'};

      Future<void> pumpUntil(bool Function() done) async {
        for (var i = 0; i < 100 && !done(); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      }

      final update = find.byKey(const Key('voice_pack_update_om_female'));
      await tester.pumpWidget(ProviderScope(
        overrides: [voicePackServiceProvider.overrideWithValue(service)],
        child: const MaterialApp(home: VoicePacksScreen()),
      ));
      await pumpUntil(() => update.evaluate().isNotEmpty);
      expect(update, findsOneWidget);
      // Only the downloaded pack is marked, not the one never downloaded.
      expect(find.byType(SoundUpdateMark), findsOneWidget);

      await tester.tap(update);
      await tester.pump();
      await pumpUntil(() =>
          find.byType(LinearProgressIndicator).evaluate().isEmpty &&
          update.evaluate().isEmpty);
      expect(find.byType(SoundUpdateMark), findsNothing);
      expect(await downloadedVoicePackVersion('om_female'), 'v2');
    });
  });

  testWidgets('download keeps running and shows progress after leaving page',
      (tester) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('aac_packs_bg_');
      addTearDown(() => dir.deleteSync(recursive: true));
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => dir.path,
      );
      final server = _FakeServer();
      final service = VoicePackService(
          dio: Dio(BaseOptions(baseUrl: 'http://test'))
            ..httpClientAdapter = server);

      final container = ProviderContainer(
        overrides: [voicePackServiceProvider.overrideWithValue(service)],
      );
      addTearDown(container.dispose);

      // Start download through the provider while the screen is open,
      // then navigate away (disposing VoicePacksScreen) and come back.
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(body: Text('home')),
        ),
      ));

      final pack = const VoicePackInfo(
        id: 'om_female',
        lang: 'om',
        gender: 'female',
        label: 'Afaan Oromoo Female',
        version: '1',
        fileCount: 2,
        totalBytes: 10,
      );

      final future = container
          .read(voicePackDownloadsProvider.notifier)
          .startDownload(pack);

      navKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const VoicePacksScreen()),
      );
      await tester.pump();
      expect(
        container.read(voicePackDownloadsProvider).isDownloading('om_female'),
        isTrue,
      );

      // Leave the page while download is active.
      navKey.currentState!.pop();
      await tester.pump();

      await future;
      expect(
        container.read(voicePackDownloadsProvider).isDownloading('om_female'),
        isFalse,
      );
      expect(
        container.read(voicePackDownloadsProvider).errors,
        isEmpty,
      );
      expect(await downloadedVoicePackVersion('om_female'), '1');
    });
  });
}
