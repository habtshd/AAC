import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/voice_pack_service.dart';
import 'package:ethiopian_aac/ui/voice_update_prompt.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeService extends VoicePackService {
  _FakeService() : super(dio: Dio());
  String version = 'v2';
  bool offline = false;
  final List<String> downloaded = [];

  @override
  Future<List<VoicePackInfo>> fetchCatalog() async {
    if (offline) throw StateError('offline');
    return [
      for (final id in ['am_male', 'en_male'])
        VoicePackInfo.fromJson({'id': id, 'label': id, 'version': version}),
    ];
  }

  @override
  Future<void> downloadPack(String packId,
      {void Function(VoicePackProgress progress)? onProgress,
      CancelToken? cancelToken}) async {
    downloaded.add(packId);
  }
}

void main() {
  final dialog = find.byKey(const Key('voice_update_dialog'));

  Future<_FakeService> open(WidgetTester tester) async {
    final service = _FakeService();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(InMemoryRepository([], [], [])),
        voicePackServiceProvider.overrideWithValue(service),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () =>
                  maybeShowVoiceUpdatePrompt(context, ref, {'am_male'}),
              child: const Text('check'),
            ),
          ),
        ),
      ),
    ));
    return service;
  }

  Future<void> check(WidgetTester tester) async {
    await tester.tap(find.text('check'));
    await tester.pumpAndSettle();
  }

  testWidgets('each new version is announced once', (tester) async {
    final service = await open(tester);
    await check(tester);
    expect(dialog, findsOneWidget);
    await tester.tap(find.byKey(const Key('voice_update_later')));
    await tester.pumpAndSettle();
    expect(service.downloaded, isEmpty);

    await check(tester);
    expect(dialog, findsNothing);

    service.version = 'v3';
    await check(tester);
    expect(dialog, findsOneWidget);
    await tester.tap(find.byKey(const Key('voice_update_later')));
    await tester.pumpAndSettle();
  });

  testWidgets('Update downloads only the outdated pack', (tester) async {
    final service = await open(tester);
    await check(tester);
    await tester.tap(find.byKey(const Key('voice_update_now')));
    await tester.pumpAndSettle();
    expect(service.downloaded, ['am_male']);
  });

  testWidgets('offline shows nothing and asks again later', (tester) async {
    final service = await open(tester)..offline = true;
    await check(tester);
    expect(dialog, findsNothing);
    service.offline = false;
    await check(tester);
    expect(dialog, findsOneWidget);
    await tester.tap(find.byKey(const Key('voice_update_later')));
    await tester.pumpAndSettle();
  });
}
