import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';

void main() {
  group('Step 6: SQLite Data Model & Persistence Logic Tests', () {
    test('Category.fromMap maps SQLite columns accurately', () {
      final map = {
        'id': 1,
        'slug': 'core',
        'name_am': 'መሰረታዊ',
        'name_en': 'Core',
        'color': 0xFFEF6C00,
        'sort_order': 0,
      };

      final cat = Category.fromMap(map);
      expect(cat.id, equals(1));
      expect(cat.slug, equals('core'));
      expect(cat.nameAm, equals('መሰረታዊ'));
      expect(cat.nameEn, equals('Core'));
      expect(cat.color, equals(0xFFEF6C00));
      expect(cat.sortOrder, equals(0));
    });

    test('Item.fromMap maps seeded and custom SQLite rows accurately', () {
      final seedMap = {
        'id': 1,
        'category_id': 1,
        'label_am': 'አዎ',
        'label_en': 'Yes',
        'symbol_path': 'symbols/core.yes.png',
        'audio_path': 'audio/am/core.yes.mp3',
        'is_custom': 0,
      };

      final seedItem = Item.fromMap(seedMap);
      expect(seedItem.id, equals(1));
      expect(seedItem.categoryId, equals(1));
      expect(seedItem.labelAm, equals('አዎ'));
      expect(seedItem.labelEn, equals('Yes'));
      expect(seedItem.isCustom, isFalse);

      final customMap = {
        'id': 99,
        'category_id': 2,
        'label_am': 'ብጁ',
        'label_en': 'Custom',
        'symbol_path': '/data/user/0/custom.png',
        'audio_path': '/data/user/0/custom.m4a',
        'is_custom': 1,
      };

      final customItem = Item.fromMap(customMap);
      expect(customItem.id, equals(99));
      expect(customItem.isCustom, isTrue);
      expect(customItem.symbolPath, equals('/data/user/0/custom.png'));
    });

    test('AppSettings defaults and value parsing', () {
      const defaultSettings = AppSettings();
      expect(defaultSettings.gridColumns, equals(5));
      expect(defaultSettings.touchDelayMs, equals(0));
      expect(defaultSettings.clipGapMs, equals(80));
      expect(defaultSettings.highContrast, isFalse);
      expect(defaultSettings.textSize, equals(0));
      expect(defaultSettings.layoutMode, equals('advanced'));

      final customSettings = defaultSettings.copyWith(
        gridColumns: 6,
        highContrast: true,
        textSize: 2,
        clipGapMs: 150,
        touchDelayMs: 200,
        layoutMode: 'basic',
      );

      expect(customSettings.gridColumns, equals(6));
      expect(customSettings.highContrast, isTrue);
      expect(customSettings.textSize, equals(2));
      expect(customSettings.clipGapMs, equals(150));
      expect(customSettings.touchDelayMs, equals(200));
      expect(customSettings.layoutMode, equals('basic'));
    });
  });
}

