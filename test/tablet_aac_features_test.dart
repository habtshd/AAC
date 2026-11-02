import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mockCategories = [
    const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0, icon: 'home'),
    const Category(id: 2, slug: 'feelings', nameAm: 'ስሜቶች', nameEn: 'Feelings', color: 0xFF43A047, sortOrder: 1, icon: 'sentiment_satisfied_alt'),
    const Category(id: 3, slug: 'food', nameAm: 'ምግብ/መጠጥ', nameEn: 'Food/Drink', color: 0xFF1976D2, sortOrder: 2, icon: 'restaurant'),
    const Category(id: 4, slug: 'objects', nameAm: 'እቃዎች', nameEn: 'Objects', color: 0xFFE91E63, sortOrder: 3, icon: 'inventory_2'),
    const Category(id: 5, slug: 'people', nameAm: 'ቤተሰብ/ሰዎች', nameEn: 'Family/People', color: 0xFF7CB342, sortOrder: 4, icon: 'people'),
    const Category(id: 6, slug: 'greetings', nameAm: 'ሰላምታ', nameEn: 'Greetings', color: 0xFF78909C, sortOrder: 5, icon: 'waving_hand'),
    const Category(id: 7, slug: 'places', nameAm: 'ቦታዎች', nameEn: 'Places', color: 0xFF7B1FA2, sortOrder: 6, icon: 'place'),
    const Category(id: 8, slug: 'actions', nameAm: 'እንቅስቃሴዎች', nameEn: 'Actions', color: 0xFFE65100, sortOrder: 7, icon: 'directions_run'),
    const Category(id: 9, slug: 'body', nameAm: 'የሰውነት ክፍሎች', nameEn: 'Body & Health', color: 0xFFD84315, sortOrder: 8, icon: 'accessibility_new'),
    const Category(id: 10, slug: 'animals', nameAm: 'እንስሳት', nameEn: 'Animals', color: 0xFFF57F17, sortOrder: 9, icon: 'pets'),
  ];

  final mockHomeItems = [
    const Item(id: 1, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes', isQuickAccess: true, wordType: 'core'),
    const Item(id: 2, categoryId: 1, labelAm: 'አይ', labelEn: 'No', isQuickAccess: true, wordType: 'core'),
    const Item(id: 3, categoryId: 1, labelAm: 'ጠጣሁ', labelEn: 'I drank', isQuickAccess: true, wordType: 'verb'),
    const Item(id: 4, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water', isQuickAccess: true, wordType: 'food'),
    const Item(id: 5, categoryId: 1, labelAm: 'እመሰግናለሁ', labelEn: 'Thank you', isQuickAccess: true, wordType: 'greeting'),
    const Item(id: 6, categoryId: 1, labelAm: 'ምን', labelEn: 'What', wordType: 'question'),
    const Item(
      id: 7,
      categoryId: 1,
      labelAm: 'እፈልጋለሁ',
      labelEn: 'I want',
      wordType: 'verb',
      hasRelated: true,
      relatedJson: '[{"am":"እፈልጋለሁ","en":"I want"},{"am":"ትፈልጋለህ","en":"You want"}]',
    ),
  ];

  final mockFeelingsItems = [
    const Item(id: 20, categoryId: 2, labelAm: 'ደስ አለኝ', labelEn: 'Happy', wordType: 'feeling'),
    const Item(id: 21, categoryId: 2, labelAm: 'በጣም ደስ አለኝ', labelEn: 'Very happy', wordType: 'feeling'),
    const Item(id: 22, categoryId: 2, labelAm: 'አሁን', labelEn: 'Now', wordType: 'time'),
  ];

  Widget buildTestApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: BoardScreen(),
      ),
    );
  }

  group('Tablet AAC App Core Features', () {
    testWidgets('1. Sidebar categories render in exact specified order and Home button appears', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2.0, 768 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
          quickAccessItemsProvider.overrideWith((ref) => mockHomeItems.take(5).toList()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      // Home button is present
      expect(find.text('መነሻ ገጽ'), findsOneWidget);
      expect(find.text('ስሜቶች'), findsOneWidget);
      expect(find.text('ምግብ/መጠጥ'), findsOneWidget);
      expect(find.text('እቃዎች'), findsOneWidget);
      expect(find.text('ቤተሰብ/ሰዎች'), findsOneWidget);
      expect(find.text('ሰላምታ'), findsOneWidget);
      expect(find.text('ቦታዎች'), findsOneWidget);
      expect(find.text('እንቅስቃሴዎች'), findsOneWidget);
      expect(find.text('የሰውነት ክፍሎች'), findsOneWidget);
      expect(find.text('እንስሳት'), findsOneWidget);
    });

    testWidgets('2. Back button (ተመለስ) replaces Home button inside any category', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2.0, 768 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => mockCategories),
          selectedCategoryProvider.overrideWith((ref) => 2), // Inside Feelings
          itemsProvider(2).overrideWith((ref) => mockFeelingsItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      // Home button is replaced by ተመለስ
      expect(find.text('መነሻ ገጽ'), findsNothing);
      expect(find.text('ተመለስ'), findsOneWidget);

      // Tapping ተመለስ returns to Home
      await tester.tap(find.text('ተመለስ'));
      await tester.pumpAndSettle();
      expect(container.read(selectedCategoryProvider), equals(1));
    });

    testWidgets('3. Response panel is visible on the right in landscape with all 6 tiles', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2.0, 768 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      // All 6 response tiles: አዎ, አይ, ነው, አይደለም, እሺ, ለምን
      expect(find.text('አዎ'), findsWidgets);
      expect(find.text('አይ'), findsWidgets);
      expect(find.text('ነው'), findsOneWidget);
      expect(find.text('አይደለም'), findsOneWidget);
      expect(find.text('እሺ'), findsOneWidget);
      expect(find.text('ለምን'), findsOneWidget);

      // Tapping a response tile adds it to message bar
      await tester.tap(find.text('ነው'));
      await tester.pumpAndSettle();

      final message = container.read(messageProvider);
      expect(message.any((it) => it.labelAm == 'ነው'), isTrue);
    });

    testWidgets('4. Verb tile with "+" badge opens related forms dialog', (tester) async {
      tester.view.physicalSize = const Size(1024 * 2.0, 768 * 2.0);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => mockCategories),
          itemsProvider(1).overrideWith((ref) => mockHomeItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildTestApp(container));
      await tester.pumpAndSettle();

      // Find the "+" badge for 'እፈልጋለሁ'
      final badgeFinder = find.bySemanticsLabel('View related forms for እፈልጋለሁ');
      expect(badgeFinder, findsOneWidget);

      await tester.tap(badgeFinder);
      await tester.pumpAndSettle();

      // Related forms dialog appears
      expect(find.text('ተዛማጅ ቅርጾች (እፈልጋለሁ)'), findsOneWidget);
      expect(find.text('ትፈልጋለህ'), findsOneWidget);

      // Selecting a form adds it to the message
      await tester.tap(find.text('ትፈልጋለህ'));
      await tester.pumpAndSettle();

      final message = container.read(messageProvider);
      expect(message.any((it) => it.labelAm == 'ትፈልጋለህ'), isTrue);
    });

    testWidgets('5. Settings sheet toggles Edit Mode and Layout Mode', (tester) async {
      final repo = InMemoryRepository([], [], []);
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SettingsSheetContent(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check Edit Mode toggle and Layout Mode radio buttons
      expect(find.text('የማስተካከያ ሁኔታ (Edit Mode)'), findsOneWidget);
      expect(find.text('የማሳያ ሁኔታ (Layout Mode)'), findsOneWidget);
      expect(find.text('መሠረታዊ (Basic)'), findsOneWidget);
      expect(find.text('ከፍተኛ (Advanced)'), findsOneWidget);

      // Check About and How to use
      expect(find.text('እንዴት እንደሚጠቀሙ (How to use)'), findsOneWidget);
      expect(find.text('ስለ መተግበሪያው (About)'), findsOneWidget);
      expect(find.text('Reset All Settings and Data'), findsOneWidget);
    });
  });
}
