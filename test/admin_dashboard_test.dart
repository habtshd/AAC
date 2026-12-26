import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/admin_dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Serves the admin API shapes the portal expects, so the screens can be
/// exercised without a server. Shapes mirror worker/admin.js.
class _FakeServer implements HttpClientAdapter {
  final List<String> requests = [];
  int livePolls = 0;
  bool forbidden = false;

  static Map<String, dynamic> user(String id, String name, String tier,
          {String status = 'active', int daysLeft = 12}) =>
      {
        'id': id,
        'name': name,
        'phone': '***${id.substring(id.length - 3)}',
        'role': 'caregiver',
        'status': status,
        'locked': false,
        'tier': tier,
        'created_at': DateTime.now().millisecondsSinceEpoch - 86400000,
        'last_login_at': DateTime.now().millisecondsSinceEpoch - 3600000,
        'last_seen_at': DateTime.now().millisecondsSinceEpoch - 60000,
        'last_active_at': DateTime.now().millisecondsSinceEpoch - 60000,
        'online': true,
        'subscription': tier == 'free'
            ? null
            : {
                'plan': tier == 'trial' ? 'pro_trial' : 'pro_monthly',
                'status': 'active',
                'started_at': DateTime.now().millisecondsSinceEpoch - 86400000,
                'expires_at': DateTime.now().millisecondsSinceEpoch + daysLeft * 86400000,
                'days_left': daysLeft,
                'amount_birr': tier == 'pro' ? 499 : 0,
                'payment': tier == 'pro' ? 'reference_recorded' : 'free_trial',
              },
      };

  static const counts = {
    'total': 7,
    'active_accounts': 6,
    'active_30d': 5,
    'pending': 1,
    'suspended': 1,
    'locked': 0,
    'new_today': 2,
    'new_week': 3,
    'new_month': 5,
    'online': 2,
    'pro': 2,
    'trial': 1,
    'free': 4,
  };

