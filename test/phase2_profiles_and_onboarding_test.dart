import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';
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

  group('Phase 2: Onboarding, Profiles, and Presets', () {
    testWidgets('1. App shows OnboardingScreen when hasCompletedOnboarding is false',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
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

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.byType(BoardScreen), findsNothing);
      expect(find.text('ደረጃ 1፡ ማን ይጠቀምበታል?'), findsOneWidget);
      expect(find.text('ተሻገር: አጠቃላይ ሰሌዳ ተጠቀም (Skip)'), findsOneWidget);
    });

    testWidgets('2. Always-visible Skip button finishes onboarding immediately',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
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

      // Tap skip button
      await tester.tap(find.text('ተሻገር: አጠቃላይ ሰሌዳ ተጠቀም (Skip)'));
      await tester.pumpAndSettle();

      // Verify onboarding completed and BoardScreen is now displayed
      expect(container.read(settingsProvider).hasCompletedOnboarding, isTrue);
      expect(container.read(settingsProvider).activeProfile, 'general');
      expect(find.byType(BoardScreen), findsOneWidget);
    });

    testWidgets('3. Step-by-step Onboarding flow selects Child profile and completes',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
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

      // Step 1: Select Child (ልጅ) preset
      await tester.tap(find.text('ልጅ (Child)'));
      await tester.pumpAndSettle();

      // Tap Next to go to Step 2
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.text('ደረጃ 2፡ የመግባቢያ ደረጃ'), findsOneWidget);

      // Tap Next to go to Step 3
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.text('ደረጃ 3፡ የማሳያና የንክኪ ተደራሽነት'), findsOneWidget);

      // Tap Next to go to Step 4
      await tester.tap(find.text('ቀጣይ (Next)'));
      await tester.pumpAndSettle();
      expect(find.text('ደረጃ 4፡ ዝግጁ ነው!'), findsOneWidget);

      // Finish Onboarding
      await tester.tap(find.text('ጀምር (Start Communicating)'));
      await tester.pumpAndSettle();

      // Verify Child preset applied
      final currentSettings = container.read(settingsProvider);
      expect(currentSettings.hasCompletedOnboarding, isTrue);
      expect(currentSettings.activeProfile, 'child');
      expect(currentSettings.layoutMode, 'basic');
      expect(currentSettings.textSize, 1);
      expect(find.byType(BoardScreen), findsOneWidget);
    });

    testWidgets('4. Profile Switcher in Settings switches profile and updates layout',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(hasCompletedOnboarding: true, activeProfile: 'general'),
          ),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsSheetContent(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify current profile is General
      expect(find.text('አጠቃላይ (General)'), findsOneWidget);

      // Tap switch profile button
      await tester.tap(find.text('ቀይር (Switch)'));
      await tester.pumpAndSettle();

      // Pick Older Adult preset
      expect(find.text('መገለጫ ይምረጡ (Select Profile)'), findsOneWidget);
      await tester.tap(find.text('አረጋዊ (Older Adult)'));
      await tester.pumpAndSettle();

      // Verify Older Adult settings applied
      final s = container.read(settingsProvider);
      expect(s.activeProfile, 'older_adult');
      expect(s.textSize, 2); // Extra large
      expect(s.layoutMode, 'basic');
    });

    testWidgets('5. Caregiver PIN protects profile switching when PIN is active',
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
            home: Scaffold(
              body: SettingsSheetContent(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Switch
      await tester.tap(find.text('ቀይር (Switch)'));
      await tester.pumpAndSettle();

      // PIN dialog must appear
      expect(find.text('Enter Caregiver PIN to change profile'), findsOneWidget);

      // Enter wrong PIN '9999'
      await tester.enterText(find.byType(TextField), '9999');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Profile must remain unchanged
      expect(container.read(settingsProvider).activeProfile, 'general');
      expect(find.text('Wrong PIN. Profile unchanged.'), findsOneWidget);

      // Tap Switch again and enter correct PIN '1234'
      await tester.tap(find.text('ቀይር (Switch)'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Now Profile picker dialog appears
      expect(find.text('መገለጫ ይምረጡ (Select Profile)'), findsOneWidget);
      await tester.tap(find.text('ልጅ (Child)'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).activeProfile, 'child');
    });
  });
}
