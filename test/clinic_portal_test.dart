import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/account_profile_screen.dart';
import 'package:ethiopian_aac/ui/admin_clinics_view.dart';
import 'package:ethiopian_aac/ui/clinic_portal_screen.dart';
import 'package:ethiopian_aac/ui/clinic_register_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves the `/api/org/*` and `/api/admin/orgs*` shapes from worker/clinic.js.
class _FakeClinicServer implements HttpClientAdapter {
  final List<String> requests = [];
  final List<Map<String, dynamic>> bodies = [];
  int? price = 120;
  String orgStatus = 'active';

  static int now() => DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> org() => {
        'id': 'ORGTEST0001',
        'name': 'ABC Clinical Center',
        'email': 'abc@clinic.test',
        'phone': '0911223344',
        'address': 'Bole, Addis Ababa',
        'status': orgStatus,
        'seats': 5,
        'price_per_seat_birr': 120,
        'monthly_amount_birr': 600,
        'billing_cycle': 'monthly',
        'created_at': now() - 86400000,
        'subscription_started_at': now() - 86400000,
        'next_billing_at': now() + 20 * 86400000,
        'grace_ends_at': now() + 27 * 86400000,
        'cancel_at_period_end': false,
        'has_access': orgStatus == 'active' || orgStatus == 'past_due',
      };

  Map<String, dynamic> account(String role) => {
        'id': 'ACADMIN01',
        'phone': null,
        'role': role,
        'status': 'active',
        'display_name': 'Dr Abebe',
        'created_at': now(),
        'username': 'abebe.admin',
        'email': 'abebe@abc.test',
        'org_id': 'ORGTEST0001',
      };

  List<Map<String, dynamic>> seats() => [
        {
          'id': 1,
          'seat_no': 1,
          'status': 'active',
          'label': '',
          'code': null,
          'member': {
            'id': 11,
            'full_name': 'Hana Tesfaye',
            'username': 'hana',
            'status': 'active',
            'joined_at': now() - 3600000,
            'last_active_at': now() - 60000,
            'reset_pending': false,
          },
        },
        {'id': 2, 'seat_no': 2, 'status': 'pending', 'label': 'Night nurse', 'code': 'CLN-AAAA-BBBB-CCCC', 'member': null},
        {'id': 3, 'seat_no': 3, 'status': 'available', 'label': '', 'code': null, 'member': null},
      ];

