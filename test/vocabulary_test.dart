import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assets/seed/vocabulary.json has valid labels and unique slugs', () {
    final file = File('assets/seed/vocabulary.json');
    expect(file.existsSync(), isTrue,
        reason: 'assets/seed/vocabulary.json must exist');

    final jsonContent = file.readAsStringSync();
    final data = jsonDecode(jsonContent) as Map<String, dynamic>;

    expect(data['version'], isA<int>());
    final categories = data['categories'] as List<dynamic>;
    expect(categories, isNotEmpty, reason: 'Categories list must not be empty');

    for (final cat in categories) {
      final category = cat as Map<String, dynamic>;
      final catSlug = category['slug'] as String;
      expect(catSlug, isNotEmpty, reason: 'Category slug must not be empty');
      expect(category['name_am'], isNotEmpty,
          reason: 'Category name_am must not be empty');

      final items = category['items'] as List<dynamic>;
      expect(items, isNotEmpty,
          reason: 'Category $catSlug must contain at least one item');

      final slugs = <String>{};
      for (final it in items) {
        final item = it as Map<String, dynamic>;
        final slug = item['slug'] as String;
        final am = item['am'] as String;

        // Every item has a non-empty Amharic label
        expect(am.trim(), isNotEmpty,
            reason:
                'Item "$slug" in category "$catSlug" must have a non-empty Amharic label');

        // All item slugs are unique within each category
        expect(slugs.contains(slug), isFalse,
            reason:
                'Duplicate item slug "$slug" found in category "$catSlug"');
        slugs.add(slug);
      }
    }
  });
}

