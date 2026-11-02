import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App boots on desktop with InMemoryRepository without database error',
      (tester) async {
    final repo = await InMemoryRepository.loadFromSeed();
    final settings = await repo.loadSettings();
    final pin = await repo.getSetting('edit_pin');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialSettingsProvider.overrideWithValue(settings),
          editPinProvider.overrideWith((ref) => pin),
        ],
        child: const AacApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Verify BoardScreen loaded and DatabaseErrorApp is NOT rendered
    expect(find.byType(DatabaseErrorApp), findsNothing);
    expect(find.byType(AacApp), findsOneWidget);
    expect(find.text('ዳታቤዙን መክፈት አልተቻለም\n(Failed to open database)'), findsNothing);
  });
}
