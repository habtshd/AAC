import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/clinic_portal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves responses captured from the real worker (test/fixtures/clinic, made
/// by running worker/clinic.js against a local Postgres), so the portal is
/// tested against the shapes the server really sends.
Map<String, dynamic> _fx(String name) =>
    jsonDecode(File('test/fixtures/clinic/$name.json').readAsStringSync())
        as Map<String, dynamic>;

class _FakeServer implements HttpClientAdapter {
  _FakeServer({this.pending = false});
  final bool pending;
  final List<String> requests = [];
  final List<Map<String, dynamic>> posts = [];

  Map<String, dynamic>? route(RequestOptions o) {
    final p = o.path;
    if (p == '/api/org/me') return _fx(pending ? 'me_pending' : 'me');
    if (p == '/api/org/admin/overview') return _fx(pending ? 'overview_pending' : 'overview');
    if (p == '/api/org/admin/seats') return _fx('seats');
    if (p == '/api/org/admin/billing') return _fx(pending ? 'billing_pending' : 'billing');
    if (p == '/api/org/admin/activity') return _fx('activity');
    if (o.method == 'POST') {
      posts.add({'path': p, 'data': o.data});
      if (p.endsWith('/reset_access') || (o.data is Map && o.data['action'] == 'reset_access')) {
        return {'ok': true, 'code': 'RST-ABCD-EFGH-JKLM', 'expires_at': 1};
      }
      if (p.endsWith('/revoke')) return {'ok': true};
      if (p.endsWith('/issue')) return {'seat_no': 3, 'code': 'CLN-NEW1-NEW2-NEW3'};
      if (p == '/api/org/admin/billing/seats') {
        return {..._fx('billing'), 'outcome': 'payment_required'};
      }
      return {'ok': true};
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.path}');
    final headers = {
      Headers.contentTypeHeader: ['application/json'],
    };
    final body = route(options);
    if (body == null) {
      return ResponseBody.fromString(jsonEncode({'error': 'not found'}), 404, headers: headers);
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

Future<_FakeServer> _pump(WidgetTester tester, Size size, {bool pending = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _FakeServer(pending: pending);
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(MaterialApp(home: ClinicPortalScreen(api: api)));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

Future<void> _nav(WidgetTester tester, String id) async {
  final (section, tabLabel) = switch (id) {
    'caregivers' => ('team', 'Caregivers'),
    'codes' => ('team', 'Access Codes'),
    'seats' => ('team', 'Seats'),
    'settings' => ('settings', 'Organization'),
    'profile' => ('settings', 'Profile'),
    'activity' => ('settings', 'Activity'),
    _ => (id, null),
  };
  await tester.tap(find.byKey(Key('clinic_nav_$section')));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  if (tabLabel != null) {
    await tester.tap(find.widgetWithText(Tab, tabLabel));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('sidebar lists the portal sections and overview shows real numbers',
      (tester) async {
    await _pump(tester, const Size(1280, 900));
    for (final label in const [
      'Overview',
      'Team & Seats',
      'Billing',
      'Settings',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('ABC Clinical Center'), findsWidgets);
    expect(find.text('Purchased seats'), findsOneWidget);
    expect(find.text('Active caregivers'), findsOneWidget);
    expect(find.text('Available seats'), findsOneWidget);
    expect(find.text('Pending invitations'), findsOneWidget);
    expect(find.text('6,000 ETB'), findsWidgets); // 5 seats x 1,200 from the server
    expect(tester.takeException(), isNull);
  });

  testWidgets('caregivers table shows members, statuses and manage actions', (tester) async {
    final server = await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'caregivers');
    expect(find.text('Sara Tesfaye'), findsOneWidget);
    expect(find.text('Dawit Alemu'), findsOneWidget);
    expect(find.text('Suspended'), findsWidgets);
    expect(find.text('Assigned'), findsWidgets);

    await tester.tap(find.byKey(const Key('clinic_filter_suspended')));
    await tester.pumpAndSettle();
    expect(find.text('Dawit Alemu'), findsOneWidget);
    expect(find.text('Sara Tesfaye'), findsNothing);

    await tester.tap(find.byKey(const Key('clinic_filter_all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_member_menu_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspend access'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspend').last);
    await tester.pumpAndSettle();
    expect(server.posts.any((p) => (p['data'] as Map?)?['action'] == 'suspend'), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide screens show the caregiver table with the manage menu on screen',
      (tester) async {
    await _pump(tester, const Size(1800, 900));
    await _nav(tester, 'caregivers');
    expect(find.byKey(const Key('clinic_caregiver_table')), findsOneWidget);
    expect(find.text('Activated'), findsWidgets);
    final menu = tester.getCenter(find.byKey(const Key('clinic_member_menu_1')));
    expect(menu.dx, lessThan(1800));
    expect(tester.takeException(), isNull);
  });

  testWidgets('access codes: unused codes can be copied and revoked, used ones are cleared',
      (tester) async {
    final server = await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'codes');
    expect(find.textContaining('CLN-'), findsWidgets);
    expect(find.byKey(const Key('clinic_copy_all')), findsOneWidget);
    expect(find.textContaining('code used and cleared'), findsWidgets);

    await tester.tap(find.byKey(const Key('clinic_revoke_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revoke code'));
    await tester.pumpAndSettle();
    expect(server.posts.any((p) => (p['path'] as String).endsWith('/revoke')), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seat management shows every seat and the capacity dialog previews cost',
      (tester) async {
    await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'seats');
    expect(find.byKey(const Key('clinic_seat_1')), findsOneWidget);
    expect(find.byKey(const Key('clinic_seat_5')), findsOneWidget);

    await tester.tap(find.byKey(const Key('clinic_change_seats')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('clinic_seats_plus')));
    await tester.pumpAndSettle();
    expect(find.textContaining('rest of your current month (up to 1,200 ETB)'), findsOneWidget);
    expect(find.textContaining('7,200 ETB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('billing shows plan, total and payment history', (tester) async {
    await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'billing');
    expect(find.byKey(const Key('clinic_billing_seats')), findsOneWidget);
    expect(find.byKey(const Key('clinic_billing_total')), findsOneWidget);
    expect(find.text('PAYMENT HISTORY'), findsOneWidget);
    expect(find.text('Cancel subscription'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unpaid organization sees a payment card and no access codes', (tester) async {
    final server = await _pump(tester, const Size(1280, 900), pending: true);
    expect(find.byKey(const Key('clinic_status_notice')), findsOneWidget);
    await _nav(tester, 'billing');
    expect(find.byKey(const Key('clinic_payment_card')), findsOneWidget);
    expect(find.byKey(const Key('clinic_payment_instructions')), findsOneWidget);
    // The server's payment methods are offered; the receipt carries the choice.
    expect(find.byKey(const Key('pay_method_telebirr')), findsOneWidget);
    expect(find.byKey(const Key('pay_method_cbe_transfer')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pay_method_cbe_transfer')));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'FT24XYZ789');
    await tester.ensureVisible(find.text('Submit receipt'));
    await tester.tap(find.text('Submit receipt'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final sent = server.posts.lastWhere((p) => '${p['path']}'.endsWith('/reference'));
    expect(sent['data'], {'reference': 'FT24XYZ789', 'method': 'cbe_transfer'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('starting a payment offers monthly and yearly with the saving', (tester) async {
    final server = await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'billing');
    await tester.ensureVisible(find.text('Pay next month early'));
    await tester.tap(find.text('Pay next month early'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan_cycle_monthly')), findsOneWidget);
    expect(find.byKey(const Key('plan_cycle_yearly')), findsOneWidget);
    // 5 seats: 5 x 1,200 monthly; 5 x 12,000 yearly (10 months charged).
    expect(find.text('6,000 ETB'), findsWidgets);
    expect(find.text('60,000 ETB'), findsOneWidget);
    expect(find.textContaining('2 months free'), findsOneWidget);
    await tester.tap(find.byKey(const Key('plan_cycle_yearly')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('clinic_checkout_confirm')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final sent = server.posts.lastWhere((p) => p['path'] == '/api/org/admin/billing/checkout');
    expect(sent['data'], {'billing_cycle': 'yearly'});
  });

  testWidgets('activity, settings and profile pages render', (tester) async {
    await _pump(tester, const Size(1280, 900));
    await _nav(tester, 'activity');
    expect(find.text('Organization registered'), findsOneWidget);
    await _nav(tester, 'settings');
    expect(find.text('Save changes'), findsOneWidget);
    await _nav(tester, 'profile');
    expect(find.text('Clinical Administrator'), findsWidgets);
    expect(find.text('Change password'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone layout uses a drawer and does not overflow', (tester) async {
    await _pump(tester, const Size(390, 800));
    expect(find.byKey(const Key('clinic_nav_overview')), findsNothing); // drawer closed
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clinic_nav_team')), findsOneWidget);
    await tester.tap(find.byKey(const Key('clinic_nav_team')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Sara Tesfaye'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
