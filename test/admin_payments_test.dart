import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/admin_payments_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fx(String name) =>
    jsonDecode(File('test/fixtures/clinic/$name.json').readAsStringSync()) as Map<String, dynamic>;

class _Server implements HttpClientAdapter {
  final posts = <Map<String, dynamic>>[];
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final h = {Headers.contentTypeHeader: ['application/json']};
    Map<String, dynamic> body;
    if (o.method == 'POST') {
      posts.add({'path': o.path, 'data': o.data});
      body = {'ok': true};
    } else {
      body = switch (o.path) {
        '/api/admin/billing/payments' => _fx('admin_billing_payments_pending'),
        '/api/admin/orgs' => {'organizations': [], 'awaiting_review': 0},
        '/api/admin/clinic-settings' => _fx('admin_clinic_settings'),
        _ => {},
      };
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: h);
  }

  @override
  void close({bool force = false}) {}
}

Future<_Server> _pump(WidgetTester tester, Widget Function(AccountApi) view) async {
  tester.view.physicalSize = const Size(1000, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server();
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: view(api))));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

void main() {
  testWidgets('owner sees submitted receipts and confirms one', (tester) async {
    final server = await _pump(tester, (api) => AdminPaymentsView(api: api));
    expect(find.textContaining('waiting for your review'), findsOneWidget);
    expect(find.text('Meron'), findsOneWidget);
    expect(find.textContaining('CBE778899'), findsOneWidget);
    await tester.tap(find.byKey(const Key('admin_user_pay_2_confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm payment'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(server.posts.single['path'], '/api/admin/billing/payments/2');
    expect(server.posts.single['data'], {'action': 'confirm'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner edits pricing: standard 1200, yearly = 10 months, methods listed',
      (tester) async {
    final server = await _pump(tester, (api) => AdminPricingView(api: api));
    expect(find.byKey(const Key('admin_price_personal')), findsOneWidget);
    expect(find.textContaining('Yearly = 12,000 ETB'), findsOneWidget);
    expect(find.byKey(const Key('admin_method_telebirr')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('admin_pricing_save')));
    await tester.tap(find.byKey(const Key('admin_pricing_save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final sent = server.posts.single['data'] as Map;
    expect(sent['personal_price_birr'], 1200);
    expect(sent['yearly_months_charged'], 10);
    expect((sent['payment_methods'] as List).length, greaterThanOrEqualTo(5));
    expect(tester.takeException(), isNull);
  });
}
