import 'package:dio/dio.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/ui/account_devices_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AccountApi _api(Object Function(RequestOptions o) answer, List<String> calls) {
  final dio = Dio(BaseOptions(baseUrl: 'https://aac.test'));
  dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
    calls.add('${o.method} ${o.path}');
    h.resolve(Response<dynamic>(
        requestOptions: o, statusCode: 200, data: answer(o)));
  }));
  return AccountApi(dio: dio);
}

void main() {
  tearDown(() => writeAuthToken(null));

  testWidgets('lists devices and removes another one after confirming',
      (tester) async {
    final calls = <String>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    Map<String, Object> device(int id, String name, bool current) =>
        {'id': id, 'name': name, 'last_seen_at': now, 'current': current};
    final api = _api(
        (o) => {
              'limit': 2,
              'removals_left': o.method == 'POST' ? 1 : 2,
              'devices': [
                device(1, 'Chrome on Windows', true),
                if (o.method == 'GET') device(2, 'Installed app', false),
              ],
            },
        calls);
    bool? changed;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => changed =
              await showAccountDevicesDialog(c, api, (en, am, om, ti) => en),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Chrome on Windows'), findsOneWidget);
    expect(find.byKey(const Key('device_remove_1')), findsNothing);

    await tester.tap(find.byKey(const Key('device_remove_2')));
    await tester.pumpAndSettle();
    expect(calls, ['GET /api/auth/devices'], reason: 'asks first');
    await tester.tap(find.byKey(const Key('device_remove_confirm')));
    await tester.pumpAndSettle();
    expect(calls.last, 'POST /api/auth/devices/2/remove');
    expect(find.text('Installed app'), findsNothing);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(changed, isTrue);
    expect(tester.takeException(), isNull);
  });

  test('changing the PIN keeps this device signed in', () async {
    writeAuthToken('old');
    await _api((_) => {'ok': true, 'token': 'new'}, [])
        .changePin('111111', '222222');
    expect(readAuthToken(), 'new');
  });

  test('a removed device drops its saved PRO plan', () async {
    final now = DateTime.now().toUtc();
    final service = SubscriptionService(InMemoryRepository(const [], const [], const []));
    final pro = await service.applyPlan({
      'plan': 'pro',
      'server_now': now.millisecondsSinceEpoch,
      'paid_until': now.add(const Duration(days: 90)).millisecondsSinceEpoch,
    });
    expect(pro.isPro, isTrue);
    final after = await service.applyPlan({
      'removed': true,
      'plan': 'free_ended',
      'server_now': now.millisecondsSinceEpoch,
    });
    expect(after.isPro, isFalse);
  });
}
