import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/account_profile_screen.dart';
import 'package:ethiopian_aac/ui/clinic_login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fx(String name) =>
    jsonDecode(File('test/fixtures/clinic/$name.json').readAsStringSync())
        as Map<String, dynamic>;

class _Server implements HttpClientAdapter {
  final List<Map<String, dynamic>> calls = [];
  String? failWith;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final h = {Headers.contentTypeHeader: ['application/json']};
    calls.add({'path': o.path, 'data': o.data});
    if (failWith != null) {
      return ResponseBody.fromString(jsonEncode({'error': failWith}), 401, headers: h);
    }
    Map<String, dynamic> body = {'ok': true};
    if (o.path == '/api/org/login' || o.path == '/api/org/caregiver/activate') {
      final admin = o.path == '/api/org/login' && (o.data as Map)['as'] == 'admin';
      body = {
        'token': 'tok',
        'account': {
          'id': 'AC1',
          'phone': '',
          'role': admin ? 'org_admin' : 'org_caregiver',
          'status': 'active',
          'display_name': 'Test',
          'created_at': 1,
        },
      };
    } else if (o.path == '/api/org/me') {
      body = _fx('me');
    } else if (o.path.startsWith('/api/org/admin/')) {
      body = o.path.endsWith('overview') ? _fx('overview') : {'seats': [], 'organization': {}};
    } else if (o.path == '/api/auth/me') {
      return ResponseBody.fromString(jsonEncode({'error': 'no'}), 401, headers: h);
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: h);
  }

  @override
  void close({bool force = false}) {}
}

Future<_Server> _pump(WidgetTester tester, Widget Function(AccountApi) home) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server();
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(home: home(api))));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

void main() {
  testWidgets('first screen offers caregiver and clinical registration plus both logins',
      (tester) async {
    await _pump(tester, (_) => const AccountProfileScreen(lang: 'en'));
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Register clinic'), findsOneWidget);
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Clinic sign in'), findsOneWidget);

    // The independent caregiver path switches between Sign in and Create account.
    await tester.tap(find.byKey(const Key('account_tab_register')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account_display_name')), findsOneWidget);
    expect(find.byKey(const Key('account_phone')), findsOneWidget);
    expect(find.byKey(const Key('account_pin')), findsOneWidget);
    expect(find.byKey(const Key('account_submit_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('account_tab_signin')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account_display_name')), findsNothing);
    expect(find.text('Register clinic'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Login as Clinical asks for a role, then shows the caregiver code form',
      (tester) async {
    await _pump(tester, (api) => ClinicLoginScreen(api: api));
    expect(find.text('Choose your role to continue.'), findsOneWidget);
    expect(find.text('Clinical Administrator'), findsOneWidget);
    expect(find.text('Caregiver'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clinic_role_caregiver')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_cg_name')), findsOneWidget);
    expect(find.byKey(const Key('clinic_cg_username')), findsOneWidget);
    expect(find.byKey(const Key('clinic_cg_code')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('caregiver activation sends name, username, code and password to the server',
      (tester) async {
    final server = await _pump(tester, (api) => ClinicLoginScreen(api: api, initialRole: 'caregiver'));
    await tester.enterText(find.byKey(const Key('clinic_cg_name')), 'Sara Tesfaye');
    await tester.enterText(find.byKey(const Key('clinic_cg_username')), 'sara');
    await tester.enterText(find.byKey(const Key('clinic_cg_code')), 'CLN-ABCD-EFGH-JKLM');
    await tester.enterText(find.byKey(const Key('clinic_cg_password')), 'CarePass123');
    await tester.ensureVisible(find.byKey(const Key('clinic_cg_activate')));
    await tester.tap(find.byKey(const Key('clinic_cg_activate')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final call = server.calls.firstWhere((c) => c['path'] == '/api/org/caregiver/activate');
    expect(call['data'], {
      'full_name': 'Sara Tesfaye',
      'username': 'sara',
      'code': 'CLN-ABCD-EFGH-JKLM',
      'password': 'CarePass123',
    });
  });

  testWidgets('a wrong code shows the server message and stays on the form', (tester) async {
    final server = await _pump(tester, (api) => ClinicLoginScreen(api: api, initialRole: 'caregiver'));
    server.failWith = 'This access code is not valid.';
    await tester.enterText(find.byKey(const Key('clinic_cg_name')), 'Sara Tesfaye');
    await tester.enterText(find.byKey(const Key('clinic_cg_username')), 'sara');
    await tester.enterText(find.byKey(const Key('clinic_cg_code')), 'CLN-XXXX-XXXX-XXXX');
    await tester.enterText(find.byKey(const Key('clinic_cg_password')), 'CarePass123');
    await tester.ensureVisible(find.byKey(const Key('clinic_cg_activate')));
    await tester.tap(find.byKey(const Key('clinic_cg_activate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_login_error')), findsOneWidget);
    expect(find.text('This access code is not valid.'), findsOneWidget);
    expect(find.byKey(const Key('clinic_cg_activate')), findsOneWidget);
  });

  testWidgets('administrator signs in and lands in the portal', (tester) async {
    final server = await _pump(tester, (api) => ClinicLoginScreen(api: api, initialRole: 'admin'));
    await tester.enterText(find.byKey(const Key('clinic_login_identifier')), 'hana');
    await tester.enterText(find.byKey(const Key('clinic_login_password')), 'Password123');
    await tester.tap(find.byKey(const Key('clinic_login_submit')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final login = server.calls.firstWhere((c) => c['path'] == '/api/org/login');
    expect((login['data'] as Map)['as'], 'admin');
    expect(find.text('ABC Clinical Center'), findsWidgets); // portal opened
    expect(tester.takeException(), isNull);
  });

  testWidgets('returning caregiver can reach forgot-password without a code', (tester) async {
    await _pump(tester, (api) => ClinicLoginScreen(api: api, initialRole: 'caregiver'));
    await tester.tap(find.byKey(const Key('clinic_cg_have_account')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_cg_login_username')), findsOneWidget);
    expect(find.byKey(const Key('clinic_cg_code')), findsNothing);
    await tester.tap(find.byKey(const Key('clinic_cg_forgot')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_rc_code')), findsOneWidget);
  });
}
