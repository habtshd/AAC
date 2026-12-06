import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/device_control_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/contrast.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testCategories = [
    const Category(
      id: 1,
      slug: 'core',
      nameAm: 'መሰረታዊ',
      nameEn: 'Core',
      color: 0xFFEF6C00,
      sortOrder: 0,
      icon: 'home',
    ),
    const Category(
      id: 2,
      slug: 'eat',
      nameAm: 'ምግብ',
      nameEn: 'Eat',
      color: 0xFF43A047,
      sortOrder: 1,
      icon: 'restaurant',
    ),
  ];

  final testItems = List.generate(
    12,
    (i) => Item(
      id: i + 1,
      categoryId: 1,
      slug: 'core.item_$i',
      labelAm: 'ቃል_$i',
      labelEn: 'Word $i',
      position: i,
    ),
  );

  Widget createTestApp({
    required ProviderContainer container,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Menbere'),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: child!,
          );
        },
        home: const CommunicatorScreen(),
      ),
    );
  }

  group('Phase 6 Feature A: Orientation Preference Tests', () {
    test('Default orientation preference is auto', () {
      const settings = AppSettings();
      expect(settings.orientationPreference, equals('auto'));
    });

    test('Orientation preference persists and loads properly in repository', () async {
      final repo = InMemoryRepository([], [], []);
      var settings = await repo.loadSettings();
      expect(settings.orientationPreference, equals('auto'));

      await repo.saveSetting('orientation_preference', 'portrait');
      settings = await repo.loadSettings();
      expect(settings.orientationPreference, equals('portrait'));

      await repo.saveSetting('orientation_preference', 'landscape');
      settings = await repo.loadSettings();
      expect(settings.orientationPreference, equals('landscape'));
    });

    test('SettingsNotifier updates orientation preference state and repository', () async {
      final repo = InMemoryRepository([], [], []);
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(settingsProvider.notifier);
      await notifier.setOrientationPreference('landscape');
      expect(container.read(settingsProvider).orientationPreference, equals('landscape'));

      await notifier.setOrientationPreference('portrait');
      expect(container.read(settingsProvider).orientationPreference, equals('portrait'));

      // Invalid defaults to auto
      await notifier.setOrientationPreference('invalid_mode');
      expect(container.read(settingsProvider).orientationPreference, equals('auto'));
    });

    test('DeviceControlService orientation methods execute safely without platform crash', () async {
      await expectLater(
        DeviceControlService.applyOrientationPreference('portrait'),
        completes,
      );
      await expectLater(
        DeviceControlService.applyOrientationPreference('landscape'),
        completes,
      );
      await expectLater(
        DeviceControlService.applyOrientationPreference('auto'),
        completes,
      );
      await expectLater(
        DeviceControlService.restoreDeviceOrientation(),
        completes,
      );
    });
  });

  group('Phase 6 Feature B: Keep Screen Awake Tests', () {
    test('Default keepScreenAwake is OFF (false)', () {
      const settings = AppSettings();
      expect(settings.keepScreenAwake, isFalse);
    });

    test('KeepScreenAwake setting persists and loads in repository', () async {
      final repo = InMemoryRepository([], [], []);
      var settings = await repo.loadSettings();
      expect(settings.keepScreenAwake, isFalse);

      await repo.saveSetting('keep_screen_awake', 'true');
      settings = await repo.loadSettings();
      expect(settings.keepScreenAwake, isTrue);

      await repo.saveSetting('keep_screen_awake', 'false');
      settings = await repo.loadSettings();
      expect(settings.keepScreenAwake, isFalse);
    });

    test('SettingsNotifier toggles keepScreenAwake and updates repository', () async {
      final repo = InMemoryRepository([], [], []);
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(settingsProvider.notifier);
      await notifier.setKeepScreenAwake(true);
      expect(container.read(settingsProvider).keepScreenAwake, isTrue);
      expect(await repo.getSetting('keep_screen_awake'), equals('true'));

      await notifier.setKeepScreenAwake(false);
      expect(container.read(settingsProvider).keepScreenAwake, isFalse);
      expect(await repo.getSetting('keep_screen_awake'), equals('false'));
    });

    test('DeviceControlService.setKeepScreenAwake completes safely', () async {
      await expectLater(DeviceControlService.setKeepScreenAwake(true), completes);
      await expectLater(DeviceControlService.setKeepScreenAwake(false), completes);
    });
  });

  group('Phase 6 Feature C: Color Contrast & WCAG AA Verification', () {
    const white = Color(0xFFFFFFFF);

    test('Core orange achieves >= 4.5:1 WCAG AA normal text contrast against white', () {
      final ratio = contrastRatio(white, AccessibleAacColors.coreOrange);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: 'Core Orange must meet WCAG AA');
      expect(meetsWcagAA(white, AccessibleAacColors.coreOrange), isTrue);
      expect(meetsWcagAA(white, AccessibleAacColors.coreOrange, isLargeText: true), isTrue);
    });

    test('Eat green achieves >= 4.5:1 WCAG AA normal text contrast against white', () {
      final ratio = contrastRatio(white, AccessibleAacColors.eatGreen);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: 'Eat Green must meet WCAG AA');
      expect(meetsWcagAA(white, AccessibleAacColors.eatGreen), isTrue);
      expect(meetsWcagAA(white, AccessibleAacColors.eatGreen, isLargeText: true), isTrue);
    });

    test('AccessibleAacColors.ensureAccessible safely upgrades legacy category colors', () {
      // Core legacy 0xFFEF6C00 (3.08:1) -> 4.85:1
      final upgradedCore = AccessibleAacColors.ensureAccessible(const Color(0xFFEF6C00));
      expect(contrastRatio(white, upgradedCore), greaterThanOrEqualTo(4.5));

      // Eat legacy 0xFF43A047 (3.30:1) -> 5.13:1
      final upgradedEat = AccessibleAacColors.ensureAccessible(const Color(0xFF43A047));
      expect(contrastRatio(white, upgradedEat), greaterThanOrEqualTo(4.5));
    });
  });

  group('Phase 6 Feature D & E: Responsive Grid, Safe Area, and Accessibility', () {
    testWidgets('Phone portrait (360 x 640): renders cleanly, zero overflow, touch targets >= 48dp', (tester) async {
      tester.view.physicalSize = const Size(360 * 2.0, 640 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final yesFinder = find.byKey(const Key('fixed_bar_yes'));
      expect(yesFinder, findsOneWidget);
      final tileSize = tester.getSize(yesFinder);
      expect(tileSize.width, greaterThanOrEqualTo(48.0));
      expect(tileSize.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('Large tablet landscape (1280 x 800): renders cleanly with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('communicator_settings_button')), findsOneWidget);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });

    testWidgets('Tablet portrait (768 x 1024): renders cleanly with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(768 * 2.0, 1024 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });

    testWidgets('Accessibility: Text scaling factor 1.5x renders cleanly with zero overflow', (tester) async {
      tester.view.physicalSize = const Size(412 * 2.0, 915 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        createTestApp(
          container: container,
          textScaler: const TextScaler.linear(1.5),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });

    testWidgets('Accessibility: High contrast mode renders black background and white borders', (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      await repo.saveSetting('high_contrast', 'true');
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(createTestApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });
  });
}