import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/app.dart';
import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/providers.dart';
import 'package:ethiopian_aac/services/dedicated_mode_service.dart';
import 'package:ethiopian_aac/ui/board_screen.dart';
import 'package:ethiopian_aac/ui/dialogs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
      position: 0,
    ),
  ];

  group('Dedicated Speech-Assistance Mode (Kiosk Mode)', () {
    late List<({String method, dynamic args})> deviceCalls;

    setUp(() {
      deviceCalls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('et.aac/device'),
        (call) async {
          deviceCalls.add((method: call.method, args: call.arguments));
          switch (call.method) {
            case 'getKioskCapabilities':
              return <String, dynamic>{
                'isDeviceOwner': true,
                'isLockTaskPermitted': true,
                'lockTaskModeState': 1,
                'sdkInt': 34,
                'isLockTaskSupported': true,
              };
            case 'startKioskMode':
              return <String, dynamic>{
                'started': true,
                'mode': 'device_owner',
                'lockTaskModeState': 1,
              };
            case 'stopKioskMode':
              return true;
            case 'setKeepScreenOn':
              return true;
            default:
              return null;
          }
        },
      );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('et.aac/device'), null);
    });

    test('Service enforces PIN, persists state across reboot, and toggles keep-awake',
        () async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final service = DedicatedModeService(repo);

      // Cannot activate without PIN
      await expectLater(service.activate(), throwsStateError);

      final active = await service.activate(newPin: '1234');
      expect(active.isActive, isTrue);
      expect(active.hasPin, isTrue);
      expect(active.keepScreenAwake, isTrue);
      expect(active.kioskModeType, 'device_owner');
      expect(
        deviceCalls.any((c) => c.method == 'startKioskMode'),
        isTrue,
      );
      expect(
        deviceCalls.any(
          (c) => c.method == 'setKeepScreenOn' && c.args['keepOn'] == true,
        ),
        isTrue,
      );

      // Simulated reboot: new service instance loads persisted dedicated state
      final rebootedService = DedicatedModeService(repo);
      final reloaded = await rebootedService.loadState();
      expect(reloaded.isActive, isTrue);
      expect(reloaded.hasPin, isTrue);

      // Disable keep-awake while dedicated mode is active
      final sleepAllowed = await rebootedService.setKeepScreenAwake(false);
      expect(sleepAllowed.keepScreenAwake, isFalse);
      expect(
        deviceCalls.any(
          (c) => c.method == 'setKeepScreenOn' && c.args['keepOn'] == false,
        ),
        isTrue,
      );

      // Change PIN & verify
      await rebootedService.setPin('5678');
      expect(await rebootedService.verifyPin('1234'), isFalse);
      expect(await rebootedService.verifyPin('5678'), isTrue);

      // Deactivate
      final inactive = await rebootedService.deactivate();
      expect(inactive.isActive, isFalse);
      expect(
        deviceCalls.any((c) => c.method == 'stopKioskMode'),
        isTrue,
      );
    });

    testWidgets(
        'Full activation, hidden 5s corner hold, PIN auth, and Exit Dedicated Mode',
        (tester) async {
      final repo = InMemoryRepository(testCategories, [], testItems);
      final dedicatedService = DedicatedModeService(repo);
      final initialDedicated = await dedicatedService.loadState();

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          initialDedicatedModeProvider.overrideWithValue(initialDedicated),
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

      expect(find.byType(BoardScreen), findsOneWidget);
      // Normal UI has More/Settings menu
      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);

      // Open SettingsSheetContent -> Backup & Kiosk -> Dedicated Mode
      showSettingsSheet(tester.element(find.byType(BoardScreen)));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Backup & Kiosk'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Backup & Kiosk'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('open_dedicated_mode_settings')),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('open_dedicated_mode_settings')));
      await tester.pumpAndSettle();

      // Tap Activate Dedicated Mode -> prompts for PIN first
      await tester.tap(find.byKey(const Key('activate_dedicated_mode_button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('dedicated_new_pin_field')),
        '4321',
      );
      await tester.tap(find.byKey(const Key('dedicated_save_pin_button')));
      await tester.pumpAndSettle();

      // Dedicated Mode is now active on BoardScreen
      expect(container.read(dedicatedModeProvider).isActive, isTrue);
      // Distracting More/Settings menu is hidden from child
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
      // Hidden unlock corner exists
      final cornerFinder = find.byKey(const Key('dedicated_unlock_corner'));
      expect(cornerFinder, findsOneWidget);

      // 1. Short hold (2s) must NOT open unlock dialog
      final gesture1 = await tester.startGesture(tester.getCenter(cornerFinder));
      await tester.pump(const Duration(seconds: 2));
      await gesture1.up();
      await tester.pump();
      expect(find.byKey(const Key('dedicated_unlock_pin_field')), findsNothing);

      // 2. Full 5-second hold opens Caregiver PIN dialog
      final gesture2 = await tester.startGesture(tester.getCenter(cornerFinder));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await gesture2.up();
      expect(
        find.byKey(const Key('dedicated_unlock_pin_field')),
        findsOneWidget,
      );

      // 3. Wrong PIN is rejected
      await tester.enterText(
        find.byKey(const Key('dedicated_unlock_pin_field')),
        '0000',
      );
      await tester.tap(find.byKey(const Key('dedicated_unlock_verify_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('exit_dedicated_mode_button')), findsNothing);

      // 4. Correct PIN reveals Caregiver Controls & Exit Dedicated Mode
      await tester.enterText(
        find.byKey(const Key('dedicated_unlock_pin_field')),
        '4321',
      );
      await tester.tap(find.byKey(const Key('dedicated_unlock_verify_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('exit_dedicated_mode_button')),
        findsOneWidget,
      );

      // 5. Exit Dedicated Mode restores normal UI & stops Lock Task Mode
      await tester.tap(find.byKey(const Key('exit_dedicated_mode_button')));
      await tester.pumpAndSettle();
      expect(container.read(dedicatedModeProvider).isActive, isFalse);
      expect(find.byIcon(Icons.more_vert_rounded), findsOneWidget);
      expect(deviceCalls.any((c) => c.method == 'stopKioskMode'), isTrue);
    });
  });
}
