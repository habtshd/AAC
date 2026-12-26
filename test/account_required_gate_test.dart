import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/ui/device_account_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryRepository repo;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    repo = await InMemoryRepository.loadFromSeed();
    AccountApi().signOut();
  });
  tearDown(() => AccountApi().signOut());

  final signIn = find.byKey(const Key('account_required_sign_in'));
  final board = find.text('board');

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: AccountRequiredGate(child: Text('board'))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('no account: closed, even with a mark from a restored backup',
      (tester) async {
    await repo.saveSetting('account_ready', 'true');
    await pump(tester);
    expect(signIn, findsOneWidget);
    expect(board, findsNothing);
  });

  testWidgets('sign-in opens it and sign-out closes it', (tester) async {
    await pump(tester);
    writeAuthToken('token');
    await tester.pumpAndSettle();
    expect(board, findsOneWidget);

    AccountApi().signOut();
    await tester.pumpAndSettle();
    expect(signIn, findsOneWidget);
    expect(board, findsNothing);
  });

  testWidgets('an expired sign-in never stops someone from talking',
      (tester) async {
    writeAuthToken('token');
    await pump(tester);
    writeAuthToken(null); // what a 401 does
    await tester.pumpAndSettle();
    expect(board, findsOneWidget);
  });
}
