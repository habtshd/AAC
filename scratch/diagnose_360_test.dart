import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audioplayers/audioplayers.dart';

class _TestAudioPlayer extends Fake implements AudioPlayer {
  @override
  Stream<void> get onPlayerComplete => const Stream.empty();
  @override
  Stream<PlayerState> get onPlayerStateChanged => const Stream.empty();
  @override
  Future<void> setPlayerMode(PlayerMode mode) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _TestTtsService extends Fake implements TtsService {
  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier<bool>(false);
  @override
  void dispose() => isSpeaking.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late InMemoryRepository seedRepo;
  late TileRepository tileRepo;

  setUpAll(() async {
    seedRepo = await InMemoryRepository.loadFromSeed();
    tileRepo = TileRepository(repository: seedRepo);
    await tileRepo.preload();
  });

  testWidgets('diagnose 360x640', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final player = _TestAudioPlayer();
    final tts = _TestTtsService();
    final audioService = AudioService(ttsService: tts, player: player)..language = 'en';

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(seedRepo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(language: 'en', gridColumns: 5, hasCompletedOnboarding: true),
          ),
          audioServiceProvider.overrideWithValue(audioService),
          ttsServiceProvider.overrideWithValue(tts),
          editPinProvider.overrideWith((ref) => null),
        ],
        child: const MaterialApp(home: CommunicatorScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.byKey(const Key('home_tile_requests')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.byKey(const Key('requests_tile_requests_food')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump(const Duration(milliseconds: 80));
  });
}
