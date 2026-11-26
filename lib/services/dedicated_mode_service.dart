import '../data/repository.dart';
import 'auth_security.dart';
import 'device_control_service.dart';

/// State for Dedicated Speech-Assistance Device Mode (Android Kiosk Mode).
class DedicatedModeState {
  const DedicatedModeState({
    this.isActive = false,
    this.keepScreenAwake = true,
    this.hasPin = false,
    this.kioskModeType = 'none',
    this.capabilities = const KioskCapabilities(),
  });

  factory DedicatedModeState.inactive() => const DedicatedModeState();

  final bool isActive;
  final bool keepScreenAwake;
  final bool hasPin;

  /// `'none'`, `'screen_pinning'`, `'device_owner'`, or `'app_lock_only'`.
  final String kioskModeType;
  final KioskCapabilities capabilities;

  DedicatedModeState copyWith({
    bool? isActive,
    bool? keepScreenAwake,
    bool? hasPin,
    String? kioskModeType,
    KioskCapabilities? capabilities,
  }) {
    return DedicatedModeState(
      isActive: isActive ?? this.isActive,
      keepScreenAwake: keepScreenAwake ?? this.keepScreenAwake,
      hasPin: hasPin ?? this.hasPin,
      kioskModeType: kioskModeType ?? this.kioskModeType,
      capabilities: capabilities ?? this.capabilities,
    );
  }
}

/// Manages caregiver PIN protection, persistence across reboots, screen-awake
/// policy, and native Android Lock Task Mode for Dedicated Device Mode.
class DedicatedModeService {
  DedicatedModeService(this._repo);

  final Repository _repo;

  static const String keyEnabled = 'dedicated_mode_enabled';
  static const String keyKeepAwake = 'dedicated_mode_keep_awake';
  static const String keyPinHash = 'dedicated_mode_pin_hash';

  static const String deviceOwnerAdbCommand =
      'adb shell dpm set-device-owner et.aac.ethiopian_aac/.KioskDeviceAdminReceiver';

  Future<DedicatedModeState> loadState() async {
    final enabled = (await _repo.getSetting(keyEnabled)) == 'true';
    final keepAwakeRaw = await _repo.getSetting(keyKeepAwake);
    final keepAwake = keepAwakeRaw == null ? true : keepAwakeRaw == 'true';
    final pinHash = (await _repo.getSetting(keyPinHash))?.trim();
    final editPin = (await _repo.getSetting('edit_pin'))?.trim();
    final hasPin = (pinHash != null && pinHash.isNotEmpty) ||
        (editPin != null && editPin.isNotEmpty);
    final caps = await DeviceControlService.getKioskCapabilities();

    final modeType = !enabled
        ? 'none'
        : caps.isDeviceOwner
            ? 'device_owner'
            : caps.isLockTaskSupported
                ? 'screen_pinning'
                : 'app_lock_only';

    return DedicatedModeState(
      isActive: enabled,
      keepScreenAwake: keepAwake,
      hasPin: hasPin,
      kioskModeType: modeType,
      capabilities: caps,
    );
  }

  Future<void> setPin(String pin) async {
    if (!AuthSecurity.isValidPinOrPassword(pin)) {
      throw ArgumentError(
        'Caregiver PIN must be at least ${AuthSecurity.minPinLength} characters.',
      );
    }
    final hash = AuthSecurity.hashSecret(pin);
    await _repo.saveSetting(keyPinHash, hash);
  }

  Future<bool> verifyPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.isEmpty) return false;
    final storedHash = (await _repo.getSetting(keyPinHash))?.trim();
    if (storedHash != null && storedHash.isNotEmpty) {
      return AuthSecurity.verifySecret(trimmed, storedHash);
    }
    // Fallback to legacy caregiver edit_pin if dedicated PIN was not set separately.
    final legacyEditPin = (await _repo.getSetting('edit_pin'))?.trim();
    if (legacyEditPin != null && legacyEditPin.isNotEmpty) {
      return trimmed == legacyEditPin;
    }
    return false;
  }

  Future<DedicatedModeState> activate({String? newPin}) async {
    if (newPin != null && newPin.trim().isNotEmpty) {
      await setPin(newPin);
    }
    final current = await loadState();
    if (!current.hasPin) {
      throw StateError('Caregiver PIN must be set before activating Dedicated Mode.');
    }

    await _repo.saveSetting(keyEnabled, 'true');
    final startRes = await DeviceControlService.startKioskMode();
    await DeviceControlService.setKeepScreenAwake(current.keepScreenAwake);
    final caps = await DeviceControlService.getKioskCapabilities();

    return current.copyWith(
      isActive: true,
      hasPin: true,
      kioskModeType: startRes.started ? startRes.mode : 'app_lock_only',
      capabilities: caps,
    );
  }

  Future<DedicatedModeState> deactivate({
    bool normalKeepScreenAwake = false,
  }) async {
    await _repo.saveSetting(keyEnabled, 'false');
    await DeviceControlService.stopKioskMode();
    await DeviceControlService.setKeepScreenAwake(normalKeepScreenAwake);
    return loadState();
  }

  Future<DedicatedModeState> setKeepScreenAwake(
    bool keepAwake, {
    bool normalKeepScreenAwake = false,
  }) async {
    await _repo.saveSetting(keyKeepAwake, keepAwake.toString());
    final current = await loadState();
    if (current.isActive) {
      await DeviceControlService.setKeepScreenAwake(keepAwake);
    } else {
      await DeviceControlService.setKeepScreenAwake(normalKeepScreenAwake);
    }
    return current.copyWith(keepScreenAwake: keepAwake);
  }
}
