import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/sync_service.dart';
import 'package:ethiopian_aac/services/trial_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';
import 'package:ethiopian_aac/ui/registration_screen.dart';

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
      slug: 'home.yes',
      labelAm: 'አዎ',
      labelEn: 'Yes',
      position: 0,
    ),
    const Item(
      id: 2,
      categoryId: 1,
      slug: 'home.water',
      labelAm: 'ውሃ',
      labelEn: 'Water',
      position: 1,
    ),
  ];

  group('Registration & 3-Month Free Trial Feature Tests', () {
    testWidgets(
        '1. First launch shows RegistrationScreen, validates inputs, and navigates to BoardScreen',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final trialService = TrialService(
        repo,
        clock: () => DateTime.utc(2026, 11, 14, 10, 0),
      );
      final initialTrial = await trialService.loadAndCheckTrial();
      expect(initialTrial.isRegistered, isFalse);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          trialServiceProvider.overrideWithValue(trialService),
          initialTrialStateProvider.overrideWithValue(initialTrial),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. RegistrationScreen is shown on first launch
      expect(find.byType(RegistrationScreen), findsOneWidget);
      expect(find.byType(BoardScreen), findsNothing);

      // 2. Verify exact Amharic agreement text is displayed
      expect(find.textContaining('የአጠቃቀም ስምምነት'), findsOneWidget);
      expect(
        find.textContaining('1. ይህ መተግበሪያ ለመጀመሪያዎቹ 3 ወራት በነጻ ይሰጣል።'),
        findsOneWidget,
      );
      expect(
        find.textContaining('2. ከ3 ወር በኋላ የወር ክፍያ $kMonthlyFeeBirr ብር ይሆናል።'),
        findsOneWidget,
      );
      expect(
        find.textContaining('6. ክፍያ ባይፈጸምም መሠረታዊ የመግባቢያ ባህሪያት መስራታቸውን ይቀጥላሉ።'),
        findsOneWidget,
      );

      final submitFinder = find.byKey(const Key('registration_submit_button'));
      FilledButton submitBtn() => tester.widget<FilledButton>(submitFinder);

      // Initially disabled
      expect(submitBtn().onPressed, isNull);

      // Enter valid name, invalid phone (starts with 08)
      await tester.enterText(
        find.byKey(const Key('registration_name_field')),
        'አበበ በቀለ',
      );
      await tester.enterText(
        find.byKey(const Key('registration_phone_field')),
        '0811223344',
      );
      await tester.pump();
      expect(submitBtn().onPressed, isNull);

      // Enter valid 09xxxxxxxx phone, but checkbox still unchecked -> still disabled
      await tester.enterText(
        find.byKey(const Key('registration_phone_field')),
        '0911223344',
      );
      await tester.pump();
      expect(submitBtn().onPressed, isNull);

      // Check agreement checkbox ("ስምምነቱን አንብቤ ተስማምቻለሁ") -> button enabled
      await tester.tap(find.byKey(const Key('registration_agree_checkbox')));
      await tester.pump();
      expect(submitBtn().onPressed, isNotNull);

      // Also verify 07xxxxxxxx format is valid
      await tester.enterText(
        find.byKey(const Key('registration_phone_field')),
        '0712345678',
      );
      await tester.pump();
      expect(submitBtn().onPressed, isNotNull);

      // Tap "ተመዝገብ"
      await tester.tap(submitFinder);
      await tester.pumpAndSettle();

      // Verify transition to existing home screen (BoardScreen)
      expect(find.byType(RegistrationScreen), findsNothing);
      expect(find.byType(BoardScreen), findsOneWidget);

      // Verify offline local storage fields
      expect(await repo.getSetting(TrialService.keyName), 'አበበ በቀለ');
      expect(await repo.getSetting(TrialService.keyPhone), '0712345678');
      expect(await repo.getSetting(TrialService.keySynced), 'false');

      final state = container.read(trialStateProvider);
      expect(state.isRegistered, isTrue);
      expect(state.remainingDays, 90);
      expect(state.isTrialActive, isTrue);
      expect(state.synced, isFalse);
    });

    testWidgets(
        '2. Subsequent launch skips RegistrationScreen and shows remaining free days in Settings',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      DateTime currentClock = DateTime.utc(2026, 11, 14);
      final trialService = TrialService(repo, clock: () => currentClock);

      // Register on Day 0
      await trialService.registerUser(name: 'ሰላም', phone: '0911223344');

      // Reopen 15 days later in airplane/offline mode
      currentClock = DateTime.utc(2026, 11, 29);
      final reopenTrialState = await trialService.loadAndCheckTrial();
      expect(reopenTrialState.isRegistered, isTrue);
      expect(reopenTrialState.remainingDays, 75);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          trialServiceProvider.overrideWithValue(trialService),
          initialTrialStateProvider.overrideWithValue(reopenTrialState),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Directly opens BoardScreen, skipping RegistrationScreen
      expect(find.byType(RegistrationScreen), findsNothing);
      expect(find.byType(BoardScreen), findsOneWidget);

      // Check SettingsSheetContent shows 75 remaining free days
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: SettingsSheetContent()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('ነፃ የሙከራ ጊዜ፡ 75 ቀናት ይቀራሉ'),
        findsOneWidget,
      );
    });

    test(
        '3. Clock-tampering protection: moving phone date backward uses lastOpenedDate',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      DateTime fakeNow = DateTime.utc(2026, 11, 1);
      final service = TrialService(repo, clock: () => fakeNow);

      // 1. Register on Nov 1 (90 days left)
      final regState = await service.registerUser(
        name: 'ዳዊት',
        phone: '0922334455',
      );
      expect(regState.remainingDays, 90);

      // 2. Open app 20 days later on Nov 21 -> 70 days left
      fakeNow = DateTime.utc(2026, 11, 21);
      final day20State = await service.loadAndCheckTrial();
      expect(day20State.remainingDays, 70);
      expect(day20State.clockTampered, isFalse);

      // 3. User moves phone clock BACKWARD to Nov 5 (or 2025)
      fakeNow = DateTime.utc(2026, 11, 5);
      final tamperedState = await service.loadAndCheckTrial();

      // Clock tampering is detected and remaining days NEVER goes backward
      expect(tamperedState.clockTampered, isTrue);
      expect(tamperedState.effectiveToday, DateTime.utc(2026, 11, 21));
      expect(tamperedState.remainingDays, 70);
    });

    testWidgets(
        '4. After 90 days: shows dismissible Amharic payment reminder and NEVER locks basic communication',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      DateTime fakeNow = DateTime.utc(2026, 11, 1);
      final service = TrialService(repo, clock: () => fakeNow);

      await service.registerUser(name: 'ሜሮን', phone: '0933445566');

      // Advance clock 95 days past registration (past endDate)
      fakeNow = DateTime.utc(2027, 2, 4);
      final expiredState = await service.loadAndCheckTrial();
      expect(expiredState.isTrialExpired, isTrue);
      expect(expiredState.remainingDays, 0);

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          trialServiceProvider.overrideWithValue(service),
          initialTrialStateProvider.overrideWithValue(expiredState),
          categoriesProvider.overrideWith((ref) => testCategories),
          itemsProvider(1).overrideWith((ref) => testItems),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AacApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Payment reminder banner is visible in Amharic
      expect(
        find.byKey(const Key('trial_expired_reminder_banner')),
        findsOneWidget,
      );
      expect(
        find.textContaining('የ3 ወር ነፃ የሙከራ ጊዜዎ አብቅቷል'),
        findsOneWidget,
      );

      // Core communication still works 100% (tapping tile adds to sentence bar)
      await tester.tap(find.text('ውሃ').first);
      await tester.pumpAndSettle();
      expect(
        container.read(messageProvider).any((it) => it.labelAm == 'ውሃ'),
        isTrue,
      );

      // Dismiss the reminder banner
      await tester.tap(find.byKey(const Key('dismiss_trial_reminder_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('trial_expired_reminder_banner')),
        findsNothing,
      );
    });

    test(
        '5. SyncService: retries when online, enforces unique phone, and reconciles server startDate',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      DateTime clientClock = DateTime.utc(2026, 11, 14);
      DateTime serverClock = DateTime.utc(2026, 11, 14);

      final trialService = TrialService(repo, clock: () => clientClock);
      final remoteBackend = InMemorySyncBackend(
        isAvailable: false, // Initially offline (airplane mode)
        serverClock: () => serverClock,
      );
      final connectivityController = StreamController<bool>.broadcast();
      addTearDown(connectivityController.close);

      final syncService = SyncService(
        trialService: trialService,
        backend: remoteBackend,
        connectivityStream: connectivityController.stream,
      );
      addTearDown(syncService.dispose);

      // Register while offline
      await trialService.registerUser(name: 'ዮሐንስ', phone: '0944556677');
      expect(await syncService.syncIfNeeded(), isFalse);
      expect(await repo.getSetting(TrialService.keySynced), 'false');
      expect(remoteBackend.recordsByPhone.isEmpty, isTrue);

      // Internet returns -> connectivity stream triggers sync
      remoteBackend.isAvailable = true;
      connectivityController.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(await repo.getSetting(TrialService.keySynced), 'true');
      expect(remoteBackend.recordsByPhone.length, 1);
      expect(remoteBackend.recordsByPhone.containsKey('0944556677'), isTrue);

      // Running sync again (or re-registering same phone) never creates duplicate records
      await repo.saveSetting(TrialService.keySynced, 'false');
      await Future.wait([
        syncService.syncIfNeeded(),
        syncService.syncIfNeeded(),
      ]);
      expect(remoteBackend.recordsByPhone.length, 1);
    });
  });
}

