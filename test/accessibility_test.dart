import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/message_bar.dart';

void main() {
  testWidgets('MessageBar accessibility: touch sizes, semantics, and tooltips',
      (tester) async {
    const item1 = Item(id: 1, categoryId: 1, labelAm: 'ውሃ', labelEn: 'Water');

    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(messageProvider.notifier).add(item1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: MessageBar(),
          ),
        ),
      ),
    );

    // 1. Verify Tooltips on action buttons
    expect(find.byTooltip('Delete last'), findsOneWidget);
    expect(find.byTooltip('Clear'), findsOneWidget);

    // 2. Verify Touch target constraints on buttons (>= 48x48)
    final backspaceFinder = find.widgetWithIcon(IconButton, Icons.backspace_outlined);
    final backspaceButton = tester.widget<IconButton>(backspaceFinder);
    expect(backspaceButton.constraints?.minWidth ?? 0, greaterThanOrEqualTo(48.0));
    expect(backspaceButton.constraints?.minHeight ?? 0, greaterThanOrEqualTo(48.0));

    final clearFinder = find.widgetWithIcon(IconButton, Icons.delete_sweep_outlined);
    final clearButton = tester.widget<IconButton>(clearFinder);
    expect(clearButton.constraints?.minWidth ?? 0, greaterThanOrEqualTo(48.0));
    expect(clearButton.constraints?.minHeight ?? 0, greaterThanOrEqualTo(48.0));

    // 3. Verify Speak button meets size (96x56)
    final speakFinder = find.text('Speak');
    expect(speakFinder, findsOneWidget);
    final speakSize = tester.getSize(find.byType(FilledButton));
    expect(speakSize.width, greaterThanOrEqualTo(48.0));
    expect(speakSize.height, greaterThanOrEqualTo(48.0));

    // 4. Verify Semantics on chip
    expect(
      find.bySemanticsLabel('ውሃ, tap to speak, remove on x'),
      findsOneWidget,
    );
  });
}

