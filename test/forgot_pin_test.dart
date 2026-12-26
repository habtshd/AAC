import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/ui/communicator_widgets.dart';
import 'package:ethiopian_aac/ui/forgot_pin_dialog.dart';

void main() {
  testWidgets('Forgot PIN removes the caregiver PIN only after the account PIN',
      (tester) async {
    final repo = InMemoryRepository([], [], []);
    await repo.saveSetting('edit_pin', '1234');
    late BuildContext context;
    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      editPinProvider.overrideWith((ref) => '1234'),
      accountSecretCheckProvider.overrideWithValue(
          (secret) async => secret == 'right' ? null : 'Wrong PIN'),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Builder(builder: (c) {
        context = c;
        return const SizedBox();
      })),
    ));

    showCommunicatorPinDialog(context,
        strings: const CommunicatorStrings('en'), canReset: true);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('communicator_pin_forgot')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('forgot_pin_secret')), 'bad');
    await tester.tap(find.byKey(const Key('forgot_pin_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(await repo.getSetting('edit_pin'), '1234');

    await tester.enterText(find.byKey(const Key('forgot_pin_secret')), 'right');
    await tester.tap(find.byKey(const Key('forgot_pin_submit')));
    await tester.pumpAndSettle();
    expect(await repo.getSetting('edit_pin'), '');
    expect(container.read(editPinProvider), isNull);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Choosing a new PIN does not offer a reset', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    showCommunicatorPinDialog(context,
        strings: const CommunicatorStrings('en'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('communicator_pin_forgot')), findsNothing);
  });
}
