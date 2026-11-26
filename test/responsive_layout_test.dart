import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';

void main() {
  final testCategories = [
    const Category(id: 1, slug: 'core', nameAm: 'መሰረታዊ', nameEn: 'Core', color: 0xFFEF6C00, sortOrder: 0),
    const Category(id: 2, slug: 'needs', nameAm: 'ፍላጎቶች', nameEn: 'Needs', color: 0xFF1E88E5, sortOrder: 1),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes'),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No'),
    const Item(id: 3, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want'),
  ];

  Widget buildTestApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  group('Step 8: Responsive Layout Simulated Screen Tests', () {
    testWidgets('Small Android phone Portrait (320 x 640 dp): no overflow', (tester) async {
      tester.view.physicalSize = const Size(320 * 2.0, 640 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('app_header_logo')), findsOneWidget);
    });

    testWidgets('Android phone Landscape (640 x 360 dp): dual-pane layout', (tester) async {
      tester.view.physicalSize = const Size(640 * 2.0, 360 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(VerticalDivider), findsOneWidget);
    });

    testWidgets('Tablet Portrait (768 x 1024 dp): dual-pane layout', (tester) async {
      tester.view.physicalSize = const Size(768 * 2.0, 1024 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(VerticalDivider), findsOneWidget);
    });

    testWidgets('Tablet Landscape (1024 x 768 dp): dual-pane layout', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2.0, 768 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(VerticalDivider), findsOneWidget);
    });
  });
}
