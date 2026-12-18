import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/ui/admin_feedback_view.dart';
import 'package:ethiopian_aac/ui/admin_widgets.dart';
import 'package:ethiopian_aac/ui/feedback_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server implements HttpClientAdapter {
  _Server({this.fail});
  final String? fail;
  final posts = <Map<String, dynamic>>[];
  final gets = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final h = {Headers.contentTypeHeader: ['application/json']};
    if (fail != null && o.method == 'POST') {
      return ResponseBody.fromString(jsonEncode({'error': fail}), 429, headers: h);
    }
    if (o.method == 'POST') {
      posts.add({'path': o.path, 'data': o.data});
      return ResponseBody.fromString(jsonEncode({'ok': true}), 201, headers: h);
    }
    gets.add({'path': o.path, 'query': o.queryParameters});
    return ResponseBody.fromString(
        jsonEncode({
          'items': [
            {
              'id': 7,
              'category': 'problem',
              'rating': 2,
              'message': 'The Amharic voice is too quiet',
              'status': 'new',
              'admin_note': '',
              'app_version': '1.0.1',
              'created_at': 1700000000000,
              'sender': {'kind': 'account', 'id': 'AC1', 'name': 'Selam', 'role': 'caregiver', 'phone': '***002'},
            },
            {
              'id': 8,
              'category': 'praise',
              'rating': null,
              'message': 'Great app for my son',
              'status': 'resolved',
              'admin_note': 'Thanked',
              'app_version': '',
              'created_at': 1700000100000,
              'sender': {'kind': 'device', 'id': 'UA0042', 'name': '', 'role': 'device', 'phone': ''},
            },
          ],
          'total': 2,
          'page': 0,
          'page_size': 25,
          'counts': {'all': 2, 'new': 1, 'read': 0, 'resolved': 1, 'rated': 1, 'average_rating': 2},
        }),
        200,
        headers: h);
  }

  @override
  void close({bool force = false}) {}
}

Future<_Server> _pump(WidgetTester tester, Widget Function(AccountApi) view, {String? fail}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server(fail: fail);
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: view(api))));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

void main() {
  testWidgets('user sends feedback with a category, rating and message', (tester) async {
    final server = await _pump(tester, (api) => FeedbackView(api: api));
    await tester.tap(find.byKey(const Key('feedback_category_problem')));
    await tester.tap(find.byKey(const Key('feedback_rating_4')));
    await tester.enterText(find.byKey(const Key('feedback_message')), '  The voice is too quiet  ');
    await tester.tap(find.byKey(const Key('feedback_send')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final sent = server.posts.single;
    expect(sent['path'], '/api/auth/feedback');
    final data = sent['data'] as Map;
    expect(data['category'], 'problem');
    expect(data['rating'], 4);
    expect(data['message'], 'The voice is too quiet');
    expect(find.byKey(const Key('feedback_sent')), findsOneWidget);
    // The form is cleared for the next message.
    expect(tester.widget<TextField>(find.byKey(const Key('feedback_message'))).controller!.text, '');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a too-short message is stopped before it is sent', (tester) async {
    final server = await _pump(tester, (api) => FeedbackView(api: api));
    await tester.enterText(find.byKey(const Key('feedback_message')), 'hi');
    await tester.tap(find.byKey(const Key('feedback_send')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(server.posts, isEmpty);
    expect(find.byKey(const Key('feedback_error')), findsOneWidget);
  });

  testWidgets('a server refusal is shown and the message is kept', (tester) async {
    await _pump(tester, (api) => FeedbackView(api: api), fail: 'Please try again later.');
    await tester.enterText(find.byKey(const Key('feedback_message')), 'Please add more words');
    await tester.tap(find.byKey(const Key('feedback_send')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Please try again later.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('feedback_message'))).controller!.text,
        'Please add more words');
  });

  testWidgets('owner reads the inbox and marks a message resolved', (tester) async {
    late AdminLive live;
    final server = await _pump(tester, (api) {
      live = AdminLive(api);
      return AdminFeedbackView(api: api, live: live);
    });
    addTearDown(() => live.dispose());
    expect(find.text('Selam'), findsOneWidget);
    expect(find.text('The Amharic voice is too quiet'), findsOneWidget);
    expect(find.text('UA0042'), findsOneWidget); // device sender falls back to its ID
    expect(find.textContaining('1 unread'), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_feedback_7_resolve')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final post = server.posts.first;
    expect(post['path'], '/api/admin/feedback/7');
    expect(post['data'], {'action': 'update', 'status': 'resolved'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('owner deletes a message only after confirming', (tester) async {
    late AdminLive live;
    final server = await _pump(tester, (api) {
      live = AdminLive(api);
      return AdminFeedbackView(api: api, live: live);
    });
    addTearDown(() => live.dispose());
    await tester.tap(find.byKey(const Key('admin_feedback_7_delete')));
    await tester.pumpAndSettle();
    expect(server.posts, isEmpty);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(server.posts.single['data'], {'action': 'delete'});
  });
}
