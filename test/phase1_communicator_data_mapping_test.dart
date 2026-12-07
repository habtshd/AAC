import 'dart:convert';
import 'dart:io';

import 'package:ethiopian_aac/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Phase 1: vocabulary.json preserves all 306 seed items with grammar & category metadata', () async {
    final seedFile = File('assets/seed/vocabulary.json');
    expect(seedFile.existsSync(), isTrue);

    final raw = seedFile.readAsStringSync();
    expect(raw.contains('http://'), isFalse);
    expect(raw.contains('https://'), isFalse);

    final data = jsonDecode(raw) as Map<String, dynamic>;
    final categories = data['categories'] as List<dynamic>;
    expect(categories.length, 10);

    final repo = await InMemoryRepository.loadFromSeed();
    final allItems = await repo.allItems();
    expect(allItems.length, 306);

    const validArticles = {'', 'a', 'an', 'the'};
    const validTemplates = {
      'response',
      'request',
      'need',
      'action',
      'feeling',
      'pain',
      'place',
    };

    final countsByCommCat = <String, int>{};
    var teethPlural = false;
    var motherOverrideCount = 0;

    for (final c in categories) {
      final cat = c as Map<String, dynamic>;
      final catSlug = cat['slug'] as String;
      for (final i in cat['items'] as List<dynamic>) {
        final item = i as Map<String, dynamic>;
        final slug = item['slug'] as String;

        expect(item.containsKey('article'), isTrue, reason: '$catSlug.$slug missing article');
        expect(validArticles, contains(item['article']), reason: '$catSlug.$slug invalid article');

        expect(item['is_plural'], isA<bool>(), reason: '$catSlug.$slug missing bool is_plural');

        final commCat = item['communicator_category'] as String?;
        expect(commCat, isNotNull, reason: '$catSlug.$slug missing communicator_category');
        expect(commCat!.isNotEmpty, isTrue);

        final tpl = item['template_type'] as String?;
        expect(validTemplates, contains(tpl), reason: '$catSlug.$slug invalid template_type');

        expect(item.containsKey('sentence_override'), isTrue);
        final ov = item['sentence_override'];
        if (ov != null) {
          final ovMap = ov as Map<String, dynamic>;
          expect((ovMap['en'] as String?)?.isNotEmpty, isTrue);
          expect((ovMap['am'] as String?)?.isNotEmpty, isTrue);
          expect((ovMap['om'] as String?)?.isNotEmpty, isTrue);
          expect((ovMap['ti'] as String?)?.isNotEmpty, isTrue);
        }

        countsByCommCat[commCat] = (countsByCommCat[commCat] ?? 0) + 1;
        for (final extraCat in (item['also_in_categories'] as List<dynamic>? ?? const [])) {
          countsByCommCat[extraCat.toString()] =
              (countsByCommCat[extraCat.toString()] ?? 0) + 1;
        }

        if (catSlug == 'body') {
          if (slug == 'teeth') {
            expect(item['is_plural'], isTrue);
            teethPlural = true;
          } else {
            expect(item['is_plural'], isFalse);
          }
        }
        if (catSlug == 'places' && slug == 'toilet') {
          expect(tpl, 'place');
        }
      }
    }

    expect(teethPlural, isTrue);
    expect(countsByCommCat['requests_food'], 29);
    expect(countsByCommCat['requests_drink'], 8);
    expect(countsByCommCat['feelings'], 20);
    expect(countsByCommCat['people'], 31);
    expect(countsByCommCat['places'], 28);
    expect(countsByCommCat['things'], 65);
    expect(countsByCommCat['requests_animals'], 27);
    expect(countsByCommCat['requests_objects'], 38);
    expect(countsByCommCat['actions'], 48); // 29 actions + 19 home verbs
    // 22 body + 5 pain/medical in feelings + 1 medicine (also_in) = 28 seeded in requests_pain
    expect(countsByCommCat['requests_pain'], 28);

    // Verify communicator_categories & communicator_tiles
    final commCats = data['communicator_categories'] as Map<String, dynamic>;
    final homeGrid = commCats['home_grid'] as List<dynamic>;
    expect(homeGrid.length, 13);
    for (final h in homeGrid) {
      final hm = h as Map<String, dynamic>;
      if (hm['placeholder_symbol'] != true) {
        final sym = hm['symbol'] as String;
        expect(File('assets/$sym').existsSync(), isTrue, reason: 'Missing $sym');
      }
    }

    final wordsGrid = commCats['words_grid'] as List<dynamic>;
    expect(wordsGrid.length, 7);
    for (final w in wordsGrid) {
      final wm = w as Map<String, dynamic>;
      if (wm['placeholder_symbol'] != true) {
        final sym = wm['symbol'] as String;
        expect(File('assets/$sym').existsSync(), isTrue, reason: 'Missing $sym');
      }
    }

    final reqGrid = commCats['requests_grid'] as List<dynamic>;
    expect(reqGrid.length, 9);
    for (final r in reqGrid) {
      final rm = r as Map<String, dynamic>;
      if (rm['placeholder_symbol'] != true) {
        final sym = rm['symbol'] as String;
        expect(File('assets/$sym').existsSync(), isTrue, reason: 'Missing $sym');
      }
    }

    final commTiles = data['communicator_tiles'] as List<dynamic>;
    final tileSlugs = commTiles.map((e) => (e as Map<String, dynamic>)['slug']).toSet();
    expect(tileSlugs.contains('thank_you'), isFalse,
        reason: 'thank_you already exists in greetings and must not be duplicated');
    for (final reqNew in ['maybe', 'i_dont_know', 'break', 'general_pain']) {
      expect(tileSlugs, contains(reqNew));
    }

    for (final ct in commTiles) {
      final m = ct as Map<String, dynamic>;
      if (m['placeholder_symbol'] != true) {
        final sym = m['symbol'] as String;
        expect(File('assets/$sym').existsSync(), isTrue, reason: 'Missing $sym');
      }
      if (m['slug'] == 'mother') {
        final ov = m['sentence_override'] as Map<String, dynamic>;
        expect(ov['en'], 'I want my mother.');
        motherOverrideCount++;
      }
    }
    expect(motherOverrideCount, 1);
  });

  test('Phase 1: MISSING_ASSETS.md exists and assets/ keeps all 5,622 files', () {
    final missingDoc = File('MISSING_ASSETS.md');
    expect(missingDoc.existsSync(), isTrue);
    final docText = missingDoc.readAsStringSync();
    expect(docText.contains('greetings.thank_you'), isTrue);
    expect(docText.contains('assets/symbols/maybe.png'), isTrue);
    expect(docText.contains('assets/audio/om/sent_'), isTrue);

    final assetCount = Directory('assets')
        .listSync(recursive: true)
        .whereType<File>()
        .length;
    expect(assetCount, 5622);
  });
}