  Map<String, dynamic>? route(RequestOptions o) {
    final p = o.path;
    final day = DateTime.now().millisecondsSinceEpoch ~/ 86400000;
    if (p == '/api/admin/live') {
      livePolls++;
      return {
        'now': DateTime.now().millisecondsSinceEpoch,
        'counts': counts,
        'new_users': livePolls >= 2 ? [user('ACNEW001', 'Newly Registered', 'free')] : [],
        'audit_latest_id': livePolls,
        'audit_changed': false,
      };
    }
    if (p == '/api/admin/overview') {
      return {
        'now': DateTime.now().millisecondsSinceEpoch,
        'counts': counts,
        'registrations_30d': [
          for (var i = 0; i < 30; i++) {'day': day - 29 + i, 'count': i % 4},
        ],
        'anonymous_devices': 3,
      };
    }
    if (p == '/api/admin/users') {
      final tab = o.queryParameters['tab'] ?? 'all';
      final all = [
        user('ACPRO001', 'Pro Paula', 'pro'),
        user('ACTRIAL02', 'Trial Tom', 'trial', daysLeft: 2),
        user('ACFREE003', 'Free Fran', 'free'),
        user('ACPEND004', 'Pending Pat', 'free', status: 'pending'),
      ];
      if (livePolls >= 2) all.insert(0, user('ACNEW001', 'Newly Registered', 'free'));
      final rows = tab == 'all' ? all : all.where((u) => u['tier'] == tab).toList();
      return {'total': rows.length, 'page': 1, 'page_size': 25, 'users': rows};
    }
    if (p.startsWith('/api/admin/users/')) {
      final u = user('ACTRIAL02', 'Trial Tom', 'trial', daysLeft: 2);
      u['phone'] = '+251911000002';
      return {
        'user': u,
        'history': [
          {
            'at': DateTime.now().millisecondsSinceEpoch,
            'plan': 'pro_trial',
            'status': 'active',
            'expires_at': DateTime.now().millisecondsSinceEpoch,
            'amount_birr': 0,
            'by_admin': false,
            'event': 'started',
          }
        ],
        'stats': {
          'sessions': 4,
          'failed_logins': 1,
          'active_days': 3,
          'first_active_day': DateTime.now().millisecondsSinceEpoch,
          'last_active_day': DateTime.now().millisecondsSinceEpoch,
          'usage': {'custom_words': 5, 'categories': 2, 'favorites': null, 'folders': 0, 'shared_items': 1},
        },
        'device_limit': 2,
        'devices': [
          {
            'id': 7,
            'name': 'Chrome on Windows',
            'first_seen_at': DateTime.now().millisecondsSinceEpoch,
            'last_seen_at': DateTime.now().millisecondsSinceEpoch,
            'current': false,
          }
        ],
        'activity': [
          {'id': '1', 'at': DateTime.now().millisecondsSinceEpoch, 'actor_id': 'ACTRIAL02', 'target': 'ACTRIAL02', 'action': 'login_ok', 'detail': ''},
        ],
      };
    }
    if (p == '/api/admin/activity') {
      return {
        'total': 2,
        'page': 1,
        'page_size': 30,
        'entries': [
          {
            'id': '2',
            'at': DateTime.now().millisecondsSinceEpoch,
            'actor_id': 'ACADMIN01',
            'actor_name': 'Owner',
            'target': 'ACTRIAL02',
            'target_name': 'Trial Tom',
            'action': 'admin_extend',
            'detail': 'pro_trial +10 days',
            'category': 'subscription',
          },
          {
            'id': 'h1',
            'at': DateTime.now().millisecondsSinceEpoch,
            'actor_id': '',
            'actor_name': '',
            'target': 'ACPRO001',
            'target_name': 'Pro Paula',
            'action': 'subscription_purchased',
            'detail': 'pro_monthly',
            'category': 'subscription',
          },
        ],
      };
    }
    if (p == '/api/admin/analytics') {
      return {
        'range': {'from_day': day - 6, 'to_day': day},
        'counts': counts,
        'daily': [
          for (var i = 0; i < 7; i++)
            {
              'day': day - 6 + i,
              'registrations': i % 3,
              'total_accounts': 4 + i,
              'active_users': i,
              'logins': i + 1,
            },
        ],
        'weekly_active': [
          {'week_start_day': day - 3, 'users': 4}
        ],
        'monthly_active': [
          {'month': '2026-12', 'users': 5}
        ],
        'active_now': {'dau': 2, 'wau': 4, 'mau': 5},
        'activity_tracking_since': DateTime.now().millisecondsSinceEpoch - 5 * 86400000,
        'retention': {
          'd1': {'eligible': 4, 'retained': 3},
          'd7': {'eligible': 0, 'retained': 0},
          'd30': {'eligible': 0, 'retained': 0},
        },
        'retention_cohorts': <Object>[],
        'conversion': {
          'total_accounts': 7,
          'ever_paid': 2,
          'ever_trial': 3,
          'trial_to_paid': 1,
          'history_since': DateTime.now().millisecondsSinceEpoch,
        },
        'pro_plans': [
          {'plan': 'pro_monthly', 'count': 2}
        ],
      };
    }
    if (p == '/api/admin/devices') {
      return {
        'total': 1,
        'page': 1,
        'page_size': 25,
        'totals': {
          'total': 4,
          'without_account': 1,
          'active': 3,
          'active_days': 30,
          'converted': 2,
          'confirmed': 1,
          'pending': 1,
        },
        'devices': [
          {
            'id': 'UA0042',
            'created_at': DateTime.now().millisecondsSinceEpoch,
            'account_type': 'caregiver',
            'name': '',
            'migrated': false,
            'first_seen': DateTime.now().millisecondsSinceEpoch,
            'last_activity': DateTime.now().millisecondsSinceEpoch,
            'conversion': 'confirmed',
            'username': 'amare_k',
            'converted_at': DateTime.now().millisecondsSinceEpoch,
            'images': 3,
            'custom_words': 3,
            'categories': null,
            'favorites': 0,
          }
        ],
      };
    }
    if (p == '/api/admin/app-info') {
      return {
        'app': {'name': 'Ethiopian AAC', 'description': 'AAC app'},
        'counts': counts,
        'first_registration_at': DateTime.now().millisecondsSinceEpoch,
        'latest_registration_at': DateTime.now().millisecondsSinceEpoch,
        'anonymous_devices': 3,
        'subscription_records': 3,
        'activity_tracking_since': null,
        'health': [
          {'name': 'Database (Neon Postgres)', 'ok': true, 'detail': '12 ms round trip'},
          {'name': 'Media storage (Neon S3)', 'ok': false, 'detail': 'Not configured'},
        ],
        'system_events': <Object>[],
      };
    }
    return null;
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.path}');
    final headers = {
      Headers.contentTypeHeader: ['application/json'],
    };
    if (forbidden) {
      return ResponseBody.fromString(jsonEncode({'error': 'Admin access required.'}), 403, headers: headers);
    }
    final body = route(options);
    if (body == null) {
      return ResponseBody.fromString(jsonEncode({'error': 'not found'}), 404, headers: headers);
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: headers);
  }

  @override
  void close({bool force = false}) {}
}

