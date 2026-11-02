import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';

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
      slug: 'needs',
      nameAm: 'ፍላጎቶች',
      nameEn: 'Needs',
      color: 0xFF1E88E5,
      sortOrder: 1,
      icon: 'needs',
    ),
  ];

  final testItems = List.generate(
    15,
    (i) => Item(
      id: i + 1,
      categoryId: 1,
      slug: 'core.item_$i',
      labelAm: 'ቃል_$i',
      labelEn: 'Word $i',
      position: i,
    ),
  );

  group('1. Unit Tests — calculateResponsiveColumns()', () {
    test('Advanced Mode matches responsive target table exactly', () {
      // Below 400 px -> 2 columns
      expect(calculateResponsiveColumns(availableWidth: 320, isAdvanced: true), equals(2));
      expect(calculateResponsiveColumns(availableWidth: 380, isAdvanced: true), equals(2));
      expect(calculateResponsiveColumns(availableWidth: 399, isAdvanced: true), equals(2));

      // 400–599 px -> 3 columns
      expect(calculateResponsiveColumns(availableWidth: 400, isAdvanced: true), equals(3));
      expect(calculateResponsiveColumns(availableWidth: 480, isAdvanced: true), equals(3));
      expect(calculateResponsiveColumns(availableWidth: 599, isAdvanced: true), equals(3));

      // 600–799 px -> 4 columns
      expect(calculateResponsiveColumns(availableWidth: 600, isAdvanced: true), equals(4));
      expect(calculateResponsiveColumns(availableWidth: 700, isAdvanced: true), equals(4));
      expect(calculateResponsiveColumns(availableWidth: 799, isAdvanced: true), equals(4));

      // 800–1099 px -> 5 columns (Target tablet default!)
      expect(calculateResponsiveColumns(availableWidth: 800, isAdvanced: true), equals(5));
      expect(calculateResponsiveColumns(availableWidth: 950, isAdvanced: true), equals(5));
      expect(calculateResponsiveColumns(availableWidth: 1099, isAdvanced: true), equals(5));

      // 1100–1399 px -> 6 columns
      expect(calculateResponsiveColumns(availableWidth: 1100, isAdvanced: true), equals(6));
      expect(calculateResponsiveColumns(availableWidth: 1250, isAdvanced: true), equals(6));
      expect(calculateResponsiveColumns(availableWidth: 1399, isAdvanced: true), equals(6));

      // 1400 px and above -> 7 or more columns
      expect(calculateResponsiveColumns(availableWidth: 1400, isAdvanced: true), greaterThanOrEqualTo(7));
      expect(calculateResponsiveColumns(availableWidth: 1600, isAdvanced: true), greaterThanOrEqualTo(8));
      expect(calculateResponsiveColumns(availableWidth: 1920, isAdvanced: true), greaterThanOrEqualTo(10));
    });

    test('Basic Mode provides fewer columns for larger, less dense tiles', () {
      // Below 450 px -> 2 columns
      expect(calculateResponsiveColumns(availableWidth: 360, isAdvanced: false), equals(2));
      // 450–749 px -> 3 columns
      expect(calculateResponsiveColumns(availableWidth: 500, isAdvanced: false), equals(3));
      expect(calculateResponsiveColumns(availableWidth: 700, isAdvanced: false), equals(3));
      // 750–1099 px -> 4 columns (Basic has 4 vs Advanced 5 on tablets)
      expect(calculateResponsiveColumns(availableWidth: 850, isAdvanced: false), equals(4));
      expect(calculateResponsiveColumns(availableWidth: 1000, isAdvanced: false), equals(4));
      // 1100–1399 px -> 5 columns
      expect(calculateResponsiveColumns(availableWidth: 1200, isAdvanced: false), equals(5));
      // 1400+ px -> 6 columns
      expect(calculateResponsiveColumns(availableWidth: 1500, isAdvanced: false), greaterThanOrEqualTo(6));
    });
  });

  group('2. Simulated Device Responsive Tests', () {
    Widget buildBoardApp({
      required ProviderContainer container,
    }) {
      return UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: BoardScreen(),
        ),
      );
    }

    testWidgets('Small Android phone Portrait (360 x 640 dp): 2 columns, zero overflow', (tester) async {
      tester.view.physicalSize = const Size(360 * 2.0, 640 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Grid is rendered
      final gridFinder = find.byType(GridView);
      expect(gridFinder, findsOneWidget);

      final grid = tester.widget<GridView>(gridFinder);
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, equals(2));
      expect(find.text('ቃል_0'), findsOneWidget);
    });

    testWidgets('Large Android phone Portrait (412 x 915 dp): 3 columns, zero overflow', (tester) async {
      tester.view.physicalSize = const Size(412 * 2.0, 915 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, equals(3));
    });

    testWidgets('10-inch Tablet Landscape (1280 x 800 dp): 5 columns in Advanced Mode', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // On 1280 px screen in landscape:
      // Sidebar = 168 px, response panel = 105 px.
      // Grid available width = 1280 - 273 = 1007 px.
      // 1007 px is within 800–1099 px -> 5 columns!
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, equals(5));
      expect(find.text('ቃል_0'), findsOneWidget);
    });

    testWidgets('8-inch Tablet Portrait (800 x 1280 dp): accounts for sidebar (527 px grid width -> 3 cols)', (tester) async {
      tester.view.physicalSize = const Size(800 * 2.0, 1280 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // On 800 px screen width with dual-pane landscape active:
      // Sidebar (168 px) + Response panel (105 px) leave 527 px available grid width.
      // 527 px correctly falls into the 400–599 px target range -> exactly 3 columns!
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, equals(3));
    });

    testWidgets('Basic Mode at 10-inch Tablet Landscape: displays 4 columns with larger tiles', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(layoutMode: 'basic', gridColumns: 3),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate = grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, equals(4));
    });

    testWidgets('Tapping tile adds it to message bar and builds communication sentence', (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(InMemoryRepository(testCategories, [], testItems)),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildBoardApp(container: container));
      await tester.pumpAndSettle();

      // Tap on first vocabulary tile
      await tester.tap(find.text('ቃል_0'));
      await tester.pumpAndSettle();

      // Check message bar received the item
      final message = container.read(messageProvider);
      expect(message.length, equals(1));
      expect(message.first.labelAm, equals('ቃል_0'));
    });
  });
}
