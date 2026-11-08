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

      final subcats = (category['subcategories'] as List<dynamic>? ?? [])
          .map((s) => (s as Map<String, dynamic>)['slug'] as String)
          .toSet();
      expect(subcats, contains('all'),
          reason: 'Category "$catSlug" must include an "all" subcategory');

      final items = category['items'] as List<dynamic>;
      expect(items, isNotEmpty,
          reason: 'Category $catSlug must contain at least one item');

      final slugs = <String>{};
      for (final it in items) {
        final item = it as Map<String, dynamic>;
        final slug = item['slug'] as String;
        final am = item['am'] as String;
        final subSlug = item['subcategory'] as String?;
        final wordType = item['word_type'] as String?;

        // Every item has a non-empty Amharic label
        expect(am.trim(), isNotEmpty,
            reason:
                'Item "$slug" in category "$catSlug" must have a non-empty Amharic label');

        // Every item belongs to a valid subcategory defined in its category
        expect(subSlug, isNotNull,
            reason: 'Item "$slug" in category "$catSlug" must have a subcategory');
        expect(subcats, contains(subSlug),
            reason:
                'Item "$slug" in category "$catSlug" has unknown subcategory "$subSlug"');

        // Every item has a valid word_type
        expect(wordType, isNotEmpty,
            reason: 'Item "$slug" in category "$catSlug" must have a word_type');

        // Every item has an existing symbol PNG file
        final symbolFile = File('assets/symbols/$slug.png');
        expect(symbolFile.existsSync(), isTrue,
            reason: 'Missing symbol file assets/symbols/$slug.png for "$slug"');
        expect(symbolFile.lengthSync(), greaterThan(500),
            reason: 'Corrupt or empty symbol file assets/symbols/$slug.png');

        // All item slugs are unique within each category
        expect(slugs.contains(slug), isFalse,
            reason:
                'Duplicate item slug "$slug" found in category "$catSlug"');
        slugs.add(slug);
      }
    }
  });
}

