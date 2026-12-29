import 'dart:convert';
import 'dart:io';

import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/account_data.dart';
import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/ui/device_account_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

String tokenFor(String id) =>
    '${base64Url.encode(utf8.encode(jsonEncode({'sub': id}))).replaceAll('=', '')}.sig';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('aac_accounts_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    AccountApi().signOut();
    await initAccountData();
  });
  tearDown(() {
    reopenWithAccountData = null;
    AccountApi().signOut();
  });

  test('reads the account from a token; anything odd is ignored', () {
    expect(accountIdFromToken(tokenFor('AC12')), 'AC12');
    expect(accountIdFromToken(null), isNull);
    expect(accountIdFromToken('token'), isNull);
    expect(accountIdFromToken(tokenFor('../../x')), isNull);
  });

  test('old tiles go to the first account; each account keeps its own file',
      () async {
    expect(await openAccountDatabaseName(), 'aac.db');
    writeAuthToken(tokenFor('AC_A'));
    expect(accountDataUnclaimed, isTrue);
    expect(await openAccountDatabaseName(), 'aac.db');

    AccountApi().signOut();
    writeAuthToken(tokenFor('AC_B'));
    expect(accountDataSwitchPending, isTrue);
    expect(await openAccountDatabaseName(), 'aac_AC_B.db');

    // Restart with an expired sign-in: still B's tiles.
    writeAuthToken(null);
    await initAccountData();
    expect(await openAccountDatabaseName(), 'aac_AC_B.db');

    writeAuthToken(tokenFor('AC_A'));
    expect(await openAccountDatabaseName(), 'aac.db');
  });

  group('board', () {
    late InMemoryRepository repo;
    var reopened = 0;

    setUp(() async => repo = await InMemoryRepository.loadFromSeed());

    Future<void> pump(WidgetTester tester) async {
      reopened = 0;
      reopenWithAccountData = () async {
        reopened++;
        await openAccountDatabaseName();
      };
      await tester.pumpWidget(ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: AccountRequiredGate(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('portal')))),
                child: const Text('board'),
              ),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    Future<void> settle(WidgetTester tester) async {
      // Saving uses real files.
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    testWidgets('first account keeps the tiles; the second one reopens the app',
        (tester) async {
      writeAuthToken(tokenFor('AC_A'));
      await pump(tester);
      await settle(tester);
      expect(find.text('board'), findsOneWidget);
      expect(reopened, 0);

      writeAuthToken(tokenFor('AC_B'));
      await tester.pump();
      expect(find.text('board'), findsNothing, reason: 'hidden at once');
      await settle(tester);
      expect(reopened, 1);
      expect(openAccountId, 'AC_B');

      // The same person signing in again changes nothing.
      writeAuthToken(tokenFor('AC_B'));
      await settle(tester);
      expect(reopened, 1);
    });

    testWidgets('a screen on top is left alone until it is closed',
        (tester) async {
      writeAuthToken(tokenFor('AC_A'));
      await pump(tester);
      await settle(tester);
      await tester.tap(find.text('board'));
      await settle(tester);
      expect(find.text('portal'), findsOneWidget);

      writeAuthToken(tokenFor('AC_B'));
      await settle(tester);
      expect(reopened, 0);
      expect(find.text('portal'), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(tester);
      expect(reopened, 1);
    });
  });
}
