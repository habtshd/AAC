import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/tts_service.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/feedback_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server implements HttpClientAdapter {
  _Server({this.failStatus, this.failMessage});
  final int? failStatus;
  final String? failMessage;
  final posts = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final h = {Headers.contentTypeHeader: ['application/json']};
    posts.add({'path': o.path, 'data': o.data});
    if (failStatus != null) {
      return ResponseBody.fromString(jsonEncode({'error': failMessage}), failStatus!, headers: h);
    }
    return ResponseBody.fromString(jsonEncode({'ok': true}), 201, headers: h);
  }

  @override
  void close({bool force = false}) {}
}

Future<_Server> _open(
  WidgetTester tester, {
  String language = 'en',
  bool highContrast = false,
  int? failStatus,
  String? failMessage,
}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server(failStatus: failStatus, failMessage: failMessage);
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: ElevatedButton(
            key: const Key('open'),
            onPressed: () => showFeedbackSheet(context,
                language: language, highContrast: highContrast, api: api),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('feedback_sheet')), findsOneWidget);
  return server;
}

Map<String, dynamic> _body(Map<String, dynamic> post) {
  final d = post['data'];
  return d is String ? jsonDecode(d) as Map<String, dynamic> : Map<String, dynamic>.from(d as Map);
}

void main() {
  testWidgets('sends category, rating and trimmed message, then thanks', (tester) async {
    final server = await _open(tester);

    await tester.tap(find.byKey(const Key('feedback_sheet_rating_4')));
    await tester.tap(find.byKey(const Key('feedback_sheet_category_problem')));
    await tester.enterText(find.byKey(const Key('feedback_sheet_message')), '  The voice is too quiet  ');
    await tester.pump();
    await tester.tap(find.byKey(const Key('feedback_sheet_send')));
    await tester.pumpAndSettle();

    expect(server.posts, hasLength(1));
    expect(server.posts.single['path'], '/api/auth/feedback');
    final body = _body(server.posts.single);
    expect(body['category'], 'problem');
    expect(body['rating'], 4);
    expect(body['message'], 'The voice is too quiet');

    expect(find.byKey(const Key('feedback_sheet_thanks')), findsOneWidget);
    expect(find.byKey(const Key('feedback_sheet_send')), findsNothing);

    await tester.tap(find.byKey(const Key('feedback_sheet_done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback_sheet')), findsNothing);
  });

  testWidgets('tapping the same star again clears the rating', (tester) async {
    final server = await _open(tester);
    await tester.tap(find.byKey(const Key('feedback_sheet_rating_3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('feedback_sheet_rating_3')));
    await tester.enterText(find.byKey(const Key('feedback_sheet_message')), 'Nice app overall');
    await tester.tap(find.byKey(const Key('feedback_sheet_send')));
    await tester.pumpAndSettle();
    final body = _body(server.posts.single);
    expect(body.containsKey('rating'), isFalse);
    expect(body['category'], 'suggestion');
  });

  testWidgets('a too-short message is not sent', (tester) async {
    final server = await _open(tester);
    await tester.enterText(find.byKey(const Key('feedback_sheet_message')), ' hi ');
    await tester.tap(find.byKey(const Key('feedback_sheet_send')));
    await tester.pumpAndSettle();

    expect(server.posts, isEmpty);
    expect(find.byKey(const Key('feedback_sheet_error')), findsOneWidget);
    expect(find.byKey(const Key('feedback_sheet_thanks')), findsNothing);
  });

  testWidgets('a server error is shown and the text is kept', (tester) async {
    await _open(tester, failStatus: 429, failMessage: 'Too many messages. Try again later.');
    await tester.enterText(find.byKey(const Key('feedback_sheet_message')), 'Please add more food words');
    await tester.tap(find.byKey(const Key('feedback_sheet_send')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('feedback_sheet_error')), findsOneWidget);
    expect(find.text('Too many messages. Try again later.'), findsOneWidget);
    expect(find.text('Please add more food words'), findsOneWidget);
    expect(find.byKey(const Key('feedback_sheet_thanks')), findsNothing);
  });

  testWidgets('renders English and Amharic labels', (tester) async {
    await _open(tester);
    expect(find.text('Send feedback'), findsOneWidget);
    expect(find.text('Problem'), findsOneWidget);
    expect(find.text('Send'), findsOneWidget);
  });

  testWidgets('renders Amharic by default', (tester) async {
    await _open(tester, language: 'am');
    expect(find.text('አስተያየት ይላኩ'), findsOneWidget);
    expect(find.text('ችግር'), findsOneWidget);
    expect(find.text('ላክ'), findsOneWidget);
  });

  testWidgets('high contrast renders without exceptions', (tester) async {
    await _open(tester, highContrast: true, language: 'ti');
    expect(tester.takeException(), isNull);
    await tester.enterText(find.byKey(const Key('feedback_sheet_message')), 'ጽቡቕ እዩ ኣዝዩ');
    await tester.tap(find.byKey(const Key('feedback_sheet_send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback_sheet_thanks')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings shows the Send feedback button', (tester) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(InMemoryRepository(const [], const [], const [])),
      ttsServiceProvider.overrideWithValue(_FakeTtsService()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: CommunicatorSettingsScreen()),
    ));
    await tester.pumpAndSettle();

    final btn = find.byKey(const Key('communicator_settings_feedback_btn'));
    await tester.ensureVisible(btn);
    expect(btn, findsOneWidget);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('feedback_sheet')), findsOneWidget);
  });
}

class _FakeTtsService implements TtsService {
  @override
  final ValueNotifier<TtsVoiceStatus> statusNotifier =
      ValueNotifier(TtsVoiceStatus.available);

  @override
  final ValueNotifier<TtsVoiceStatus> englishStatusNotifier =
      ValueNotifier(TtsVoiceStatus.available);

  @override
  ValueNotifier<TtsVoiceStatus> statusFor(String language) =>
      language == 'en' ? englishStatusNotifier : statusNotifier;

  @override
  final ValueNotifier<bool> isSpeaking = ValueNotifier(false);

  @override
  final ValueNotifier<String?> lastVisualFeedback = ValueNotifier(null);

  final List<({String text, String language})> spoken = [];

  @override
  Future<TtsVoiceStatus> checkStatus({String language = 'am'}) async =>
      TtsVoiceStatus.available;

  @override
  Future<bool> isAmharicAvailable() async => true;

  @override
  Future<bool> isLanguageAvailable(String language) async => true;

  @override
  Future<bool> speak(String text, {String language = 'am'}) async {
    spoken.add((text: text, language: language));
    return true;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> openTtsSettings() async {}

  @override
  void dispose() {
    statusNotifier.dispose();
    englishStatusNotifier.dispose();
    isSpeaking.dispose();
    lastVisualFeedback.dispose();
  }
}
