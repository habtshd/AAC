import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';

void main() {
  final testCategories = [
    const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0, icon: 'home'),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes', position: 0),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No', position: 1),
  ];

  Widget buildBoard(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  Widget buildSettings(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SettingsSheetContent(),
        ),
      ),
    );
  }

  group('Phase 5: Settings, Edit Mode, Caregiver PIN, and Accessibility', () {
    testWidgets('1. Settings controls: high contrast, text size, and layout mode update state and persist',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(const AppSettings()),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildSettings(container));
      await tester.pumpAndSettle();

      // Toggle High Contrast
      final highContrastSwitch = find.widgetWithText(SwitchListTile, 'High contrast mode');
      expect(highContrastSwitch, findsOneWidget);
      await tester.tap(highContrastSwitch);
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).highContrast, isTrue);
      expect(await repo.getSetting('high_contrast'), 'true');

      // Change Text size to Extra Large (index 2)
      await tester.tap(find.text('Extra Large'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).textSize, 2);
      expect(await repo.getSetting('text_size'), '2');

      // Toggle Layout Mode to Basic
      await tester.tap(find.text('መሠረታዊ (Basic)'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).layoutMode, 'basic');
      expect(await repo.getSetting('layout_mode'), 'basic');
    });

    testWidgets('2. Caregiver PIN protects Edit Mode toggle', (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(const AppSettings()),
          editPinProvider.overrideWith((ref) => '4321'),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildSettings(container));
      await tester.pumpAndSettle();

      // Tap Edit Mode switch
      final editModeSwitch = find.widgetWithText(SwitchListTile, 'የማስተካከያ ሁኔታ (Edit Mode)');
      expect(editModeSwitch, findsOneWidget);
      await tester.tap(editModeSwitch);
      await tester.pumpAndSettle();

      // Enter Caregiver PIN dialog opens
      expect(find.text('Enter Caregiver PIN'), findsOneWidget);

      // Enter incorrect PIN
      await tester.enterText(find.byType(TextField), '0000');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Edit Mode must remain off
      expect(container.read(editModeProvider), isFalse);
      expect(find.text('Wrong PIN. Board remains locked.'), findsOneWidget);

      // Tap again and enter correct PIN '4321'
      await tester.tap(editModeSwitch);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '4321');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Edit Mode is now ON
      expect(container.read(editModeProvider), isTrue);
    });

    testWidgets('3. In Edit Mode, DragTarget and LongPressDraggable enable tile repositioning',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(const AppSettings(editMode: true)),
          editModeProvider.overrideWith((ref) => true),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoard(container));
      await tester.pumpAndSettle();

      // Edit Mode is active: Add word FAB and LongPressDraggable are present
      expect(find.text('አዲስ ቃል ጨምር (Add word)'), findsOneWidget);
      expect(find.byType(LongPressDraggable<int>), findsWidgets);

      // Drag tile 1 ('አዎ') onto tile 2 ('አይ')
      final firstTile = find.byKey(const ValueKey(1));
      final secondTile = find.byKey(const ValueKey(2));

      final gesture = await tester.startGesture(tester.getCenter(firstTile));
      await tester.pump(const Duration(milliseconds: 600)); // trigger long press
      await gesture.moveTo(tester.getCenter(secondTile));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      // User layouts should be persisted
      final layouts = await repo.getUserLayouts();
      expect(layouts.isNotEmpty, isTrue);
    });

    testWidgets('4. Lifecycle pause auto-locks Edit Mode', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(const AppSettings(editMode: true)),
          editModeProvider.overrideWith((ref) => true),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoard(container));
      await tester.pumpAndSettle();

      expect(container.read(editModeProvider), isTrue);

      // Simulate app pausing (e.g. user pressed home or switched apps)
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();

      // Edit Mode must automatically lock back to false
      expect(container.read(editModeProvider), isFalse);
    });

    testWidgets('5. Hold-to-select touch delay prevents accidental taps', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(touchDelayMs: 300),
          ),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoard(container));
      await tester.pumpAndSettle();

      // Quick tap (< 300ms) on 'አዎ'
      final tile = find.byKey(const ValueKey(1));
      final gesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.up();
      await tester.pumpAndSettle();

      // Word must NOT be added because tap was shorter than 300ms
      expect(container.read(messageProvider).isEmpty, isTrue);

      // Hold down for >= 300ms
      final holdGesture = await tester.startGesture(tester.getCenter(tile));
      await tester.pump(const Duration(milliseconds: 350));
      await holdGesture.up();
      await tester.pumpAndSettle();

      // Word is now successfully added
      expect(container.read(messageProvider).any((it) => it.labelAm == 'አዎ'), isTrue);
    });
  });
}
