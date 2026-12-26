import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testCategories = [
    const Category(
      id: 1,
      slug: 'core',
      nameAm: 'መሰረታዊ',
      nameEn: 'Core',
      color: 0xFFC44A00,
      sortOrder: 0,
      icon: 'home',
    ),
  ];

  final testItems = [
    const Item(
      id: 1,
      categoryId: 1,
      slug: 'core.yes',
      labelAm: 'አዎ',
      labelEn: 'Yes',
      position: 0,
    ),
  ];

  group('Phase 7 Task 1: Launcher Icons & Adaptive Vector Verification', () {
    const densities = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };

    test('All 5 mipmap densities contain valid non-empty PNG launcher icons', () {
      for (final entry in densities.entries) {
        final d = entry.key;
        final iconFile = File('android/app/src/main/res/mipmap-$d/ic_launcher.png');
        final roundIconFile = File('android/app/src/main/res/mipmap-$d/ic_launcher_round.png');

        expect(iconFile.existsSync(), isTrue, reason: 'mipmap-$d/ic_launcher.png must exist');
        expect(iconFile.lengthSync(), greaterThan(100), reason: 'mipmap-$d icon must be non-empty');

        expect(roundIconFile.existsSync(), isTrue, reason: 'mipmap-$d/ic_launcher_round.png must exist');
        expect(roundIconFile.lengthSync(), greaterThan(100), reason: 'mipmap-$d round icon must be non-empty');
      }
    });

    test('Adaptive icon XML definitions exist for API 26+ devices', () {
      final adaptiveIcon = File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml');
      final adaptiveRoundIcon = File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml');
      final bgVector = File('android/app/src/main/res/drawable/ic_launcher_background.xml');
      final fgDrawable = File('android/app/src/main/res/drawable/ic_launcher_foreground.png');

      expect(adaptiveIcon.existsSync(), isTrue);
      expect(adaptiveRoundIcon.existsSync(), isTrue);
      expect(bgVector.existsSync(), isTrue);
      expect(fgDrawable.existsSync(), isTrue);

      final content = adaptiveIcon.readAsStringSync();
      expect(content, contains('@drawable/ic_launcher_background'));
      expect(content, contains('@drawable/ic_launcher_foreground'));
    });
  });

  group('Phase 7 Task 2: Splash Screen & Zero-Glitch Transition Verification', () {
    test('Native splash drawables and colors exist for both light and dark mode', () {
      final launchBg = File('android/app/src/main/res/drawable/launch_background.xml');
      final launchBgV21 = File('android/app/src/main/res/drawable-v21/launch_background.xml');
      final splashLogo = File('android/app/src/main/res/drawable/splash_logo.xml');
      final lightColors = File('android/app/src/main/res/values/colors.xml');
      final darkColors = File('android/app/src/main/res/values-night/colors.xml');

      expect(launchBg.existsSync(), isTrue);
      expect(launchBgV21.existsSync(), isTrue);
      expect(splashLogo.existsSync(), isTrue);
      expect(lightColors.existsSync(), isTrue);
      expect(darkColors.existsSync(), isTrue);

      final lightXml = lightColors.readAsStringSync();
      expect(lightXml, contains('#F8F9FA')); // Canvas matching Flutter scaffold

      final darkXml = darkColors.readAsStringSync();
      expect(darkXml, contains('#121212')); // Dark surface matching Flutter dark mode
    });
  });

  group('Phase 7 Task 3: Application Metadata & Android Manifest', () {
    test('AndroidManifest references string app_name, standard icon, and round icon', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml');
      expect(manifest.existsSync(), isTrue);
      final content = manifest.readAsStringSync();

      expect(content, contains('android:label="@string/app_name"'));
      expect(content, contains('android:icon="@mipmap/ic_launcher"'));
      expect(content, contains('android:roundIcon="@mipmap/ic_launcher_round"'));
    });

    test('String resources exist for default and Amharic locales', () {
      final stringsDefault = File('android/app/src/main/res/values/strings.xml');
      final stringsAm = File('android/app/src/main/res/values-am/strings.xml');

      expect(stringsDefault.existsSync(), isTrue);
      expect(stringsAm.existsSync(), isTrue);

      expect(stringsDefault.readAsStringSync(), contains('Ethio AAC'));
      expect(stringsAm.readAsStringSync(), contains('Ethio AAC'));
    });

    test('Gradle and pubspec metadata preserve package ID without unnecessary changes', () {
      final gradle = File('android/app/build.gradle.kts');
      expect(gradle.existsSync(), isTrue);
      final gradleContent = gradle.readAsStringSync();
      expect(gradleContent, contains('applicationId = "et.aac.ethiopian_aac"'));

      final pubspec = File('pubspec.yaml');
      final pubspecContent = pubspec.readAsStringSync();
      expect(pubspecContent, contains('name: ethiopian_aac'));
      expect(pubspecContent, matches(RegExp(r'version: \d+\.\d+\.\d+\+\d+')));
    });
  });

  group('Phase 7 Task 4: Cold Start & Device Form Factor Verification', () {
    testWidgets('Cold start initializes seamlessly without error', (tester) async {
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
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(CommunicatorScreen), findsOneWidget);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });

    testWidgets('Low-resolution simulated phone (320 x 480 mdpi): renders without overflow', (tester) async {
      tester.view.physicalSize = const Size(320.0, 480.0);
      tester.view.devicePixelRatio = 1.0;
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
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(CommunicatorScreen), findsOneWidget);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });

    testWidgets('High-resolution tablet (2560 x 1600): renders without overflow', (tester) async {
      tester.view.physicalSize = const Size(2560.0, 1600.0);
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
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(CommunicatorScreen), findsOneWidget);
      expect(find.byKey(const Key('fixed_bar_yes')), findsOneWidget);
    });
  });
}

