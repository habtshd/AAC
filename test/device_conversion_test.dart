import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/services/device_account_service.dart';
import 'package:ethiopian_aac/services/device_identity.dart';
import 'package:ethiopian_aac/ui/first_access_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays the worker's `/api/device/*` answers so the first-access flow can be
/// exercised without a server. The shapes mirror worker/device_accounts.js.
class _FakeWorker implements HttpClientAdapter {
  final List<RequestOptions> seen = [];
  int claimConflicts = 0;
  bool confirmFails = false;

  ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add(o);
    if (o.path == '/api/device/claim') {
      if (claimConflicts > 0) {
        claimConflicts--;
        return _json({'error': 'This device identity belongs to another installation.', 'code': 'device_conflict'}, 409);
      }
      return _json({
        'device': {'id': 'UA0007', 'status': 'converted', 'first_seen_at': 1},
        'converted_now': true,
        'account': {
          'id': 'ACX', 'role': 'caregiver', 'status': 'active', 'display_name': 'Caregiver 001',
          'username': 'caregiver_001', 'created_at': 1, 'account_type': 'individual_caregiver',
          'credentials_confirmed': false,
        },
        'welcome': {
          'display_name': 'Caregiver 001', 'username': 'caregiver_001', 'temp_code': '482913', 'expires_at': 99,
        },
      });
    }
    if (o.path == '/api/device/confirm') {
      if (confirmFails) return _json({'error': 'That username is already taken.'}, 409);
      final b = o.data as Map;
      return _json({
        'token': 'tok',
        'account': {
          'id': 'ACX', 'role': 'caregiver', 'status': 'active', 'display_name': b['display_name'],
          'username': b['username'], 'created_at': 1, 'account_type': 'individual_caregiver',
          'credentials_confirmed': true,
        },
      });
    }
    return _json({'error': 'not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

AccountApi _api(_FakeWorker w) => AccountApi(dio: Dio()..httpClientAdapter = w);

void main() {
  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  setUp(() {
    DeviceIdentity.debugSetKey(null);
    writeAuthToken(null);
  });

  test('installation keys are random, long and URL-safe', () {
    final a = DeviceIdentity.generateKey();
    final b = DeviceIdentity.generateKey();
    expect(a, isNot(b));
    expect(RegExp(r'^[A-Za-z0-9_-]{32,128}$').hasMatch(a), isTrue);
    DeviceIdentity.debugSetKey(a);
    expect(DeviceIdentity.key, a); // stable until the process ends
    expect(deviceHeaders()['X-AAC-Device-Key'], a);
  });

  test('every request carries the device key, and the token when signed in', () async {
    final w = _FakeWorker();
    DeviceIdentity.debugSetKey(DeviceIdentity.generateKey());
    writeAuthToken('abc');
    await _api(w).claimDevice();
    final h = w.seen.single.headers;
    expect(h['X-AAC-Device-Key'], DeviceIdentity.key);
    expect(h['Authorization'], 'Bearer abc');
  });

  test('claim returns the assigned account details', () async {
    final w = _FakeWorker();
    final c = await DeviceAccountService(api: _api(w)).claim();
    expect(c, isNotNull);
    expect(c!.deviceId, 'UA0007');
    expect(c.needsSetup, isTrue);
    expect(c.welcome!.username, 'caregiver_001');
    expect(c.welcome!.tempCode, '482913');
    expect(c.account!.accountType, 'individual_caregiver');
    expect(c.account!.credentialsConfirmed, isFalse);
  });

  test('a conflicting device id is dropped and the device registers again', () async {
    final w = _FakeWorker()..claimConflicts = 1;
    final c = await DeviceAccountService(api: _api(w)).claim();
    expect(c?.deviceId, 'UA0007');
    expect(w.seen.where((o) => o.path == '/api/device/claim').length, 2);
  });

  test('an unreachable server leaves the app usable (null claim)', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:1', connectTimeout: const Duration(milliseconds: 200)));
    expect(await DeviceAccountService(api: AccountApi(dio: dio)).claim(), isNull);
  });

  Future<ProviderContainer> pumpScreen(WidgetTester tester, _FakeWorker w) async {
    tall(tester);
    final claim = await tester.runAsync(() => DeviceAccountService(api: _api(w)).claim());
    final container = ProviderContainer(overrides: [
      deviceClaimProvider.overrideWith((ref) => claim),
      initialSettingsProvider.overrideWithValue(const AppSettings(language: 'en')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: FirstAccessScreen(api: _api(w))),
    ));
    await tester.pump();
    return container;
  }

  testWidgets('first access shows name, username, code and the ready message', (tester) async {
    final w = _FakeWorker();
    await pumpScreen(tester, w);
    expect(
      find.text('Your account is ready! Your previous activities and uploaded images have been saved.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('first_access_name')), findsOneWidget);
    expect(find.text('Caregiver 001'), findsWidgets);
    expect(find.text('caregiver_001'), findsWidgets);
    expect(find.text('482913'), findsOneWidget);
  });

  testWidgets('the user chooses permanent credentials and the code is no longer needed', (tester) async {
    final w = _FakeWorker();
    final container = await pumpScreen(tester, w);
    await tester.enterText(find.byKey(const Key('first_access_name_field')), 'Almaz');
    await tester.enterText(find.byKey(const Key('first_access_username_field')), 'almaz');
    await tester.enterText(find.byKey(const Key('first_access_password_field')), 'secret-pass');
    await tester.enterText(find.byKey(const Key('first_access_confirm_field')), 'different');
    await tester.tap(find.byKey(const Key('first_access_save')));
    await tester.pump();
    expect(find.byKey(const Key('first_access_error')), findsOneWidget, reason: 'mismatch is caught before sending');
    expect(w.seen.where((o) => o.path == '/api/device/confirm'), isEmpty);

    await tester.enterText(find.byKey(const Key('first_access_confirm_field')), 'secret-pass');
    await tester.tap(find.byKey(const Key('first_access_save')));
    await tester.pumpAndSettle();
    final sent = w.seen.singleWhere((o) => o.path == '/api/device/confirm').data as Map;
    expect(sent['temp_code'], '482913');
    expect(sent['username'], 'almaz');
    expect(sent['new_password'], 'secret-pass');
    expect(find.byKey(const Key('first_access_done')), findsOneWidget);
    expect(container.read(deviceClaimProvider)!.welcome, isNull);
    expect(container.read(deviceClaimProvider)!.account!.username, 'almaz');
    expect(readAuthToken(), 'tok');
  });

  testWidgets('a taken username shows the server message and keeps the form', (tester) async {
    final w = _FakeWorker()..confirmFails = true;
    await pumpScreen(tester, w);
    await tester.enterText(find.byKey(const Key('first_access_password_field')), 'secret-pass');
    await tester.enterText(find.byKey(const Key('first_access_confirm_field')), 'secret-pass');
    await tester.tap(find.byKey(const Key('first_access_save')));
    await tester.pumpAndSettle();
    expect(find.text('That username is already taken.'), findsOneWidget);
    expect(find.byKey(const Key('first_access_save')), findsOneWidget);
  });

  testWidgets('the gate opens first access once, and the app stays reachable', (tester) async {
    tall(tester);
    final w = _FakeWorker();
    final claim = await tester.runAsync(() => DeviceAccountService(api: _api(w)).claim());
    final container = ProviderContainer(overrides: [
      deviceClaimProvider.overrideWith((ref) => claim),
      initialSettingsProvider.overrideWithValue(const AppSettings(language: 'en')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: FirstAccessGate(child: Scaffold(body: Text('communicator')))),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('first_access_message')), findsOneWidget);
    await tester.tap(find.byKey(const Key('first_access_later')));
    await tester.pumpAndSettle();
    expect(find.text('communicator'), findsOneWidget);
    expect(find.byKey(const Key('first_access_message')), findsNothing);
  });
}
