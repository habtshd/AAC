import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/repository.dart';

/// Identifies the physical device or browser session currently signed in.
class DeviceSessionInfo {
  const DeviceSessionInfo({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
  });

  final String deviceId;
  final String deviceName;
  final String platform;

  String get shortId =>
      deviceId.length > 8 ? deviceId.substring(0, 8) : deviceId;
}

/// Detects the current device model/platform and persists a stable local
/// `auth_device_id` in SQLite `settings` without requiring extra packages.
class DeviceInfoService {
  DeviceInfoService({Repository? repository}) : _repository = repository;

  static const String keyDeviceId = 'auth_device_id';
  static const MethodChannel _deviceChannel = MethodChannel('et.aac/device');

  final Repository? _repository;
  DeviceSessionInfo? _cached;

  /// Generates a 16-byte random hex device ID using `Random.secure()`.
  static String generateDeviceId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  /// Returns the persisted device ID, creating and saving one if absent.
  Future<String> getOrCreateDeviceId() async {
    final repo = _repository;
    if (repo == null) return generateDeviceId();
    final existing = (await repo.getSetting(keyDeviceId))?.trim();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final created = generateDeviceId();
    await repo.saveSetting(keyDeviceId, created);
    return created;
  }

  /// Detects device ID, human-readable device name, and OS platform.
  Future<DeviceSessionInfo> getDeviceInfo() async {
    if (_cached != null) return _cached!;

    final deviceId = await getOrCreateDeviceId();

    if (kIsWeb) {
      final info = DeviceSessionInfo(
        deviceId: deviceId,
        deviceName: 'Web Browser (${defaultTargetPlatform.name})',
        platform: 'web',
      );
      _cached = info;
      return info;
    }

    if (Platform.isAndroid) {
      var deviceName = 'Android Device';
      try {
        final raw = await _deviceChannel
            .invokeMapMethod<String, dynamic>('getDeviceInfo');
        if (raw != null) {
          final manufacturer =
              (raw['manufacturer']?.toString() ?? '').trim();
          final model = (raw['model']?.toString() ?? '').trim();
          final release = (raw['release']?.toString() ?? '').trim();
          final label = [manufacturer, model]
              .where((s) => s.isNotEmpty)
              .join(' ');
          if (label.isNotEmpty) {
            deviceName =
                release.isNotEmpty ? '$label (Android $release)' : label;
          }
        }
      } catch (_) {
        // Fallback when running in unit/widget tests or without Android channel.
      }
      final info = DeviceSessionInfo(
        deviceId: deviceId,
        deviceName: deviceName,
        platform: 'android',
      );
      _cached = info;
      return info;
    }

    final os = Platform.operatingSystem;
    final info = DeviceSessionInfo(
      deviceId: deviceId,
      deviceName: '$os (${Platform.localHostname})',
      platform: os,
    );
    _cached = info;
    return info;
  }
}
