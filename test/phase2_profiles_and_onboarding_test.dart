import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/onboarding_screen.dart';

void main() {
  final testCategories = [
    const Category(
      id: 1,
      slug: 'home',
      nameAm: 'መነሻ ገጽ',
      nameEn: 'Home',
      color: 0xFFEF6C00,
      sortOrder: 0,
    ),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes'),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No'),
  ];

  Widget buildApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const AacApp(),
    );
  }

  // The app no longer opens this screen itself, so it is shown directly.
  Widget buildOnboarding(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: OnboardingScreen()),
    );
  }

  group('Phase 2: Onboarding, Profiles, and Presets', () {
    testWidgets('1. App opens CommunicatorScreen directly, without onboarding',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: false),
          ),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(CommunicatorScreen), findsOneWidget);
    });

    testWidgets('2. Always-visible Skip button finishes onboarding immediately',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: false),
          ),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildOnboarding(container));
      await tester.pumpAndSettle();

      // Tap skip button
      await tester.tap(find.text('ተሻገር: አጠቃላይ ሰሌዳ ተጠቀም (Skip)'));
      await tester.pumpAndSettle();

      // Verify onboarding completed
      expect(container.read(settingsProvider).hasCompletedOnboarding, isTrue);
      expect(container.read(settingsProvider).activeProfile, 'general');
    });

    testWidgets('3. Step-by-step Onboarding flow selects Child profile and completes',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: false),
          ),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildOnboarding(container));
      await tester.pumpAndSettle();

      // Step 1: Select Child (ልጅ) preset
      await tester.tap(find.text('ልጅ (Child)'));
      await tester.pumpAndSettle();

      // Tap Next to go to Step 2 (Accessibility - no Communication Level step)
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.text('ደረጃ 2፡ የማሳያና የንክኪ ተደራሽነት'), findsOneWidget);

      // Tap Next to go to Step 3 (Review)
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.text('ደረጃ 3፡ ዝግጁ ነው!'), findsOneWidget);

      // Finish Onboarding
      await tester.tap(find.text('ጀምር (Start Communicating)'));
      await tester.pumpAndSettle();

      // Verify Child preset applied
      final currentSettings = container.read(settingsProvider);
      expect(currentSettings.hasCompletedOnboarding, isTrue);
      expect(currentSettings.activeProfile, 'child');
      expect(currentSettings.textSize, 1);
    });

    test('4. Profile Switcher updates profile defaults and persists',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: true, activeProfile: 'general'),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(settingsProvider).activeProfile, 'general');

      await container.read(settingsProvider.notifier).setActiveProfile('older_adult');

      final s = container.read(settingsProvider);
      expect(s.activeProfile, 'older_adult');
      expect(s.textSize, 2); // Extra large
      expect(s.layoutMode, 'basic');
    });

    testWidgets('5. Caregiver PIN protects Caregiver Edit Mode when PIN is active',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: true, activeProfile: 'general'),
          ),
          editPinProvider.overrideWith((ref) => '1234'),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: CommunicatorScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final settingsBtn = find.byKey(const Key('communicator_settings_button'));
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();

      // PIN dialog must appear when opening Settings with active PIN
      expect(find.byKey(const Key('communicator_pin_field')), findsOneWidget);

      // Enter wrong PIN '9999'
      await tester.enterText(
        find.byKey(const Key('communicator_pin_field')),
        '9999',
      );
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await tester.pumpAndSettle();

      // Settings screen must remain blocked
      expect(find.byType(CommunicatorSettingsScreen), findsNothing);

      // Tap Settings again and enter correct PIN '1234'
      await tester.tap(settingsBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('communicator_pin_field')),
        '1234',
      );
      await tester.tap(find.byKey(const Key('communicator_pin_ok')));
      await tester.pumpAndSettle();

      expect(find.byType(CommunicatorSettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('settings_edit_mode_switch')), findsNothing);
    });
  });
}