Future<_FakeServer> _pump(WidgetTester tester, Size size, {bool forbidden = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _FakeServer()..forbidden = forbidden;
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(MaterialApp(home: AdminDashboardScreen(api: api)));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

void main() {
  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Ethiopian AAC',
      packageName: 'et.aac.ethiopian_aac',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
  });

  testWidgets('overview shows live counts and a sidebar on desktop', (tester) async {
    await _pump(tester, const Size(1280, 900));
    expect(find.text('Registered users'), findsOneWidget);
    expect(find.text('7'), findsWidgets);
    expect(find.text('PRO users'), findsOneWidget);
    expect(find.text('Application Information'), findsOneWidget); // sidebar entry
    expect(find.text('Recent activity'), findsOneWidget);
    expect(find.text('Admin extend'), findsNothing); // uses readable labels
    expect(find.text('Subscription extended by admin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('users table, tabs, search box and detail dialog', (tester) async {
    final server = await _pump(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const Key('admin_nav_users')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Pro Paula'), findsOneWidget);
    expect(find.text('Trial Tom'), findsOneWidget);
    expect(find.byKey(const Key('admin_user_search')), findsOneWidget);
    expect(find.byKey(const Key('admin_pending_banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_nav_trial')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Trial Tom'), findsOneWidget);
    expect(find.text('Pro Paula'), findsNothing);
    expect(find.text('Ending soon'), findsOneWidget);
    expect(server.requests.any((r) => r.contains('/api/admin/users')), isTrue);

    await tester.tap(find.text('Trial Tom'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Personal information'), findsOneWidget);
    expect(find.text('+251911000002'), findsOneWidget); // full phone only in detail
    expect(find.text('Subscription history'), findsOneWidget);
    expect(find.byKey(const Key('admin_extend_btn')), findsOneWidget);
    expect(find.byKey(const Key('admin_delete_ACTRIAL02')), findsOneWidget);
    expect(find.byKey(const Key('admin_grant_pro_ACTRIAL02')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('admin_device_remove_7')));
    await tester.tap(find.byKey(const Key('admin_device_remove_7')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(server.requests, contains('POST /api/admin/users/ACTRIAL02/devices/7/remove'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('analytics, activity and info pages render', (tester) async {
    // Tall enough for the whole sidebar (it scrolls on shorter windows).
    await _pump(tester, const Size(1280, 1000));
    await tester.tap(find.byKey(const Key('admin_nav_analytics')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Daily active users'), findsWidgets);
    expect(find.text('Trial → PRO conversion'), findsOneWidget);
    expect(find.text('Not enough data'), findsWidgets); // d7 / d30 not measurable yet

    await tester.tap(find.byKey(const Key('admin_nav_activity')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Subscription purchased'), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_nav_info')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('System health'), findsOneWidget);
    expect(find.text('Media storage (Neon S3)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no-account devices are listed with their conversion status', (tester) async {
    await _pump(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const Key('admin_nav_devices')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('No-Account Devices'), findsWidgets);
    expect(find.text('UA0042'), findsOneWidget);
    expect(find.text('Identified devices'), findsOneWidget);
    expect(find.text('Converted to accounts'), findsOneWidget);
    expect(find.text('amare_k'), findsOneWidget);
    expect(find.text('Confirmed'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new registration produces a notification without reloading', (tester) async {
    await _pump(tester, const Size(1280, 900));
    await tester.tap(find.byKey(const Key('admin_nav_users')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Newly Registered'), findsNothing);

    await tester.pump(const Duration(seconds: 11)); // next /live poll
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('admin_new_user_toast')), findsOneWidget);
    expect(find.text('Newly Registered'), findsWidgets); // inserted into the table
    await tester.pumpAndSettle(const Duration(seconds: 12));
  });

  testWidgets('tablet and phone layouts do not overflow', (tester) async {
    await _pump(tester, const Size(820, 1100));
    expect(find.byKey(const Key('admin_nav_users')), findsOneWidget); // icon rail
    await tester.tap(find.byKey(const Key('admin_nav_users')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('admin_nav_users')), findsNothing); // collapsed into drawer
    expect(tester.takeException(), isNull);
  });

  testWidgets('a non-admin sees an error, not data', (tester) async {
    await _pump(tester, const Size(1280, 900), forbidden: true);
    expect(find.text('Admin access required.'), findsWidgets);
    expect(find.text('Registered users'), findsNothing);
  });
}
