import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/settings_screen.dart';

void main() {
  final testCategories = [
    const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0, icon: 'home'),
    const Category(id: 2, slug: 'feelings', nameAm: 'ስሜቶች', nameEn: 'Feelings', color: 0xFF43A047, sortOrder: 1, icon: 'sentiment_satisfied'),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes', position: 0),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No', position: 1),
  ];

  Widget buildSettings(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: SettingsScreen(),
      ),
    );
  }

  group('Phase 6: Custom Words, Audio/Image Assets, Backup/Export, and Kiosk Mode', () {
    test('1. Repository handles custom item creation, update, and deletion', () async {
      final repo = InMemoryRepository(testCategories, [], List.from(testItems));

      // Add a custom item in category 1
      final newId = await repo.addCustomItem(
        categoryId: 1,
        labelAm: 'ቴዲ (ድመት)',
        labelEn: 'Teddy (Cat)',
        symbolPath: '/data/user/0/com.example/files/cat.png',
        audioPath: '/data/user/0/com.example/files/teddy.aac',
        wordType: 'noun',
      );
      expect(newId, isPositive);

      // Verify item exists
      var items = await repo.items(1);
      final customItem = items.firstWhere((it) => it.id == newId);
      expect(customItem.labelAm, 'ቴዲ (ድመት)');
      expect(customItem.isCustom, isTrue);
      expect(customItem.symbolPath, '/data/user/0/com.example/files/cat.png');

      // Update custom item
      await repo.updateCustomItem(newId, 'ቴዲ (የቤት ድመት)', 'Teddy (Pet Cat)');
      items = await repo.items(1);
      final updated = items.firstWhere((it) => it.id == newId);
      expect(updated.labelAm, 'ቴዲ (የቤት ድመት)');
      expect(updated.labelEn, 'Teddy (Pet Cat)');

      // Delete custom item
      await repo.deleteCustomItem(newId);
      items = await repo.items(1);
      expect(items.any((it) => it.id == newId), isFalse);
    });

    test('2. Backup Export captures custom words, user layouts, and saved sentences', () async {
      final repo = InMemoryRepository(testCategories, [], List.from(testItems));

      // Setup state: add custom item, layout, and saved sentence
      final customId = await repo.addCustomItem(
        categoryId: 2,
        labelAm: 'ደስተኛ ነኝ',
        labelEn: 'I am happy',
      );
      await repo.saveUserLayout(customId, 5);
      await repo.saveSentence([1, customId], 'አዎ ደስተኛ ነኝ');
      await repo.saveSetting('high_contrast', 'true');

      // Export backup
      final backup = await repo.exportBackup();

      expect(backup['version'], 1);
      expect(backup['custom_items'], isNotEmpty);
      final exportedItem = (backup['custom_items'] as List).first as Map;
      expect(exportedItem['label_am'], 'ደስተኛ ነኝ');

      final exportedLayouts = backup['user_layouts'] as Map;
      expect(exportedLayouts[customId.toString()], 5);

      final exportedSentences = backup['saved_sentences'] as List;
      expect(exportedSentences.isNotEmpty, isTrue);

      final exportedSettings = backup['settings'] as Map;
      expect(exportedSettings['high_contrast'], 'true');
    });

    test('3. Backup Import restores custom words, layouts, and settings', () async {
      final repo = InMemoryRepository(testCategories, [], List.from(testItems));

      final backupData = {
        'version': 1,
        'custom_items': [
          {
            'category_id': 1,
            'label_am': 'አሻንጉሊት',
            'label_en': 'Toy',
            'symbol_path': null,
            'audio_path': null,
            'word_type': 'noun',
            'position': 10,
          }
        ],
        'user_layouts': {
          '1': 3,
        },
        'saved_sentences': [
          {
            'tile_ids': jsonEncode([1, 2]),
            'sentence_text': 'አዎ አይ',
            'created_at': 1700000000,
          }
        ],
        'settings': {
          'high_contrast': 'true',
          'touch_delay_ms': '400',
        }
      };

      await repo.importBackup(backupData);

      // Verify custom item restored
      final items = await repo.items(1);
      expect(items.any((it) => it.labelAm == 'አሻንጉሊት' && it.isCustom), isTrue);

      // Verify user layouts restored
      final layouts = await repo.getUserLayouts();
      expect(layouts[1], 3);

      // Verify saved sentences restored
      final sentences = await repo.getSavedSentences();
      expect(sentences.any((s) => s.sentenceText == 'አዎ አይ'), isTrue);

      // Verify settings restored
      final settings = await repo.loadSettings();
      expect(settings.highContrast, isTrue);
      expect(settings.touchDelayMs, 400);
    });

    testWidgets('4. Settings screen surfaces Backup Export, Import, and Kiosk Mode dialogs',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], List.from(testItems));
      await repo.addCustomItem(categoryId: 1, labelAm: 'ብጁ ቃል');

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

      // Scroll to Backup section
      final backupSectionHeader = find.text('የውሂብ ጥበቃና መቆለፊያ (Backup & Kiosk)');
      await tester.scrollUntilVisible(backupSectionHeader, 200);
      expect(backupSectionHeader, findsOneWidget);

      // Tap Backup / Export
      final exportTile = find.text('ውሂብ አስቀምጥ/ላክ (Backup / Export)');
      expect(exportTile, findsOneWidget);
      await tester.ensureVisible(exportTile);
      await tester.pumpAndSettle();
      await tester.tap(exportTile);
      await tester.pumpAndSettle();

      // Export Dialog opens with JSON and Copy button
      expect(find.text('ውሂብ አስቀምጥ/ላክ (Backup Data)'), findsOneWidget);
      expect(find.text('ወደ ቅንጥብ ሰሌዳ ቅዳ (Copy)'), findsOneWidget);

      // Close dialog
      await tester.tap(find.text('ዝጋ (Close)'));
      await tester.pumpAndSettle();

      // Tap Kiosk / App Pinning guide
      final kioskTile = find.text('መተግበሪያውን ቆልፍ (Kiosk / App Pinning)');
      expect(kioskTile, findsOneWidget);
      await tester.ensureVisible(kioskTile);
      await tester.pumpAndSettle();
      await tester.tap(kioskTile);
      await tester.pumpAndSettle();

      // Kiosk Guide opens with clear steps
      expect(find.descendant(of: find.byType(AlertDialog), matching: find.text('መተግበሪያውን ቆልፍ (Kiosk / App Pinning)')), findsOneWidget);
      expect(find.text('የአንድሮይድ ቅንብሮች ይክፈቱ (Settings -> Security -> App Pinning)'), findsOneWidget);
      expect(find.text('ተረድቻለሁ (Understood)'), findsOneWidget);

      // Dismiss dialog
      await tester.tap(find.text('ተረድቻለሁ (Understood)'));
      await tester.pumpAndSettle();
    });
  });
}
