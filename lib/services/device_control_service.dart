import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native Android Lock Task / Kiosk capabilities reported by `et.aac/device`.
class KioskCapabilities {
  const KioskCapabilities({
    this.isDeviceOwner = false,
    this.isLockTaskPermitted = false,
    this.lockTaskModeState = 0,
    this.sdkInt = 0,
    this.isLockTaskSupported = false,
  });

  final bool isDeviceOwner;
  final bool isLockTaskPermitted;

  /// `0` = NONE, `1` = LOCK_TASK_MODE_LOCKED (Device Owner), `2` = LOCK_TASK_MODE_PINNED.
  final int lockTaskModeState;
  final int sdkInt;
  final bool isLockTaskSupported;

  bool get isLocked => lockTaskModeState != 0;
  bool get isManagedKiosk => isDeviceOwner && isLockTaskPermitted;
}

class KioskStartResult {
  const KioskStartResult({
    this.started = false,
    this.mode = 'unsupported',
    this.lockTaskModeState = 0,
  });

  final bool started;

  /// `'device_owner'`, `'screen_pinning'`, or `'unsupported'`.
  final String mode;
  final int lockTaskModeState;
}

/// Service controlling native Android device flags (keep screen awake,
/// Lock Task / Kiosk mode) and system chrome device orientations.
class DeviceControlService {
  static const MethodChannel _deviceChannel = MethodChannel('et.aac/device');

  /// Applies the user's orientation preference:
  /// - 'portrait': Locks to portrait orientation.
  /// - 'landscape': Locks to landscape orientation.
  /// - 'auto' / other: Enables all standard sensor orientations.
  static Future<void> applyOrientationPreference(String preference) async {
    switch (preference) {
      case 'portrait':
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
        ]);
        break;
      case 'landscape':
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        break;
      case 'auto':
      default:
        await SystemChrome.setPreferredOrientations(const [
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        break;
    }
  }

  /// Restores default device orientation handling (unconstrained) when leaving the application.
  static Future<void> restoreDeviceOrientation() async {
    await SystemChrome.setPreferredOrientations(const []);
  }

  /// Controls the Android window FLAG_KEEP_SCREEN_ON flag.
  /// When true, prevents the device screen from timing out while AAC is active.
  /// When false, allows the normal device screen timeout to occur.
  static Future<bool> setKeepScreenAwake(bool keepAwake) async {
    if (kIsWeb) return false;
    try {
      final res = await _deviceChannel.invokeMethod<bool>(
        'setKeepScreenOn',
        {'keepOn': keepAwake},
      );
      return res ?? false;
    } catch (_) {
      // In test harness or non-Android environments, ignore platform channel failure.
      return false;
    }
  }

  /// Queries native Android DevicePolicyManager / Lock Task capabilities.
  static Future<KioskCapabilities> getKioskCapabilities() async {
    if (kIsWeb) return const KioskCapabilities();
    try {
      final raw = await _deviceChannel
          .invokeMapMethod<String, dynamic>('getKioskCapabilities');
      if (raw == null) return const KioskCapabilities();
      return KioskCapabilities(
        isDeviceOwner: raw['isDeviceOwner'] == true,
        isLockTaskPermitted: raw['isLockTaskPermitted'] == true,
        lockTaskModeState: (raw['lockTaskModeState'] as num?)?.toInt() ?? 0,
        sdkInt: (raw['sdkInt'] as num?)?.toInt() ?? 0,
        isLockTaskSupported: raw['isLockTaskSupported'] == true,
      );
    } catch (_) {
      return const KioskCapabilities();
    }
  }

  /// Starts Android Lock Task Mode (Device Owner full kiosk if provisioned,
  /// otherwise standard Screen Pinning on supported Android versions).
  static Future<KioskStartResult> startKioskMode() async {
    if (kIsWeb) return const KioskStartResult();
    try {
      final raw = await _deviceChannel
          .invokeMapMethod<String, dynamic>('startKioskMode');
      if (raw == null) return const KioskStartResult();
      return KioskStartResult(
        started: raw['started'] == true,
        mode: raw['mode']?.toString() ?? 'unsupported',
        lockTaskModeState: (raw['lockTaskModeState'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const KioskStartResult();
    }
  }

  /// Exits Android Lock Task Mode / Screen Pinning and restores normal system UI.
  static Future<bool> stopKioskMode() async {
    if (kIsWeb) return true;
    try {
      final res = await _deviceChannel.invokeMethod<bool>('stopKioskMode');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }
}

