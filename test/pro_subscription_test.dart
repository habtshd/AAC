import 'package:ethiopian_aac/data/free_tier_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/subscription_service.dart';
import 'package:ethiopian_aac/ui/communicator_settings_screen.dart';
import 'package:ethiopian_aac/ui/pro_subscription_page.dart';

void main() {
  final testCategories = [
    const Category(
      id: 1,
      slug: 'home',
      nameAm: 'መነሻ ገጽ',
      nameEn: 'Home',
      color: 0xFF0288D1,
      sortOrder: 0,
      icon: 'home',
    ),
  ];

  final testItems = [
    const Item(
      id: 1,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      labelOm: 'Bishaan',
      labelTi: 'ማይ',
      position: 0,
    ),
  ];

  group('PRO Subscription System', () {
    test('Subscribe validates receipt, persists offline, and handles expiration',
        () async {
      var now = DateTime.utc(2026, 11, 1, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final service = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );

      expect(SubscriptionPlan.monthly.priceBirr, 499);
      expect(kProMonthlyPriceBirr, 499);

      // Fresh install starts Free
      final initial = await service.loadAndCheckSubscription();
      expect(initial.status, SubscriptionStatus.free);
      expect(initial.isPro, isFalse);

      // Invalid receipt rejected (never fakes subscription status)
      await expectLater(
        service.subscribe(
          phone: '0911223344',
          plan: SubscriptionPlan.monthly,
          paymentReference: '12',
        ),
        throwsA(isA<SubscriptionValidationException>()),
      );

      // Valid Monthly subscription activates for 30 days
      final active = await service.subscribe(
        phone: '0911223344',
        plan: SubscriptionPlan.monthly,
        paymentReference: 'TX-987654',
      );
      expect(active.status, SubscriptionStatus.active);
      expect(active.isPro, isTrue);
      expect(active.daysRemaining, 30);

      // Offline 10 days later: still active PRO
      backend.isAvailable = false;
      now = now.add(const Duration(days: 10));
      final offlineActive = await service.loadAndCheckSubscription();
      expect(offlineActive.isPro, isTrue);
      expect(offlineActive.daysRemaining, 20);

      // Clock-tampering backward does not extend expiration
      final tampered = await service.loadAndCheckSubscription(
        nowOverride: DateTime.utc(2026, 11, 2),
      );
      expect(tampered.daysRemaining, 20);

      // 31 days later: expired
      now = DateTime.utc(2026, 12, 2, 12, 0);
      final expired = await service.loadAndCheckSubscription();
      expect(expired.status, SubscriptionStatus.expired);
      expect(expired.isPro, isFalse);
      expect(expired.isExpired, isTrue);
    });

    test('Restore Purchase restores active Yearly PRO on a fresh device',
        () async {
      final now = DateTime.utc(2026, 11, 15, 10, 0);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      await backend.verifyAndActivatePurchase(
        phone: '0922334455',
        plan: SubscriptionPlan.yearly,
        paymentReference: 'YEARLY-5555',
      );

      final freshRepo = InMemoryRepository(testCategories, [], testItems);
      final service = SubscriptionService(
        freshRepo,
        backend: backend,
        clock: () => now,
      );

      final restored = await service.restorePurchase(phone: '0922334455');
      expect(restored, isNotNull);
      expect(restored!.isPro, isTrue);
      expect(restored.plan, SubscriptionPlan.yearly);
      expect(restored.daysRemaining, 365);

      // Unknown phone returns null
      expect(await service.restorePurchase(phone: '0900000001'), isNull);
    });

    test('1-Month Free PRO Trial grants 30 days once, expires, and cannot be re-claimed',
        () async {
      var now = DateTime.utc(2026, 11, 1, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final service = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );

      final trial = await service.startFreeTrial(phone: '0933445566');
      expect(trial.isPro, isTrue);
      expect(trial.isTrial, isTrue);
      expect(trial.hasUsedTrial, isTrue);
      expect(trial.daysRemaining, 30);

      // Second trial attempt rejected
      await expectLater(
        service.startFreeTrial(phone: '0933445566'),
        throwsA(isA<SubscriptionValidationException>()),
      );

      // After 31 days: trial expires
      now = DateTime.utc(2026, 12, 2, 12, 0);
      final expired = await service.loadAndCheckSubscription();
      expect(expired.isPro, isFalse);
      expect(expired.isExpired, isTrue);
      expect(expired.hasUsedTrial, isTrue);

      // Still cannot start another free trial after expiration
      await expectLater(
        service.startFreeTrial(phone: '0933445566'),
        throwsA(isA<SubscriptionValidationException>()),
      );
    });

    test('free days are counted from the server date and never grow back',
        () async {
      var now = DateTime.utc(2026, 11, 1);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final service = SubscriptionService(repo,
          backend: InMemorySubscriptionBackend(), clock: () => now);
      Map<String, dynamic> free() => {
            'plan': 'free',
            'server_now': now.millisecondsSinceEpoch,
            'free_ends_at':
                DateTime.utc(2026, 11, 11).millisecondsSinceEpoch,
          };

      final trial = await service.applyPlan(free());
      expect(trial.freeDaysLeft, 10);
      expect(trial.hasAllVoices, isTrue);
      FreeTierLimits.enabled = true;
      addTearDown(() {
        FreeTierLimits.enabled = false;
        FreeTierLimits.freeEnded = false;
      });
      FreeTierLimits.check('tile', 2, FreeTierLimits.maxCustomTiles);
      expect(() => FreeTierLimits.check('tile', 3, FreeTierLimits.maxCustomTiles),
          throwsA(isA<FreeTierLimitException>()));

      now = DateTime.utc(2026, 11, 12);
      final ended = await service.loadAndCheckSubscription();
      expect(ended.freeDaysLeft, 0);
      // The trial opened every language and voice; the free plan does not,
      // but it keeps the same few tiles.
      expect(ended.hasAllVoices, isFalse);
      FreeTierLimits.check('tile', 0, FreeTierLimits.maxCustomTiles);
      expect(() => FreeTierLimits.check('tile', 3, FreeTierLimits.maxCustomTiles),
          throwsA(isA<FreeTierLimitException>()));

      now = DateTime.utc(2026, 11, 2);
      expect((await service.loadAndCheckSubscription()).freeDaysLeft, 0);
    });

    testWidgets(
        'Free user keeps Amharic & English free, Oromo/Tigrigna gated until PRO subscribe',
        (tester) async {
      final now = DateTime.utc(2026, 11, 20, 10, 0);
      final repo = InMemoryRepository(testCategories, [], testItems);
      final backend = InMemorySubscriptionBackend(
        isAvailable: true,
        serverClock: () => now,
      );
      final subService = SubscriptionService(
        repo,
        backend: backend,
        clock: () => now,
      );
      final initialSub = await subService.loadAndCheckSubscription();

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          subscriptionServiceProvider.overrideWithValue(subService),
          initialSubscriptionProvider.overrideWithValue(initialSub),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CommunicatorSettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Free users get Amharic only: English opens the PRO page without switching
      await tester.ensureVisible(find.byKey(const Key('settings_lang_en')));
      await tester.tap(find.byKey(const Key('settings_lang_en')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      expect(container.read(settingsProvider).resolvedLanguage, 'am');
      Navigator.of(tester.element(find.byType(ProSubscriptionPage))).pop();
      await tester.pumpAndSettle();

      // Tapping Afaan Oromoo while Free opens ProSubscriptionPage without switching
      await tester.ensureVisible(find.byKey(const Key('settings_lang_om')));
      await tester.tap(find.byKey(const Key('settings_lang_om')));
      await tester.pumpAndSettle();
      expect(find.byType(ProSubscriptionPage), findsOneWidget);
      expect(find.byKey(const Key('pro_free_card')), findsOneWidget);
      expect(find.byKey(const Key('pro_paid_card')), findsOneWidget);
      expect(container.read(settingsProvider).resolvedLanguage, 'am');

      final proListScrollable = find.descendant(
        of: find.byKey(const Key('pro_page_list')),
        matching: find.byType(Scrollable),
      ).first;

      // Payment goes through Billing; no receipt box or trial button here.
      await tester.scrollUntilVisible(
        find.byKey(const Key('pro_open_billing_button')),
        150,
        scrollable: proListScrollable,
      );
      expect(find.byKey(const Key('pro_receipt_input')), findsNothing);

      // The server confirms the payment and the plan unlocks.
      await container.read(subscriptionProvider.notifier).applyPlan({
        'plan': 'pro',
        'cycle': 'monthly',
        'server_now': now.millisecondsSinceEpoch,
        'free_ends_at': now.millisecondsSinceEpoch,
        'paid_until':
            now.add(const Duration(days: 30)).millisecondsSinceEpoch,
      });
      await tester.pumpAndSettle();
      expect(container.read(subscriptionProvider).isPro, isTrue);

      // Navigate back to CommunicatorSettingsScreen and switch to Afaan Oromoo & Tigrigna
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('settings_lang_om')));
      await tester.tap(find.byKey(const Key('settings_lang_om')));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'om');

      await tester.ensureVisible(find.byKey(const Key('settings_lang_ti')));
      await tester.tap(find.byKey(const Key('settings_lang_ti')));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).resolvedLanguage, 'ti');
    });
  });
}
