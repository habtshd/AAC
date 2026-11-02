import 'package:flutter_test/flutter_test.dart';
import 'package:ethiopian_aac/app.dart';

void main() {
  testWidgets('DatabaseErrorApp renders error details and handles retry callback',
      (tester) async {
    bool retried = false;

    await tester.pumpWidget(
      DatabaseErrorApp(
        error: 'Test SQLite lock error',
        onRetry: () => retried = true,
      ),
    );

    // Verify error UI elements
    expect(find.text('ዳታቤዙን መክፈት አልተቻለም\n(Failed to open database)'), findsOneWidget);
    expect(find.text('Test SQLite lock error'), findsOneWidget);
    expect(find.text('እንደገና ሞክር (Retry)'), findsOneWidget);

    // Tap retry button
    await tester.tap(find.text('እንደገና ሞክር (Retry)'));
    await tester.pump();

    expect(retried, isTrue);
  });
}
