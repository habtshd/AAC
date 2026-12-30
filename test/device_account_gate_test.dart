import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/device_account_gate.dart';

/// An [AccountApi] whose server is a closure, so no network is used.
AccountApi _api(
  Future<Response<dynamic>> Function(RequestOptions) handler,
) {
  final dio = Dio(BaseOptions(baseUrl: 'https://aac.test'));
  dio.interceptors.add(InterceptorsWrapper(
    onRequest: (options, h) async {
      final res = await handler(options);
      if ((res.statusCode ?? 200) >= 400) {
        h.reject(DioException(
          requestOptions: options,
          response: res,
          type: DioExceptionType.badResponse,
        ));
      } else {
        h.resolve(res);
      }
    },
  ));
  return AccountApi(dio: dio);
}

Response<dynamic> _json(RequestOptions o, Object body, [int status = 200]) =>
    Response<dynamic>(requestOptions: o, statusCode: status, data: body);

void main() {
  const pending = DeviceAccountStatus(
    confirmed: false,
    displayName: 'Caregiver 001',
    username: 'caregiver_001',
    tempCode: '123456',
  );

  testWidgets('the start-up offer appears once, then never again',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var calls = 0;
    final api = _api((o) async {
      calls++;
      return _json(o, {
        'state': 'pending',
        'temp_code': '123456',
        'account': {'display_name': 'Caregiver 001', 'username': 'caregiver_001'},
      });
    });
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const Scaffold();
    })));

    offerDeviceAccount(context, api);
    await tester.pumpAndSettle();
    expect(find.text('Finish your account'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    offerDeviceAccount(context, api); // next app start
    await tester.pumpAndSettle();
    expect(find.text('Finish your account'), findsNothing);
    expect(calls, 1);
  });

  testWidgets('shows the finish-account form with prefilled name and username',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DeviceAccountDialog(
            api: _api((o) async => _json(o, {})), status: pending),
      ),
    ));
    expect(find.text('Finish your account'), findsOneWidget);
    expect(
      find.textContaining(
          'Enter the phone number registered on your Telegram'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Caregiver 001'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'caregiver_001'), findsOneWidget);
  });

  testWidgets('saving sends the temporary code and the new credentials',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    RequestOptions? sent;
    final api = _api((o) async {
      sent = o;
      return _json(o, {
        'token': 'tok',
        'account': {
          'id': 'AC1',
          'phone': '+251912345678',
          'role': 'caregiver',
          'status': 'active',
          'display_name': 'Amare',
          'created_at': 1,
          'username': 'amare_k',
        },
      });
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DeviceAccountDialog(api: api, status: pending)),
    ));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Amare');
    await tester.enterText(fields.at(1), '0912345678');
    await tester.enterText(fields.at(2), 'amare_k');
    await tester.enterText(fields.at(3), 'secret-123');
    await tester.enterText(fields.at(4), 'secret-123');
    await tester.tap(find.text('Save account'));
    await tester.pumpAndSettle();

    expect(sent?.path, '/api/device/confirm');
    expect(sent?.data, {
      'temp_code': '123456',
      'display_name': 'Amare',
      'username': 'amare_k',
      'phone': '0912345678',
      'password': 'secret-123',
    });
    expect(find.text('Your account is ready'), findsOneWidget);
  });

  testWidgets('mismatched passwords are rejected before anything is sent',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var calls = 0;
    final api = _api((o) async {
      calls++;
      return _json(o, {});
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DeviceAccountDialog(api: api, status: pending)),
    ));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '0912345678');
    await tester.enterText(fields.at(3), 'secret-123');
    await tester.enterText(fields.at(4), 'secret-124');
    await tester.tap(find.text('Save account'));
    await tester.pumpAndSettle();
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('a server refusal (username taken) is shown and the dialog stays',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final api = _api((o) async => _json(
        o, {'error': 'That username is already taken. Choose another.'}, 409));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: DeviceAccountDialog(api: api, status: pending)),
    ));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '0912345678');
    await tester.enterText(fields.at(3), 'secret-123');
    await tester.enterText(fields.at(4), 'secret-123');
    await tester.tap(find.text('Save account'));
    await tester.pumpAndSettle();
    expect(find.text('That username is already taken. Choose another.'),
        findsOneWidget);
    expect(find.text('Finish your account'), findsOneWidget);
  });
}
