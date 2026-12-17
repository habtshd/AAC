import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/account_api.dart';
import 'package:ethiopian_aac/services/auth_token_store.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/ui/caregiver_dashboard_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _fx(String name) =>
    jsonDecode(File('test/fixtures/clinic/$name.json').readAsStringSync())
        as Map<String, dynamic>;

class _Server implements HttpClientAdapter {
  _Server({this.blocked = false});
  final bool blocked;
  final List<String> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    requests.add('${o.method} ${o.path}');
    final h = {Headers.contentTypeHeader: ['application/json']};
    if (blocked) {
      return ResponseBody.fromString(jsonEncode(_fx('me_caregiver_blocked')), 403, headers: h);
    }
    final body = switch (o.path) {
      '/api/auth/me' => _fx('auth_me_caregiver'),
      '/api/org/me' => _fx('me_caregiver'),
      _ => {'ok': true},
    };
    return ResponseBody.fromString(jsonEncode(body), 200, headers: h);
  }

  @override
  void close({bool force = false}) {}
}

Future<_Server> _pump(WidgetTester tester,
    {bool clinical = false, bool blocked = false, SubscriptionState? sub}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final server = _Server(blocked: blocked);
  final api = AccountApi(dio: Dio()..httpClientAdapter = server);
  if (clinical) {
    writeAuthToken('test-token');
    addTearDown(() => writeAuthToken(null));
  }
  await tester.pumpWidget(ProviderScope(
    overrides: [
      allItemsProvider.overrideWith((ref) async => const <Item>[]),
      categoriesProvider.overrideWith((ref) async => const <Category>[]),
      savedSentencesProvider.overrideWith((ref) async => const <SavedSentence>[]),
      if (sub != null) subscriptionProvider.overrideWith(() => _FixedSub(sub)),
    ],
    child: MaterialApp(home: CaregiverDashboardScreen(api: api)),
  ));
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return server;
}

class _FixedSub extends SubscriptionNotifier {
  _FixedSub(this.fixed);
  final SubscriptionState fixed;
  @override
  SubscriptionState build() => fixed;
}

void main() {
  testWidgets('independent caregiver: own sections, plan card, no network when signed out',
      (tester) async {
    final server = await _pump(tester, sub: SubscriptionState.free());
    for (final label in const [
      'Overview',
      'Words & Items',
      'Categories & Folders',
      'Subscription & Billing',
      'Profile & Security',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('My Clinic'), findsNothing);
    expect(find.byKey(const Key('caregiver_card_items')), findsOneWidget);
    expect(find.byKey(const Key('caregiver_card_categories')), findsOneWidget);
    expect(find.byKey(const Key('caregiver_card_preview_child')), findsOneWidget);
    expect(find.text('Free'), findsWidgets);
    expect(server.requests, isEmpty); // signed out: nothing is requested
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('caregiver_nav_plan')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('caregiver_open_pro')), findsOneWidget);
    await tester.tap(find.byKey(const Key('caregiver_nav_account')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('caregiver_open_account')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clinical caregiver: My Clinic replaces billing and shows the clinic',
      (tester) async {
    await _pump(tester, clinical: true);
    expect(find.text('Welcome, Sara Tesfaye'), findsOneWidget);
    expect(find.text('My Clinic'), findsOneWidget);
    expect(find.text('Subscription & Billing'), findsNothing);
    expect(find.textContaining('ABC Clinical Center'), findsWidgets);

    await tester.tap(find.byKey(const Key('caregiver_nav_clinic')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.textContaining('You are never charged'), findsOneWidget);

    await tester.tap(find.byKey(const Key('caregiver_nav_account')));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Clinical caregiver'), findsWidgets);
    expect(find.text('Change password'), findsWidgets); // not "PIN"
    expect(tester.takeException(), isNull);
  });

  testWidgets('clinical caregiver whose clinic stopped paying sees the reason',
      (tester) async {
    writeAuthToken('test-token');
    addTearDown(() => writeAuthToken(null));
    await _pump(tester, blocked: true);
    expect(find.byKey(const Key('caregiver_access_notice')), findsOneWidget);
    expect(find.textContaining('subscription is not active'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone layout keeps both tool cards reachable', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        allItemsProvider.overrideWith((ref) async => const <Item>[]),
        categoriesProvider.overrideWith((ref) async => const <Category>[]),
        savedSentencesProvider.overrideWith((ref) async => const <SavedSentence>[]),
      ],
      child: const MaterialApp(home: CaregiverDashboardScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('caregiver_card_items')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('caregiver_nav_plan')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
