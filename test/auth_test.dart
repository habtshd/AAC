import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/auth_security.dart';
import 'package:ethiopian_aac/services/device_info_service.dart';
import 'package:ethiopian_aac/services/sync_service.dart';
import 'package:ethiopian_aac/services/trial_service.dart';
import 'package:ethiopian_aac/data/tile_repository.dart';
import 'package:ethiopian_aac/ui/communicator_screen.dart';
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
  ];

  group('Phone + PIN Authentication', () {
    test('AuthSecurity hashes with unique salts and verifies in constant time', () {
      expect(AuthSecurity.isValidPinOrPassword('123'), isFalse);
      expect(AuthSecurity.isValidPinOrPassword('1234'), isTrue);

      final h1 = AuthSecurity.hashSecret('1234');
      final h2 = AuthSecurity.hashSecret('1234');
      expect(h1, isNot(equals(h2)));
      expect(h1.contains(':'), isTrue);

      expect(AuthSecurity.verifySecret('1234', h1), isTrue);
      expect(AuthSecurity.verifySecret('1234', h2), isTrue);
      expect(AuthSecurity.verifySecret('9999', h1), isFalse);
    });

    test('Offline signOut and signInOffline preserve trial dates and reject wrong PIN',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final trialService = TrialService(
        repo,
        clock: () => DateTime.utc(2026, 11, 14, 10, 0),
      );

      final registered = await trialService.registerUser(
        name: 'Abebe',
        phone: '0911223344',
        pin: '4321',
      );
      expect(registered.isSignedIn, isTrue);
      expect(registered.hasPin, isTrue);

      final signedOut = await trialService.signOut();
      expect(signedOut.isRegistered, isTrue);
      expect(signedOut.isSignedIn, isFalse);

      final wrongPin = await trialService.signInOffline(
        phone: '0911223344',
        pin: '0000',
      );
      expect(wrongPin, isNull);

      final ok = await trialService.signInOffline(
        phone: '0911223344',
        pin: '4321',
      );
      expect(ok, isNotNull);
      expect(ok!.isSignedIn, isTrue);
      expect(ok.startDate, registered.startDate);
      expect(ok.endDate, registered.endDate);
    });

    test('SyncService.signIn restores session and original trial dates from remote backend',
        () async {
      final serverDay = DateTime.utc(2026, 11, 20);
      final backend = InMemorySyncBackend(
        isAvailable: true,
        serverClock: () => serverDay,
      );
      final pinHash = AuthSecurity.hashSecret('pass99');
      await backend.upsertByPhone(
        name: 'Mekdes',
        phone: '0922334455',
        agreedAt: DateTime.utc(2026, 11, 1),
        startDate: DateTime.utc(2026, 11, 1),
        endDate: DateTime.utc(2026, 12, 31),
        pinHash: pinHash,
      );

      // Fresh device repository (no local user yet)
      final freshRepo = InMemoryRepository(testCategories, [], testItems);
      final trialService = TrialService(freshRepo, clock: () => serverDay);
      final syncService = SyncService(
        trialService: trialService,
        backend: backend,
      );
      addTearDown(syncService.dispose);

      // Wrong PIN
      final badPin = await syncService.signIn(
        phone: '0922334455',
        pin: 'wrong',
      );
      expect(badPin.status, AuthSignInStatus.invalidCredentials);

      // Unknown phone
      final notFound = await syncService.signIn(
        phone: '0999887766',
        pin: 'pass99',
      );
      expect(notFound.status, AuthSignInStatus.notFound);

      // Valid Sign-In restores original startDate (2026-11-01)
      final ok = await syncService.signIn(
        phone: '0922334455',
        pin: 'pass99',
      );
      expect(ok.isSuccess, isTrue);
      expect(ok.isOffline, isFalse);
      expect(ok.trialState!.name, 'Mekdes');
      expect(ok.trialState!.phone, '0922334455');
      expect(ok.trialState!.startDate, DateTime.utc(2026, 11, 1));
      expect(ok.trialState!.isSignedIn, isTrue);
    });

    testWidgets('UI Sign-Up -> CommunicatorScreen -> Sign-Out -> Offline Sign-In flow',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final tileRepo = TileRepository(repository: repo);
      await tester.runAsync(() => tileRepo.preload());
      final trialService = TrialService(
        repo,
        clock: () => DateTime.utc(2026, 11, 14),
      );
      final initialTrial = await trialService.loadAndCheckTrial();
      final backend = InMemorySyncBackend(isAvailable: false);
      final syncService = SyncService(
        trialService: trialService,
        backend: backend,
      );

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          tileRepositoryProvider.overrideWithValue(tileRepo),
          trialServiceProvider.overrideWithValue(trialService),
          initialTrialStateProvider.overrideWithValue(initialTrial),
          syncServiceProvider.overrideWithValue(syncService),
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

      expect(find.byType(RegistrationScreen), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('registration_name_field')),
        'Hanna',
      );
      await tester.enterText(
        find.byKey(const Key('registration_phone_field')),
        '0911223344',
      );
      await tester.enterText(
        find.byKey(const Key('registration_pin_field')),
        '2468',
      );
      await tester.ensureVisible(
        find.byKey(const Key('registration_agree_checkbox')),
      );
      await tester.tap(find.byKey(const Key('registration_agree_checkbox')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('registration_submit_button')),
      );
      await tester.tap(find.byKey(const Key('registration_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byType(CommunicatorScreen), findsOneWidget);
      expect(container.read(trialStateProvider).isSignedIn, isTrue);

      // Sign out -> returns to RegistrationScreen in Sign-In mode
      await container.read(trialStateProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(find.byType(RegistrationScreen), findsOneWidget);

      // Wrong PIN shows error
      await tester.enterText(
        find.byKey(const Key('signin_pin_field')),
        '0000',
      );
      await tester.tap(find.byKey(const Key('signin_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byType(RegistrationScreen), findsOneWidget);

      // Correct PIN signs back in offline -> CommunicatorScreen
      await tester.enterText(
        find.byKey(const Key('signin_pin_field')),
        '2468',
      );
      await tester.tap(find.byKey(const Key('signin_submit_button')));
      await tester.pumpAndSettle();
      expect(find.byType(CommunicatorScreen), findsOneWidget);
    });

    test('DeviceInfoService persists stable deviceId and SyncService records signed-in device',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final deviceService = DeviceInfoService(repository: repo);

      final first = await deviceService.getDeviceInfo();
      final second = await deviceService.getDeviceInfo();
      expect(first.deviceId, isNotEmpty);
      expect(first.deviceId, second.deviceId);
      expect(first.platform, isNotEmpty);

      final serverDay = DateTime.utc(2026, 11, 20);
      final backend = InMemorySyncBackend(
        isAvailable: true,
        serverClock: () => serverDay,
      );
      await backend.upsertByPhone(
        name: 'Dawit',
        phone: '0911998877',
        agreedAt: DateTime.utc(2026, 11, 1),
        startDate: DateTime.utc(2026, 11, 1),
        endDate: DateTime.utc(2026, 12, 31),
        pinHash: AuthSecurity.hashSecret('9876'),
      );

      final trialService = TrialService(repo, clock: () => serverDay);
      final syncService = SyncService(
        trialService: trialService,
        backend: backend,
        deviceInfoService: deviceService,
      );
      addTearDown(syncService.dispose);

      final res = await syncService.signIn(phone: '0911998877', pin: '9876');
      expect(res.isSuccess, isTrue);

      final saved = backend.recordsByPhone['0911998877'];
      expect(saved, isNotNull);
      expect(saved!.lastDeviceId, first.deviceId);
      expect(saved.lastDeviceName, first.deviceName);
      expect(saved.lastPlatform, first.platform);
    });

    test('Offline Sign-In needs a local account; an unknown phone is told to Sign Up',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final trialService = TrialService(
        repo,
        clock: () => DateTime.utc(2026, 12, 7),
      );
      final offlineBackend = InMemorySyncBackend(isAvailable: false);
      final syncService = SyncService(
        trialService: trialService,
        backend: offlineBackend,
      );
      addTearDown(syncService.dispose);

      // Fresh device with no internet and no account for this phone: Sign-In
      // must not create one. The user is told to Sign Up instead.
      final unknown = await syncService.signIn(
        phone: '0987654321',
        pin: '1234',
      );
      expect(unknown.status, AuthSignInStatus.notFound);
      expect(unknown.isSuccess, isFalse);

      // Sign Up on this device, sign out, then check PINs offline
      await trialService.registerUser(
        name: 'Test',
        phone: '0987654321',
        pin: '1234',
      );
      await trialService.signOut();
      final badPin = await syncService.signIn(
        phone: '0987654321',
        pin: '0000',
      );
      expect(badPin.status, AuthSignInStatus.invalidCredentials);

      final goodPin = await syncService.signIn(
        phone: '0987654321',
        pin: '1234',
      );
      expect(goodPin.isSuccess, isTrue);
      expect(goodPin.isOffline, isTrue);
    });
  });
}
