import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Service controlling native Android device flags (keep screen awake)
/// and system chrome device orientations.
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
}

