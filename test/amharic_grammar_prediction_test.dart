import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/prediction_service.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
import 'package:ethiopian_aac/ui/sentences_page.dart';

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

    testWidgets('CommunicatorScreen optional prediction strip & PhrasesCategoryView work cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = await tester.runAsync(() => InMemoryRepository.loadFromSeed());
      final tileRepo = TileRepository(repository: repo!);
      await tester.runAsync(() => tileRepo.preload());
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          initialSettingsProvider.overrideWithValue(
            const AppSettings(language: 'am', showPredictionStrip: true),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CommunicatorScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final strip = find.byKey(const Key('communicator_prediction_strip'));
      expect(strip, findsOneWidget);
      expect(
        find.descendant(of: strip, matching: find.byType(OutlinedButton)),
        findsAtLeastNWidgets(1),
      );

      // Open Phrases category via communicatorNavProvider -> verify PhrasesCategoryView + topic filter
      container.read(communicatorNavProvider.notifier).pushRoute(
            const CommunicatorRoute(
              kind: CommunicatorPageKind.phrases,
              slug: 'phrases',
              subCategorySlug: 'all',
              colorValue: 0xFF475569,
            ),
          );
      await tester.pumpAndSettle();

      expect(find.byType(PhrasesCategoryView), findsOneWidget);
      expect(find.byKey(const Key('phrases_tiles_grid')), findsOneWidget);
      await tester.tap(find.byKey(const Key('phrases_topic_food')));
      await tester.pumpAndSettle();
      expect(find.textContaining('ውሃ'), findsWidgets);
    });
  });
}
