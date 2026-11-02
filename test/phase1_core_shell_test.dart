import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';

void main() {
  final testCategories = [
    const Category(
      id: 1,
      slug: 'core',
      nameAm: 'መሰረታዊ',
      nameEn: 'Core',
      color: 0xFFEF6C00,
      sortOrder: 0,
    ),
    const Category(
      id: 2,
      slug: 'needs',
      nameAm: 'ፍላጎቶች',
      nameEn: 'Needs',
      color: 0xFF1E88E5,
      sortOrder: 1,
    ),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'እኔ', labelEn: 'I', ttsText: 'እኔ'),
    const Item(id: 2, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water', ttsText: 'ውሃ'),
    const Item(id: 3, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want', ttsText: 'እፈልጋለሁ'),
  ];

  Widget buildApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  group('Phase 1: Core Shell & Emergency Controls', () {
    testWidgets('1. Emergency button ("እርዳኝ!") triggers alarm dialog and speaks',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Find Emergency tile in the Response Panel
      final emergencyTile = find.widgetWithText(Semantics, 'እርዳኝ!, Help!');
      expect(emergencyTile, findsOneWidget);

      // Tap Emergency tile
      await tester.tap(emergencyTile);
      await tester.pumpAndSettle();

      // Verify item added to sentence bar
      final messageItems = container.read(messageProvider);
      expect(messageItems.any((it) => it.labelAm == 'እርዳኝ!'), isTrue);

      // Verify Emergency Alert dialog is presented
      expect(find.text('አስቸኳይ እርዳታ! (EMERGENCY)'), findsOneWidget);
      expect(find.text('እንደገና ተናገር (Repeat Alarm)'), findsOneWidget);
      expect(find.text('አቁም (Dismiss)'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.text('አቁም (Dismiss)'));
      await tester.pumpAndSettle();
      expect(find.text('አስቸኳይ እርዳታ! (EMERGENCY)'), findsNothing);
    });

    testWidgets('2. Pain shortcut ("አመመኝ") adds item and presents alert',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Find Pain tile
      final painTile = find.widgetWithText(Semantics, "አመመኝ, I'm in pain");
      expect(painTile, findsOneWidget);

      await tester.tap(painTile);
      await tester.pumpAndSettle();

      // Verify item added to message provider
      final messageItems = container.read(messageProvider);
      expect(messageItems.any((it) => it.labelAm == 'አመመኝ'), isTrue);

      // Verify SnackBar notice appears
      expect(find.text('የህመም ምልክት ተልኳል፡ "አመመኝ" (Pain alert recorded)'), findsOneWidget);
    });

    testWidgets('3. Sentence bar: compose, backspace, and clear operations',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Tap vocabulary tiles 'እኔ' and 'ውሃ'
      await tester.tap(find.widgetWithText(Semantics, 'እኔ, I'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(Semantics, 'ውሃ, Water'));
      await tester.pumpAndSettle();

      expect(container.read(messageProvider).length, 2);
      expect(container.read(messageProvider)[0].labelAm, 'እኔ');
      expect(container.read(messageProvider)[1].labelAm, 'ውሃ');

      // Tap backspace button (Delete last word)
      await tester.tap(find.byTooltip('የመጨረሻውን አጥፋ (Delete last word)'));
      await tester.pumpAndSettle();

      expect(container.read(messageProvider).length, 1);
      expect(container.read(messageProvider)[0].labelAm, 'እኔ');

      // Tap clear button (Empty sentence bar)
      await tester.tap(find.byTooltip('ሁሉንም አጽዳ (Clear all)'));
      await tester.pumpAndSettle();

      expect(container.read(messageProvider).isEmpty, isTrue);
    });

    testWidgets('4. Sidebar: category navigation and Back button ("ተመለስ")',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          itemsProvider(2).overrideWith((ref) => [
            const Item(id: 10, categoryId: 2, labelAm: 'ዳቦ', labelEn: 'Bread'),
          ]),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Initially on Home (መሰረታዊ)
      expect(find.text('መሰረታዊ'), findsWidgets);

      // Select category 2 (ፍላጎቶች)
      await tester.tap(find.widgetWithText(Semantics, 'ፍላጎቶች'));
      await tester.pumpAndSettle();

      // Verify category selected
      expect(container.read(selectedCategoryProvider), 2);

      // Verify Back button ("ተመለስ") is displayed at the top of the rail
      final backButton = find.widgetWithText(Semantics, 'ተመለስ, Back to home');
      expect(backButton, findsOneWidget);

      // Tap Back button
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Verify returned to Home category 1
      expect(container.read(selectedCategoryProvider), 1);
    });
  });
}
