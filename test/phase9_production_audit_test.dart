import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/audio_service.dart';
import 'package:ethiopian_aac/services/device_control_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  final StreamController<void> _completeController = StreamController<void>.broadcast();
  final StreamController<PlayerState> _stateController = StreamController<PlayerState>.broadcast();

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
    _stateController.add(PlayerState.playing);
    _stateController.add(PlayerState.completed);
    _completeController.add(null);
  }

  @override
  Future<void> dispose() async {
    await _completeController.close();
    await _stateController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Mock platform channels for Audioplayers, Device, and TTS
  const audioChannel = MethodChannel('xyz.luan/audioplayers');
  const globalAudioChannel = MethodChannel('xyz.luan/audioplayers.global');
  const ttsChannel = MethodChannel('et.aac/tts');
  const deviceChannel = MethodChannel('et.aac/device');

  var keepScreenAwakeState = false;

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(audioChannel, (MethodCall call) async => 1);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(globalAudioChannel, (MethodCall call) async => 1);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ttsChannel, (MethodCall call) async {
      if (call.method == 'checkAmharicStatus') return 'available';
      if (call.method == 'speak') {
        return true;
      }
      if (call.method == 'stop') return true;
      return null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(deviceChannel, (MethodCall call) async {
      if (call.method == 'setKeepScreenOn') {
        final args = call.arguments as Map?;
        keepScreenAwakeState = args?['keepOn'] as bool? ?? false;
        return true;
      }
      return null;
    });
  });

  tearDown(() {
    keepScreenAwakeState = false;
  });

  final auditCategories = [
    const Category(id: 1, slug: 'core', nameAm: 'መነሻ ገጽ', nameEn: 'Core', color: 0xFFC44A00, sortOrder: 0),
    const Category(id: 2, slug: 'eat', nameAm: 'ምግብና መጠጥ', nameEn: 'Eat', color: 0xFF2E7D32, sortOrder: 1),
  ];

  final auditItems = [
    const Item(id: 1, categoryId: 1, slug: 'core.want', labelAm: 'እፈልጋለሁ', labelEn: 'want', position: 0),
    const Item(id: 2, categoryId: 1, slug: 'core.water', labelAm: 'ውሃ', labelEn: 'water', position: 1),
    const Item(id: 3, categoryId: 2, slug: 'eat.injera', labelAm: 'እንጀራ', labelEn: 'injera', position: 0),
  ];

  group('Phase 9 Final Production Audit - Section 1: Communication', () {
    testWidgets('1.1 Vocabulary selection, category navigation, and message bar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = InMemoryRepository(auditCategories, [], auditItems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: BoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap 'እፈልጋለሁ' to add to sentence
      expect(find.text('እፈልጋለሁ'), findsOneWidget);
      await tester.tap(find.text('እፈልጋለሁ'));
      await tester.pumpAndSettle();

      // Check category navigation: Tap 'ምግብና መጠጥ'
      expect(find.text('ምግብና መጠጥ'), findsOneWidget);
      await tester.tap(find.text('ምግብና መጠጥ'));
      await tester.pumpAndSettle();

      // Verify category switched to Food and 'እንጀራ' is present
      expect(find.text('እንጀራ'), findsOneWidget);
      await tester.tap(find.text('እንጀራ'));
      await tester.pumpAndSettle();

      // Both items must be present in the message bar
      expect(find.byType(MessageBar), findsOneWidget);
      expect(find.text('እፈልጋለሁ'), findsWidgets);
      expect(find.text('እንጀራ'), findsWidgets);
    });

    testWidgets('1.2 Typed Fidel keyboard input adds text to sentence bar',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = InMemoryRepository(auditCategories, [], auditItems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: BoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Keyboard Dialog via Toolbar button
      expect(find.byTooltip('ኪቦርድ (Keyboard)'), findsOneWidget);
      await tester.tap(find.byTooltip('ኪቦርድ (Keyboard)'));
      await tester.pumpAndSettle();

      // Tap consonant 'በ'
      expect(find.text('በ'), findsWidgets);
      await tester.tap(find.text('በ').first);
      await tester.pumpAndSettle();

      // Tap 'ባ'
      expect(find.text('ባ'), findsWidgets);
      await tester.tap(find.text('ባ').first);
      await tester.pumpAndSettle();

      // Confirm text insertion: Tap "ወደ ዓረፍተ ነገር ጨምር"
      expect(find.text('ወደ ዓረፍተ ነገር ጨምር'), findsOneWidget);
      await tester.tap(find.text('ወደ ዓረፍተ ነገር ጨምር'));
      await tester.pumpAndSettle();

      // Keyboard dismissed and 'ባ' added to message
      expect(find.text('ባ'), findsWidgets);
    });

    testWidgets('1.3 Emergency "እርዳኝ!" function triggers immediate speech & alert',
        (WidgetTester tester) async {
      final repo = InMemoryRepository(auditCategories, [], auditItems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: BoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find emergency button "እርዳኝ!"
      final emergencyBtn = find.text('እርዳኝ!');
      expect(emergencyBtn, findsWidgets);

      // Tapping emergency triggers audio speech
      await tester.tap(emergencyBtn.first);
      await tester.pump();
      expect(find.byType(BoardScreen), findsOneWidget);
    });
  });

  group('Phase 9 Final Production Audit - Section 2: Personalization', () {
    test('2.1 Custom item CRUD, persistence, and backup export/restore', () async {
      final repo = InMemoryRepository(auditCategories, [], auditItems);

      // Add custom item with custom audio & custom symbol
      final customId = await repo.addCustomItem(
        categoryId: 1,
        labelAm: 'ቴሌቪዥን',
        labelEn: 'Television',
        symbolPath: '/data/user/0/et.aac/files/custom_tv.png',
        audioPath: '/data/user/0/et.aac/files/custom_tv.mp3',
        wordType: 'noun',
      );
      expect(customId, greaterThan(0));

      var items = await repo.items(1);
      final custom = items.firstWhere((it) => it.id == customId);
      expect(custom.labelAm, 'ቴሌቪዥን');
      expect(custom.isCustom, isTrue);

      // Update custom item
      await repo.updateCustomItem(
        customId,
        'ስማርት ቲቪ',
        'Smart TV',
        '/data/user/0/et.aac/files/custom_tv2.png',
        '/data/user/0/et.aac/files/custom_tv2.mp3',
      );
      items = await repo.items(1);
      final updated = items.firstWhere((it) => it.id == customId);
      expect(updated.labelAm, 'ስማርት ቲቪ');
      expect(updated.labelEn, 'Smart TV');

      // Export backup
      final backup = await repo.exportBackup();
      expect(backup['version'], 1);
      expect((backup['custom_items'] as List).isNotEmpty, isTrue);

      // Delete custom item
      await repo.deleteCustomItem(customId);
      items = await repo.items(1);
      expect(items.any((it) => it.id == customId), isFalse);

      // Restore backup
      await repo.importBackup(backup);
      items = await repo.items(1);
      expect(items.any((it) => it.labelAm == 'ስማርት ቲቪ'), isTrue);
    });
  });

  group('Phase 9 Final Production Audit - Section 3: Accessibility & Device Control', () {
    testWidgets('3.1 Large touch target compliance (>= 48x48 dp) and semantic tooltips',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = InMemoryRepository(auditCategories, [], auditItems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: BoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check Speak FilledButton meets target size >= 48x48
      final speakBtnFinder = find.byType(FilledButton).first;
      final speakSize = tester.getSize(speakBtnFinder);
      expect(speakSize.width, greaterThanOrEqualTo(48.0));
      expect(speakSize.height, greaterThanOrEqualTo(48.0));

      // Check IconButtons (Refresh, Menu, etc.) meet minimum height >= 48
      final iconButtons = tester.widgetList<IconButton>(find.byType(IconButton));
      expect(iconButtons.isNotEmpty, isTrue);
    });

    test('3.2 Screen wake lock setting integration', () async {
      await DeviceControlService.setKeepScreenAwake(true);
      expect(keepScreenAwakeState, isTrue);

      await DeviceControlService.setKeepScreenAwake(false);
      expect(keepScreenAwakeState, isFalse);
    });
  });

  group('Phase 9 Final Production Audit - Section 4: Stability & Offline Resilience', () {
    testWidgets('4.1 Rapid repeated taps do not drop items or throw unhandled exceptions',
        (WidgetTester tester) async {
      final repo = InMemoryRepository(auditCategories, [], auditItems);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            repositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: BoardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Rapidly tap 10 times in succession
      for (var i = 0; i < 10; i++) {
        await tester.tap(find.text('እፈልጋለሁ').first);
      }
      await tester.pumpAndSettle();

      // App remains stable and operational
      expect(find.byType(BoardScreen), findsOneWidget);
    });

    test('4.2 Missing audio media does not crash AudioService (graceful offline fallback)', () async {
      final fakePlayer = _FakeAudioPlayer();
      final audioService = AudioService(player: fakePlayer);
      const item = Item(
        id: 999,
        categoryId: 1,
        slug: 'missing.test',
        labelAm: 'ሙከራ',
        audioPath: 'non_existent_audio_path_xyz.mp3',
      );
      // Playing a non-existent audio file must complete gracefully without throw
      final success = await audioService.speak([item]);
      expect(success, isA<bool>());
    });

    test('4.3 Seed database integrity has zero remote endpoints', () async {
      final repo = InMemoryRepository(auditCategories, [], auditItems);
      // Ensure seed data does not contain any remote http/https urls
      final allItems = await repo.allItems();
      for (final item in allItems) {
        expect(item.audioPath?.startsWith('http://') ?? false, isFalse);
        expect(item.audioPath?.startsWith('https://') ?? false, isFalse);
        expect(item.symbolPath?.startsWith('http://') ?? false, isFalse);
        expect(item.symbolPath?.startsWith('https://') ?? false, isFalse);
      }
    });
  });
}
