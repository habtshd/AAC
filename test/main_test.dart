import 'package:flutter/services.dart';
import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('xyz.luan/audioplayers');
  const globalChannel = MethodChannel('xyz.luan/audioplayers.global');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => 1);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(globalChannel, (MethodCall call) async => 1);
  });

  testWidgets('App boots on desktop with InMemoryRepository without database error',
      (tester) async {
    final repo = await tester.runAsync(() async => InMemoryRepository.loadFromSeed());
    if (repo == null) return;
    final tileRepo = TileRepository(repository: repo);
    await tester.runAsync(() => tileRepo.preload());
    final settings = await repo.loadSettings();
    final pin = await repo.getSetting('edit_pin');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            settings.copyWith(hasCompletedOnboarding: true),
          ),
          editPinProvider.overrideWith((ref) => pin),
        ],
        child: const AacApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify CommunicatorScreen loaded and DatabaseErrorApp is NOT rendered
    expect(find.byType(DatabaseErrorApp), findsNothing);
    expect(find.byType(AacApp), findsOneWidget);
    expect(find.byType(CommunicatorScreen), findsOneWidget);
    expect(find.text('ዳታቤዙን መክፈት አልተቻለም\n(Failed to open database)'), findsNothing);
  });
}
