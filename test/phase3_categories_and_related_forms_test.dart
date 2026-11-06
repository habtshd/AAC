import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';

void main() {
  final mockCategories = [
    const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0, icon: 'home'),
    const Category(id: 2, slug: 'feelings', nameAm: 'ስሜቶች', nameEn: 'Feelings', color: 0xFF43A047, sortOrder: 1, icon: 'sentiment_satisfied_alt'),
    const Category(id: 3, slug: 'food', nameAm: 'ምግብ/መጠጥ', nameEn: 'Food/Drink', color: 0xFF1976D2, sortOrder: 2, icon: 'restaurant'),
    const Category(id: 4, slug: 'objects', nameAm: 'እቃዎች', nameEn: 'Objects', color: 0xFFE91E63, sortOrder: 3, icon: 'inventory_2'),
    const Category(id: 5, slug: 'people', nameAm: 'ቤተሰብ/ሰዎች', nameEn: 'Family/People', color: 0xFF7CB342, sortOrder: 4, icon: 'people'),
    const Category(id: 6, slug: 'greetings', nameAm: 'ሰላምታ', nameEn: 'Greetings', color: 0xFF78909C, sortOrder: 5, icon: 'waving_hand'),
    const Category(id: 7, slug: 'places', nameAm: 'ቦታዎች', nameEn: 'Places', color: 0xFF7B1FA2, sortOrder: 6, icon: 'place'),
    const Category(id: 8, slug: 'actions', nameAm: 'እንቅስቃሴዎች', nameEn: 'Actions', color: 0xFFE65100, sortOrder: 7, icon: 'directions_run'),
    const Category(id: 9, slug: 'body', nameAm: 'የሰውነት ክፍሎች', nameEn: 'Body & Health', color: 0xFFD84315, sortOrder: 8, icon: 'accessibility_new'),
    const Category(id: 10, slug: 'animals', nameAm: 'እንስሳት', nameEn: 'Animals', color: 0xFFF57F17, sortOrder: 9, icon: 'pets'),
  ];

  final mockFoodSubcategories = [
    const Subcategory(id: 9, categoryId: 3, slug: 'all', nameAm: 'ሁሉንም', nameEn: 'All', sortOrder: 0),
    const Subcategory(id: 10, categoryId: 3, slug: 'meals', nameAm: 'ምግቦች', nameEn: 'Meals', sortOrder: 1),
    const Subcategory(id: 11, categoryId: 3, slug: 'drinks', nameAm: 'መጠጦች', nameEn: 'Drinks', sortOrder: 2),
  ];

  final mockHomeItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes', isQuickAccess: true, wordType: 'core'),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No', isQuickAccess: true, wordType: 'core'),
    const Item(
      id: 3,
      categoryId: 1,
      labelAm: 'እፈልጋለሁ',
      labelEn: 'I want',
      wordType: 'verb',
      hasRelated: true,
      relatedJson: '[{"am":"እፈልጋለሁ","en":"I want"},{"am":"ትፈልጋለህ","en":"You want (m)"},{"am":"ትፈልጊያለሽ","en":"You want (f)"},{"am":"ይፈልጋል","en":"He wants"}]',
    ),
  ];

  final mockFoodItems = [
    const Item(id: 30, categoryId: 3, subcategoryId: 10, labelAm: 'እንጀራ', labelEn: 'Injera', wordType: 'food'),
    const Item(id: 31, categoryId: 3, subcategoryId: 11, labelAm: 'ውሃ', labelEn: 'Water', wordType: 'food'),
  ];

  final mockFeelingsItems = [
    const Item(id: 20, categoryId: 2, labelAm: 'ደስ አለኝ', labelEn: 'Happy', wordType: 'feeling'),
    const Item(id: 21, categoryId: 2, labelAm: 'አዘንኩ', labelEn: 'Sad', wordType: 'feeling'),
  ];

  Widget buildApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  group('Phase 3: All Categories, Related Forms (+), and Response Panel', () {
    testWidgets('1. All 6 categories render in sidebar rail', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(mockCategories, [], mockHomeItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
          quickAccessItemsProvider.overrideWith((ref) => [mockHomeItems.first]),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      expect(find.text('መነሻ ገጽ'), findsOneWidget);
      expect(find.text('ስሜቶች'), findsOneWidget);
      expect(find.text('ምግብ/መጠጥ'), findsOneWidget);
      expect(find.text('እቃዎች'), findsOneWidget);
      expect(find.text('ቤተሰብ/ሰዎች'), findsOneWidget);
      expect(find.text('ሰላምታ'), findsOneWidget);
    });

    testWidgets('2. Subcategory dropdown menu filters items dynamically inside categories',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(mockCategories, mockFoodSubcategories, mockFoodItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => mockCategories),
          selectedCategoryProvider.overrideWith((ref) => 3), // Select Food/Drink
          subcategoriesProvider(3).overrideWith((ref) => mockFoodSubcategories),
          itemsProvider(3).overrideWith((ref) => mockFoodItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Food category is selected and has subcategories; open the subcategories dropdown menu
      expect(find.byIcon(Icons.arrow_drop_down), findsWidgets);
      await tester.tap(find.byIcon(Icons.arrow_drop_down).first);
      await tester.pumpAndSettle();

      // Check subcategories exist inside dropdown menu
      expect(find.text('ሁሉንም'), findsOneWidget);
      expect(find.text('ምግቦች'), findsOneWidget);
      expect(find.text('መጠጦች'), findsOneWidget);

      // Tap 'መጠጦች' (Drinks) subcategory
      await tester.tap(find.text('መጠጦች'));
      await tester.pumpAndSettle();

      expect(container.read(selectedSubcategoryProvider), 11);
    });

    testWidgets('3. Expandable "+" badge opens related forms dialog and inserts inflection',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(mockCategories, [], mockHomeItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Find verb tile 'እፈልጋለሁ'
      expect(find.text('እፈልጋለሁ'), findsOneWidget);

      // Find "+" badge container on verb tile
      final plusBadge = find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            w.child is Icon &&
            (w.child as Icon).icon == Icons.add,
      );
      expect(plusBadge, findsOneWidget);

      // Tap "+" badge
      await tester.tap(plusBadge);
      await tester.pumpAndSettle();

      // Verify related forms dialog opens with inflections
      expect(find.text('ተዛማጅ ቅርጾች (እፈልጋለሁ)'), findsOneWidget);
      expect(find.text('ትፈልጋለህ'), findsOneWidget);
      expect(find.text('ትፈልጊያለሽ'), findsOneWidget);
      expect(find.text('ይፈልጋል'), findsOneWidget);

      // Tap inflected form 'ይፈልጋል' (He wants)
      await tester.tap(find.text('ይፈልጋል'));
      await tester.pumpAndSettle();

      // Dialog must be closed and inflected word must be in sentence bar
      expect(find.text('ተዛማጅ ቅርጾች (እፈልጋለሁ)'), findsNothing);
      final message = container.read(messageProvider);
      expect(message.length, 1);
      expect(message.first.labelAm, 'ይፈልጋል');
      expect(message.first.labelEn, 'He wants');
    });

    testWidgets('4. Long-pressing tile with related forms also triggers related forms dialog',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(mockCategories, [], mockHomeItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Long press on 'እፈልጋለሁ' tile
      await tester.longPress(find.text('እፈልጋለሁ'));
      await tester.pumpAndSettle();

      // Dialog opens
      expect(find.text('ተዛማጅ ቅርጾች (እፈልጋለሁ)'), findsOneWidget);

      // Tap close button
      await tester.tap(find.text('ተመለስ (Close)'));
      await tester.pumpAndSettle();
      expect(find.text('ተዛማጅ ቅርጾች (እፈልጋለሁ)'), findsNothing);
    });

    testWidgets('5. Switching category updates grid to category items', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(mockCategories, [], [
        ...mockHomeItems,
        ...mockFeelingsItems,
      ]);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
          itemsProvider(2).overrideWith((ref) => mockFeelingsItems),
          quickAccessItemsProvider.overrideWith((ref) => []),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Tap Feelings (ስሜቶች) category
      await tester.tap(find.text('ስሜቶች'));
      await tester.pumpAndSettle();

      // Verify category items render
      expect(find.text('ደስ አለኝ'), findsOneWidget);
      expect(find.text('አዘንኩ'), findsOneWidget);
    });
  });
}
