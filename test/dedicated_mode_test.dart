import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ethiopian_aac/data/models.dart';
import 'package:ethiopian_aac/data/repository.dart';
import 'package:ethiopian_aac/services/dedicated_mode_service.dart';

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
  });
}
