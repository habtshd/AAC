import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/prediction_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';

void main() {
  final testCategories = [
    const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0, icon: 'home'),
  ];

  final testItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'እኔ', labelEn: 'I', wordType: 'core'),
    const Item(id: 2, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water', wordType: 'food'),
    const Item(id: 3, categoryId: 1, labelAm: 'እፈልጋለሁ', labelEn: 'I want', wordType: 'verb'),
    const Item(id: 4, categoryId: 1, labelAm: 'እንጀራ', labelEn: 'Injera', wordType: 'food'),
    const Item(id: 5, categoryId: 1, labelAm: 'አመመኝ', labelEn: "I'm in pain", wordType: 'feeling'),
  ];

  Widget buildApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  group('Phase 4: Typed Input, Search, Prediction, and Phrase Bank', () {
    test('1. PredictionService returns accurate AAC bigrams and suggestions', () {
      // Empty sentence predictions
      final emptyPreds = PredictionService.predictNext(
        currentMessage: [],
        allAvailableItems: testItems,
        limit: 3,
      );
      expect(emptyPreds.isNotEmpty, isTrue);
      expect(emptyPreds.any((it) => it.labelAm == 'እኔ'), isTrue);

      // Sentence ending with 'እኔ' (I) -> should predict 'እፈልጋለሁ' (want) or 'አመመኝ' (pain)
      final inePreds = PredictionService.predictNext(
        currentMessage: [testItems[0]], // 'እኔ'
        allAvailableItems: testItems,
        limit: 3,
      );
      expect(inePreds.any((it) => it.labelAm == 'እፈልጋለሁ'), isTrue);

      // Sentence ending with 'እፈልጋለሁ' (want) -> should predict 'ውሃ' (water) or 'እንጀራ' (injera)
      final wantPreds = PredictionService.predictNext(
        currentMessage: [testItems[2]], // 'እፈልጋለሁ'
        allAvailableItems: testItems,
        limit: 3,
      );
      expect(wantPreds.any((it) => it.labelAm == 'ውሃ' || it.labelAm == 'እንጀራ'), isTrue);
    });

    testWidgets('2. Inline search field in MessageBar filters vocabulary and inserts word on tap',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Find inline search field inside MessageBar
      final inlineSearchFinder = find.descendant(
        of: find.byType(MessageBar),
        matching: find.byType(TextField),
      );
      expect(inlineSearchFinder, findsOneWidget);

      // Type "ውሃ" into inline search field
      await tester.enterText(inlineSearchFinder, 'ውሃ');
      await tester.pump();

      // Search overlay appears with matching results
      expect(find.textContaining('የተገኙ ቃላት'), findsOneWidget);
      expect(find.text('ውሃ'), findsWidgets);

      // Tap matching word in search overlay
      await tester.tap(find.widgetWithText(ListTile, 'ውሃ'));
      await tester.pumpAndSettle();

      // Word should be added to message bar as an InputChip
      final message = container.read(messageProvider);
      expect(message.any((it) => it.labelAm == 'ውሃ'), isTrue);
      expect(find.byType(InputChip), findsOneWidget);
    });

    testWidgets('3. Incremental Vocabulary Search filters items and adds to message bar',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 2.0, 800 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Tap search button in toolbar
      final searchButton = find.byTooltip('ፈልግ (Search)');
      expect(searchButton, findsOneWidget);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();

      // Search dialog bottom sheet opens
      final dialogSearchField = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      );
      expect(dialogSearchField, findsOneWidget);

      // Type "ውሃ" in dialog search field
      await tester.enterText(dialogSearchField, 'ውሃ');
      await tester.pumpAndSettle();

      // Result "ውሃ" must be visible
      expect(find.text('ውሃ'), findsWidgets);
      expect(find.text('ጨምር (Add)'), findsOneWidget);

      // Tap Add button
      await tester.tap(find.text('ጨምር (Add)'));
      await tester.pumpAndSettle();

      // Search sheet closed and item added to message bar
      expect(container.read(messageProvider).any((it) => it.labelAm == 'ውሃ'), isTrue);
    });

    testWidgets('4. Amharic Fidel Keyboard types Ge\'ez characters and adds to sentence',
        (tester) async {
      tester.view.physicalSize = const Size(1280 * 800, 800 * 800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = InMemoryRepository(testCategories, [], testItems);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
          allItemsProvider.overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.pumpAndSettle();

      // Tap Keyboard button in toolbar
      final keyboardBtn = find.byTooltip('ኪቦርድ (Keyboard)');
      expect(keyboardBtn, findsOneWidget);
      await tester.tap(keyboardBtn);
      await tester.pumpAndSettle();

      // Keyboard sheet opens
      expect(find.text('ወደ ዓረፍተ ነገር ጨምር'), findsOneWidget);

      // Tap consonant 'በ'
      await tester.tap(find.text('በ'));
      await tester.pumpAndSettle();

      // 7 vowel forms of 'በ' appear: በ, ቡ, ቢ, ባ, ቤ, ብ, ቦ
      expect(find.text('ቡ'), findsOneWidget);
      expect(find.text('ቢ'), findsOneWidget);
      expect(find.text('ባ'), findsOneWidget);

      // Tap 'ባ'
      await tester.tap(find.text('ባ'));
      await tester.pumpAndSettle();

      // Typed text now contains 'ባ'
      expect(find.text('ባ'), findsWidgets);

      // Tap "ወደ ዓረፍተ ነገር ጨምር"
      await tester.tap(find.text('ወደ ዓረፍተ ነገር ጨምር'));
      await tester.pumpAndSettle();

      // Word added to message bar
      expect(container.read(messageProvider).any((it) => it.labelAm == 'ባ'), isTrue);
    });
  });
}
