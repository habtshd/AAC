import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/prediction_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';

void main() {
  final sampleItems = [
    const Item(
      id: 1,
      categoryId: 1,
      labelAm: 'እኔ',
      labelEn: 'I',
      wordType: 'core',
      grammarRole: 'pronoun',
      personGender: '1sg',
      isQuickAccess: true,
    ),
    const Item(
      id: 2,
      categoryId: 1,
      labelAm: 'አንቺ',
      labelEn: 'You (f)',
      wordType: 'core',
      grammarRole: 'pronoun',
      personGender: '2f',
    ),
    const Item(
      id: 3,
      categoryId: 1,
      labelAm: 'ውሃ',
      labelEn: 'Water',
      wordType: 'food',
      grammarRole: 'noun',
      semanticTags: ['drinkable'],
    ),
    const Item(
      id: 4,
      categoryId: 1,
      labelAm: 'እንጀራ',
      labelEn: 'Injera',
      wordType: 'food',
      grammarRole: 'noun',
      semanticTags: ['edible'],
    ),
    Item(
      id: 5,
      categoryId: 1,
      labelAm: 'ጠጣሁ',
      labelEn: 'I drank',
      wordType: 'verb',
      grammarRole: 'verb',
      personGender: '1sg',
      acceptsTags: const ['drinkable'],
      hasRelated: true,
      relatedJson: jsonEncode([
        {'am': 'ጠጣሁ', 'en': 'I drank'},
        {'am': 'ጠጣ', 'en': 'Drink (m)'},
        {'am': 'ጠጪ', 'en': 'Drink (f)'},
      ]),
    ),
    const Item(
      id: 6,
      categoryId: 1,
      labelAm: 'በላሁ',
      labelEn: 'I ate',
      wordType: 'verb',
      grammarRole: 'verb',
      personGender: '1sg',
      acceptsTags: ['edible'],
    ),
    const Item(
      id: 7,
      categoryId: 1,
      labelAm: 'እፈልጋለሁ',
      labelEn: 'I want',
      wordType: 'verb',
      grammarRole: 'verb',
      personGender: '1sg',
      acceptsTags: ['drinkable', 'edible', 'infinitive', 'object'],
      isQuickAccess: true,
    ),
    const Item(
      id: 8,
      categoryId: 1,
      labelAm: 'መጫወት',
      labelEn: 'Play',
      wordType: 'verb',
      grammarRole: 'infinitive',
      semanticTags: ['infinitive'],
    ),
  ];

  group('Offline Amharic Grammar Prediction', () {
    test('SOV + Semantic Fit: [እኔ, ውሃ] prioritizes drink/want verbs over eat',
        () {
      final preds = PredictionService.predictNext(
        currentMessage: [sampleItems[0], sampleItems[2]], // እኔ ውሃ
        allAvailableItems: sampleItems,
        limit: 4,
      );

      final labels = preds.map((e) => e.labelAm).toList();
      expect(labels, contains('እፈልጋለሁ'));
      expect(labels, contains('ጠጣሁ'));

      final drinkIdx = labels.indexOf('ጠጣሁ');
      final eatIdx = labels.indexOf('በላሁ');
      if (eatIdx != -1) {
        expect(drinkIdx, lessThan(eatIdx));
      }
    });

    test('Semantic Fit: [እንጀራ] prioritizes በላሁ over ጠጣሁ', () {
      final preds = PredictionService.predictNext(
        currentMessage: [sampleItems[3]], // እንጀራ
        allAvailableItems: sampleItems,
        limit: 4,
      );

      final labels = preds.map((e) => e.labelAm).toList();
      expect(labels, contains('በላሁ'));
      final eatIdx = labels.indexOf('በላሁ');
      final drinkIdx = labels.indexOf('ጠጣሁ');
      if (drinkIdx != -1) {
        expect(eatIdx, lessThan(drinkIdx));
      }
    });

    test('Infinitive + Auxiliary: [መጫወት] predicts እፈልጋለሁ', () {
      final preds = PredictionService.predictNext(
        currentMessage: [sampleItems[7]], // መጫወት
        allAvailableItems: sampleItems,
        limit: 3,
      );
      expect(preds.first.labelAm, 'እፈልጋለሁ');
    });

    test('Subject-Verb Agreement: [አንቺ, ውሃ] surfaces feminine related form ጠጪ',
        () {
      final preds = PredictionService.predictNext(
        currentMessage: [sampleItems[1], sampleItems[2]], // አንቺ ውሃ
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(preds.any((e) => e.labelAm == 'ጠጪ'), isTrue);
    });

    test('Offline N-gram transition learning boosts repeated user phrases',
        () async {
      final repo = InMemoryRepository([], [], sampleItems);
      await repo.recordSentenceTransitions([
        sampleItems[0], // እኔ
        sampleItems[3], // እንጀራ
        sampleItems[5], // በላሁ
      ]);
      await repo.recordSentenceTransitions([
        sampleItems[0], // እኔ
        sampleItems[3], // እንጀራ
        sampleItems[5], // በላሁ
      ]);

      final counts = await repo.getNextWordCounts('እኔ', 'እንጀራ');
      expect(counts['በላሁ'], greaterThanOrEqualTo(4));

      final preds = PredictionService.predictNext(
        currentMessage: [sampleItems[0], sampleItems[3]],
        allAvailableItems: sampleItems,
        learnedCounts: counts,
        limit: 3,
      );
      expect(preds.first.labelAm, 'በላሁ');
    });

    test('predictSentences returns full Amharic SOV sentences', () {
      final emptySentences = PredictionService.predictSentences(
        currentMessage: const [],
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(emptySentences.isNotEmpty, isTrue);
      expect(emptySentences.first.textAm, 'ውሃ እፈልጋለሁ');

      final waterSentences = PredictionService.predictSentences(
        currentMessage: [sampleItems[2]], // ውሃ
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(
        waterSentences.any((s) => s.textAm == 'ውሃ መጠጣት እፈልጋለሁ'),
        isTrue,
      );
      expect(waterSentences.any((s) => s.textAm == 'ውሃ ጠጣሁ'), isTrue);

      // Tapping another word shows curated sentences ONLY for that category word (no random combining)
      final injeraAfterWater = PredictionService.predictSentences(
        currentMessage: [sampleItems[2], sampleItems[3]], // ውሃ -> እንጀራ
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(
        injeraAfterWater.any((s) => s.textAm == 'እንጀራ መብላት እፈልጋለሁ'),
        isTrue,
      );

      // Feelings, body parts, places
      const feelingItem = Item(
        id: 20,
        categoryId: 2,
        labelAm: 'ራበኝ',
        wordType: 'feeling',
        grammarRole: 'adjective',
        semanticTags: ['feeling'],
      );
      final feelingSents = PredictionService.predictSentences(
        currentMessage: [feelingItem],
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(feelingSents.any((s) => s.textAm.contains('አመመኝ')), isFalse);
      expect(
        feelingSents.any((s) => s.textAm == 'ራበኝ እንጀራ መብላት እፈልጋለሁ'),
        isTrue,
      );

      const headItem = Item(
        id: 21,
        categoryId: 3,
        labelAm: 'ራስ',
        wordType: 'body',
        grammarRole: 'noun',
        semanticTags: ['body'],
      );
      final headSents = PredictionService.predictSentences(
        currentMessage: [headItem],
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(headSents.any((s) => s.textAm == 'ራሴን አመመኝ'), isTrue);

      const schoolItem = Item(
        id: 22,
        categoryId: 4,
        labelAm: 'ትምህርት ቤት',
        wordType: 'place',
        grammarRole: 'noun',
        semanticTags: ['place'],
      );
      final placeSents = PredictionService.predictSentences(
        currentMessage: [schoolItem],
        allAvailableItems: sampleItems,
        limit: 4,
      );
      expect(
        placeSents.any((s) => s.textAm == 'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ'),
        isTrue,
      );

      // Verify single-clip sentence MP3s exist on disk (plays as one sound)
      final schoolSent = placeSents
          .firstWhere((s) => s.textAm == 'ወደ ትምህርት ቤት መሄድ እፈልጋለሁ');
      expect(schoolSent.audioPath, isNotNull);
      expect(File('assets/${schoolSent.audioPath}').existsSync(), isTrue);

      final headSent =
          headSents.firstWhere((s) => s.textAm == 'ራሴን አመመኝ');
      expect(headSent.audioPath, isNotNull);
      expect(File('assets/${headSent.audioPath}').existsSync(), isTrue);

      // Respect activeCategorySlug when message bar is empty
      final placesCategorySents = PredictionService.predictSentences(
        currentMessage: const [],
        allAvailableItems: sampleItems,
        activeCategorySlug: 'places',
        limit: 4,
      );
      expect(
        placesCategorySents.every((s) => s.textAm.contains('ወደ ')),
        isTrue,
      );

      final feelingsCategorySents = PredictionService.predictSentences(
        currentMessage: const [],
        allAvailableItems: sampleItems,
        activeCategorySlug: 'feelings',
        limit: 4,
      );
      expect(
        feelingsCategorySents.any((s) => s.textAm.contains('ራበኝ')),
        isTrue,
      );
    });

    testWidgets('Prediction strip renders full sentences and applies on tap',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const cats = [
        Category(
          id: 1,
          slug: 'home',
          nameAm: 'መነሻ ገጽ',
          nameEn: 'Home',
          color: 0xFF0288D1,
          sortOrder: 0,
          icon: 'home',
        ),
      ];
      final repo = InMemoryRepository(cats, [], sampleItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => cats),
          itemsProvider(1).overrideWith((ref) => sampleItems),
          allItemsProvider.overrideWith((ref) => sampleItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: BoardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final strip = find.byKey(const Key('prediction_strip'));
      expect(strip, findsOneWidget);

      final chipFinder = find.descendant(
        of: strip,
        matching: find.text('ውሃ እፈልጋለሁ'),
      );
      expect(chipFinder, findsOneWidget);

      await tester.tap(chipFinder);
      await tester.pumpAndSettle();

      expect(
        container.read(messageProvider).map((e) => e.labelAm).toList(),
        ['ውሃ', 'እፈልጋለሁ'],
      );
      // Tapped sentence chip rotates in the loop and remains visible in the strip
      expect(
        find.descendant(of: strip, matching: find.text('ውሃ እፈልጋለሁ')),
        findsOneWidget,
      );
      // Tapped sentence chip physically glides to the right while the next chip moves to first
      final waterWantX = tester
          .getTopLeft(
            find.descendant(of: strip, matching: find.text('ውሃ እፈልጋለሁ')),
          )
          .dx;
      final waterDrinkX = tester
          .getTopLeft(
            find.descendant(
                of: strip, matching: find.text('ውሃ መጠጣት እፈልጋለሁ')),
          )
          .dx;
      expect(waterDrinkX, lessThan(waterWantX));

      // Open SentencesPage via toolbar button, search, and verify list renders
      final sentencesBtn = find.byKey(const Key('sentences_page_button'));
      expect(sentencesBtn, findsOneWidget);
      await tester.tap(sentencesBtn);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sentences_list')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('sentences_search_field')),
        'ውሃ እፈልጋለሁ',
      );
      await tester.pumpAndSettle();
      expect(find.text('ውሃ እፈልጋለሁ'), findsAtLeastNWidgets(1));
    });
  });
}
