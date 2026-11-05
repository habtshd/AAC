import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('xyz.luan/audioplayers');
  const globalChannel = MethodChannel('xyz.luan/audioplayers.global');

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async => 1);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(globalChannel, (MethodCall call) async => 1);
  });

  testWidgets('MessageBar inline search finds vocabulary and adds to sentence',
      (tester) async {
    const testItems = [
      Item(id: 1, categoryId: 1, labelAm: 'ጠጣሁ', labelEn: 'I drank', slug: 'home.drank'),
      Item(id: 2, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water', slug: 'home.water'),
      Item(id: 3, categoryId: 1, labelAm: 'አዎ', labelEn: 'Yes', slug: 'home.yes'),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          allItemsProvider.overrideWith((ref) => testItems),
          categoriesProvider.overrideWith((ref) => [
            const Category(id: 1, slug: 'home', nameAm: 'መነሻ ገጽ', nameEn: 'Home', color: 0xFF0288D1, sortOrder: 0),
          ]),
          initialSettingsProvider.overrideWithValue(const AppSettings()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: MessageBar(),
          ),
        ),
      ),
    );

    await tester.pump();

    // 1. Verify search text field exists in message bar
    final textFieldFinder = find.byType(TextField);
    expect(textFieldFinder, findsOneWidget);

    // 2. Type "ጠ" into the search field
    await tester.enterText(textFieldFinder, 'ጠ');
    await tester.pump();

    // 3. Verify search overlay appears with matching results
    expect(find.textContaining('የተገኙ ቃላት'), findsOneWidget);
    expect(find.text('ጠጣሁ'), findsWidgets);

    // 4. Tap on "ጠጣሁ"
    await tester.tap(find.text('ጠጣሁ').first);
    await tester.pump();

    // 5. Verify "ጠጣሁ" chip was added to the sentence bar
    expect(find.byType(InputChip), findsOneWidget);
    expect(find.text('ጠጣሁ'), findsOneWidget);

    // 6. Verify search input cleared after selection
    final textField = tester.widget<TextField>(textFieldFinder);
    expect(textField.controller?.text, isEmpty);
  });
}