  Map<String, dynamic>? route(RequestOptions o) {
    final p = o.path;
    final day = DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    switch (p) {
      case '/api/org/plans':
        return {
          'currency': 'ETB',
          'seat_price_birr': price,
          'billing_days': 30,
          'min_seats': 1,
          'max_seats': 500,
          'payment_instructions': 'Telebirr 0911000000 (ABC Owner)',
        };
      case '/api/org/register':
        return {
          'token': 'tok',
          'account': account('org_admin'),
          'organization': {...org(), 'status': 'pending_payment'},
          'payment': {
            'id': 7,
            'kind': 'initial',
            'seats': 5,
            'seats_delta': 5,
            'price_per_seat_birr': 120,
            'amount_birr': 600,
            'reference': '',
            'status': 'awaiting_payment',
          },
          'payment_instructions': 'Telebirr 0911000000 (ABC Owner)',
        };
      case '/api/org/admin/billing/payments/7/reference':
        return {'ok': true};
      case '/api/org/me':
        return {'account': account('org_admin'), 'organization': org(), 'access': {'allowed': true}, 'payment': null};
      case '/api/org/admin/overview':
        return {
          'organization': org(),
          'seats': {
            'purchased': 5,
            'active_caregivers': 3,
            'suspended_caregivers': 0,
            'occupied': 3,
            'available': 2,
            'pending_invitations': 2,
            'unissued': 0,
          },
          'today': day,
          'joins_by_day': [
            {'day': day - 1, 'count': 2}
          ],
          'activity_by_day': [
            {'day': day, 'count': 1}
          ],
          'recent': [
            {'id': 1, 'at': now(), 'actor_id': 'AC1', 'actor_name': 'Hana', 'action': 'caregiver_activated', 'target': 'AC1', 'detail': 'Hana joined seat 1'}
          ],
          'open_payment': null,
          'admin': {'id': 'ACADMIN01', 'name': 'Dr Abebe'},
        };
      case '/api/org/admin/seats':
        return {'organization': org(), 'seats': seats()};
      case '/api/org/admin/seats/3/issue':
        return {'seat_no': 3, 'code': 'CLN-NEWW-CODE-2345'};
      case '/api/org/admin/members/11':
        return {'ok': true, 'status': 'suspended'};
      case '/api/org/admin/billing':
        return {
          'organization': org(),
          'current_price_per_seat_birr': 120,
          'payment_instructions': 'Telebirr 0911000000',
          'open_payment': null,
          'payments': [
            {'id': 1, 'kind': 'initial', 'seats': 5, 'seats_delta': 5, 'price_per_seat_birr': 120, 'amount_birr': 600, 'reference': 'TXN-1', 'status': 'confirmed', 'created_at': now(), 'note': ''}
          ],
          'history': [
            {'id': 1, 'at': now(), 'event': 'initial_confirmed', 'seats': 5, 'status': 'active', 'amount_birr': 600, 'detail': '5 seat code(s) generated'}
          ],
        };
      case '/api/org/admin/activity':
        return {
          'total': 1,
          'page': 1,
          'page_size': 25,
          'entries': [
            {'id': 1, 'at': now(), 'actor_id': 'AC1', 'actor_name': 'Hana', 'action': 'caregiver_login', 'target': 'AC1', 'detail': ''}
          ],
        };
      case '/api/admin/clinic-settings':
        return {'seat_price_birr': 120, 'payment_instructions': 'Telebirr 0911000000', 'currency': 'ETB'};
      case '/api/admin/orgs':
        return {
          'awaiting_review': 1,
          'organizations': [
            {
              ...org(),
              'status': 'pending_payment',
              'admin_name': 'Dr Abebe',
              'admin_username': 'abebe.admin',
              'seats_occupied': 0,
              'seats_pending': 0,
              'open_payment': {'id': 7, 'kind': 'initial', 'status': 'submitted', 'amount_birr': 600, 'reference': 'TXN-A-1001', 'seats': 5},
            }
          ],
        };
      case '/api/admin/orgs/ORGTEST0001/payments/7':
        return {'ok': true};
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.path}');
    if (options.data is Map) bodies.add(Map<String, dynamic>.from(options.data as Map));
    final headers = {
      Headers.contentTypeHeader: ['application/json'],
    };
    final body = route(options);
    if (body == null) return ResponseBody.fromString(jsonEncode({'error': 'not found'}), 404, headers: headers);
    return ResponseBody.fromString(jsonEncode(body), 200, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

(_FakeClinicServer, AccountApi) _api() {
  final server = _FakeClinicServer();
  return (server, AccountApi(dio: Dio()..httpClientAdapter = server));
}

Future<void> _size(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
}

void main() {
  testWidgets('first screen offers caregiver and clinic registration, and both logins', (tester) async {
    await _size(tester, const Size(900, 1400));
    await tester.pumpWidget(const MaterialApp(home: AccountProfileScreen(lang: 'en')));
    await tester.pumpAndSettle();
    expect(find.text('Register as Caregiver'), findsOneWidget);
    expect(find.text('Register as Clinical Organization'), findsOneWidget);
    expect(find.byKey(const Key('auth_login_caregiver')), findsOneWidget);
    expect(find.byKey(const Key('auth_login_clinical')), findsOneWidget);

    // Login as Clinical -> choose a clinical role.
    await tester.tap(find.byKey(const Key('auth_login_clinical')));
    await tester.pumpAndSettle();
    expect(find.text('Select your clinical role'), findsOneWidget);
    expect(find.text('Clinical Administrator'), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinical_role_caregiver')));
    await tester.pumpAndSettle();
    // Caregiver: full name, username and access code (plus a new password).
    expect(find.widgetWithText(TextField, 'Full name'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Choose a username'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Clinical access code'), findsOneWidget);

    // Independent caregiver registration is still the existing phone + PIN form.
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('auth_register_caregiver')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account_phone')), findsOneWidget);
    expect(find.byKey(const Key('account_submit_btn')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clinic registration: seats x server price, then payment waits for verification', (tester) async {
    await _size(tester, const Size(900, 1600));
    final (server, api) = _api();
    await tester.pumpWidget(MaterialApp(home: ClinicRegistrationScreen(api: api)));
    await tester.pumpAndSettle();

    await _enter(tester, 'Clinical organization name', 'ABC Clinical Center');
    await _enter(tester, 'Organization email', 'abc@clinic.test');
    await _enter(tester, 'Contact phone number', '0911223344');
    await _enter(tester, 'Organization address', 'Bole, Addis Ababa');
    await _enter(tester, "Administrator's full name", 'Dr Abebe');
    await _enter(tester, 'Administrator username', 'abebe.admin');
    await _enter(tester, 'Administrator email', 'abebe@abc.test');
    await _enter(tester, 'Password (8+ characters)', 'strong-pass-1');
    await _enter(tester, 'Confirm password', 'different-pass');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_register_error')), findsOneWidget); // passwords differ
    await _enter(tester, 'Confirm password', 'strong-pass-1');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Seats step: the price comes from the server, not the app.
    expect(find.text('How many caregivers do you want to manage?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinic_seats_10')));
    await tester.pumpAndSettle();
    expect(find.text('1,200 ETB / month'), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinic_seats_5')));
    await tester.pumpAndSettle();
    expect(find.text('600 ETB / month'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Review step shows the full calculation.
    expect(find.byKey(const Key('clinic_review_seats')), findsOneWidget);
    expect(find.text('120 ETB'), findsOneWidget);
    expect(find.byKey(const Key('clinic_review_total')), findsOneWidget);
    expect(find.text('600 ETB'), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinic_create_btn')));
    await tester.pumpAndSettle();

    final reg = server.bodies.firstWhere((b) => b.containsKey('organization'));
    expect(reg['seats'], 5);
    expect(reg.containsKey('price'), isFalse); // the client never sends a price or status

    // Payment: instructions + receipt reference; nothing is activated by the app.
    expect(find.byKey(const Key('clinic_payment_card')), findsOneWidget);
    expect(find.text('600 ETB'), findsWidgets);
    expect(find.textContaining('Telebirr 0911000000'), findsOneWidget);
    expect(find.text('Awaiting payment'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('registration is closed while the server has no seat price', (tester) async {
    await _size(tester, const Size(900, 1600));
    final (server, api) = _api();
    server.price = null;
    await tester.pumpWidget(MaterialApp(home: ClinicRegistrationScreen(api: api)));
    await tester.pumpAndSettle();
    await _enter(tester, 'Clinical organization name', 'ABC Clinical Center');
    await _enter(tester, 'Organization email', 'abc@clinic.test');
    await _enter(tester, 'Contact phone number', '0911223344');
    await _enter(tester, 'Organization address', 'Bole');
    await _enter(tester, "Administrator's full name", 'Dr Abebe');
    await _enter(tester, 'Administrator username', 'abebe.admin');
    await _enter(tester, 'Administrator email', 'abebe@abc.test');
    await _enter(tester, 'Password (8+ characters)', 'strong-pass-1');
    await _enter(tester, 'Confirm password', 'strong-pass-1');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.textContaining('pricing has not been published'), findsOneWidget);
  });

  testWidgets('clinical portal: overview, caregivers, invitations and invite flow', (tester) async {
    await _size(tester, const Size(1300, 1000));
    final (server, api) = _api();
    await tester.pumpWidget(MaterialApp(home: ClinicPortalScreen(api: api)));
    await tester.pumpAndSettle();

    // Sidebar has the 8 required sections.
    for (final k in ['overview', 'caregivers', 'invitations', 'seats', 'billing', 'activity', 'settings', 'profile']) {
      expect(find.byKey(Key('clinic_nav_$k')), findsOneWidget, reason: k);
    }
    expect(find.text('Purchased seats'), findsOneWidget);
    expect(find.text('Active caregivers'), findsOneWidget);
    expect(find.text('Available seats'), findsOneWidget);
    expect(find.text('Pending invitations'), findsOneWidget);
    expect(find.text('600 ETB'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clinic_nav_caregivers')));
    await tester.pumpAndSettle();
    expect(find.text('Hana Tesfaye'), findsOneWidget);
    expect(find.text('@hana'), findsOneWidget);
    expect(find.text('Activated'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clinic_nav_invitations')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_code_2')), findsOneWidget);
    expect(find.text('CLN-AAAA-BBBB-CCCC'), findsOneWidget);
    expect(find.byKey(const Key('clinic_issue_3')), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinic_issue_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_invite_confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_secret_code')), findsOneWidget);
    expect(find.text('CLN-NEWW-CODE-2345'), findsOneWidget);
    expect(server.requests, contains('POST /api/org/admin/seats/3/issue'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('clinical portal: suspending a caregiver asks first, then calls the server', (tester) async {
    await _size(tester, const Size(1300, 1000));
    final (server, api) = _api();
    await tester.pumpWidget(MaterialApp(home: ClinicPortalScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_nav_caregivers')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_member_menu_11')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspend access'));
    await tester.pumpAndSettle();
    expect(find.text('Suspend Hana Tesfaye?'), findsOneWidget);
    expect(server.requests.where((r) => r.contains('/members/')), isEmpty);
    await tester.tap(find.text('Suspend'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/org/admin/members/11'));
    expect(server.bodies.last['action'], 'suspend');
  });

  testWidgets('billing and activity pages render real server data; narrow screens use a drawer', (tester) async {
    await _size(tester, const Size(1300, 1000));
    final (_, api) = _api();
    await tester.pumpWidget(MaterialApp(home: ClinicPortalScreen(api: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_nav_billing')));
    await tester.pumpAndSettle();
    expect(find.text('Current subscription'), findsOneWidget);
    expect(find.byKey(const Key('clinic_bill_total')), findsOneWidget);
    expect(find.text('Payment history'), findsOneWidget);
    expect(find.text('Subscription started'), findsWidgets);
    await tester.tap(find.byKey(const Key('clinic_nav_activity')));
    await tester.pumpAndSettle();
    expect(find.text('Caregiver signed in'), findsOneWidget);

    await _size(tester, const Size(420, 900));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_nav_overview')), findsNothing); // collapsed into a drawer
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner Clinics section: confirm a submitted payment', (tester) async {
    await _size(tester, const Size(1300, 1000));
    final (server, api) = _api();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AdminClinicsView(api: api))));
    await tester.pumpAndSettle();
    expect(find.text('ABC Clinical Center'), findsOneWidget);
    expect(find.byKey(const Key('admin_clinic_waiting')), findsOneWidget);
    expect(find.textContaining('TXN-A-1001'), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_org_confirm_ORGTEST0001')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only confirm after you have seen this money arrive'), findsOneWidget);
    await tester.tap(find.text('Payment received'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/admin/orgs/ORGTEST0001/payments/7'));
    expect(server.bodies.last['action'], 'confirm');
  });
}
