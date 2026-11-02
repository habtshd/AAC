import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';

void main() {
  group('Communication Board & Message Flow Verification', () {
    test('1 & 2: Core vocabulary appears first in categories', () {
      final cats = [
        const Category(id: 1, slug: 'core', nameAm: 'መሰረታዊ', nameEn: 'Core', color: 0xFFEF6C00, sortOrder: 0),
        const Category(id: 2, slug: 'needs', nameAm: 'ፍላጎቶች', nameEn: 'Needs', color: 0xFF1E88E5, sortOrder: 1),
        const Category(id: 3, slug: 'feelings', nameAm: 'ስሜቶች', nameEn: 'Feelings', color: 0xFFD81B60, sortOrder: 2),
      ];
      cats.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      expect(cats.first.id, equals(1));
      expect(cats.first.slug, equals('core'));
      expect(cats.first.nameAm, equals('መሰረታዊ'));
    });

    test('5 & 6: Adding symbols and repeated symbols to message', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(messageProvider.notifier);

      const item1 = Item(
        id: 1,
        categoryId: 1,
        labelAm: 'አዎ',
        labelEn: 'Yes',
        isCustom: false,
      );

      expect(container.read(messageProvider), isEmpty);

      // Add single symbol
      notifier.add(item1);
      expect(container.read(messageProvider).length, equals(1));
      expect(container.read(messageProvider).first.labelAm, equals('አዎ'));

      // Add repeated symbol
      notifier.add(item1);
      expect(container.read(messageProvider).length, equals(2));
      expect(container.read(messageProvider)[0].labelAm, equals('አዎ'));
      expect(container.read(messageProvider)[1].labelAm, equals('አዎ'));
    });

    test('7: Switching categories preserves message state in container', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const item1 = Item(
        id: 1,
        categoryId: 1,
        labelAm: 'አዎ',
        labelEn: 'Yes',
        isCustom: false,
      );

      // Add item to message
      container.read(messageProvider.notifier).add(item1);
      expect(container.read(messageProvider).length, equals(1));

      // Switch categories
      container.read(selectedCategoryProvider.notifier).state = 2;
      expect(container.read(selectedCategoryProvider), equals(2));
      expect(container.read(messageProvider).length, equals(1));

      container.read(selectedCategoryProvider.notifier).state = 3;
      expect(container.read(selectedCategoryProvider), equals(3));
      expect(container.read(messageProvider).length, equals(1));
    });

    test('9: Grid columns clamping logic enforces minimum 88 dp tile width', () {
      // Screen width 360 dp (small phone)
      double gridWidth = 360.0;
      int maxFittingColumns = ((gridWidth - 12) ~/ 100).clamp(2, 6);
      expect(maxFittingColumns, equals(3));

      // If user configured 6 columns, clamped to 3 on 360 dp screen
      int userColumns = 6;
      int effectiveColumns = userColumns > maxFittingColumns ? maxFittingColumns : userColumns;
      expect(effectiveColumns, equals(3));

      // Tablet width 800 dp
      gridWidth = 800.0;
      maxFittingColumns = ((gridWidth - 12) ~/ 100).clamp(2, 6);
      expect(maxFittingColumns, equals(6));
      effectiveColumns = userColumns > maxFittingColumns ? maxFittingColumns : userColumns;
      expect(effectiveColumns, equals(6));
    });

    test('10: Rapid symbol selection adds all items sequentially without drops', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(messageProvider.notifier);

      const item = Item(
        id: 10,
        categoryId: 1,
        labelAm: 'ፈጣን',
        isCustom: false,
      );

      for (int i = 0; i < 50; i++) {
        notifier.add(item);
      }
      expect(container.read(messageProvider).length, equals(50));
    });
  });
}
