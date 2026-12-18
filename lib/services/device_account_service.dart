import 'account_api.dart';
import 'device_identity.dart';

/// What a person sees the first time they open the app after their device was
/// turned into an account: the details the server assigned.
class DeviceWelcome {
  const DeviceWelcome({
    required this.displayName,
    required this.username,
    required this.tempCode,
    required this.expiresAt,
  });

  factory DeviceWelcome.fromJson(Map<dynamic, dynamic> j) => DeviceWelcome(
        displayName: (j['display_name'] ?? '').toString(),
        username: (j['username'] ?? '').toString(),
        tempCode: (j['temp_code'] ?? '').toString(),
        expiresAt: (j['expires_at'] as num?)?.toInt() ?? 0,
      );

  final String displayName;
  final String username;
  final String tempCode;
  final int expiresAt;
}

/// The server's answer about this installation.
class DeviceClaim {
  const DeviceClaim({
    required this.deviceId,
    required this.status,
    required this.convertedNow,
    this.account,
    this.welcome,
  });

  factory DeviceClaim.fromJson(Map<dynamic, dynamic> j) {
    final device = (j['device'] as Map?) ?? const {};
    return DeviceClaim(
      deviceId: (device['id'] ?? '').toString(),
      status: (device['status'] ?? 'pending').toString(),
      convertedNow: j['converted_now'] == true,
      account: j['account'] is Map ? AccountInfo.fromJson(j['account'] as Map) : null,
      welcome: j['welcome'] is Map ? DeviceWelcome.fromJson(j['welcome'] as Map) : null,
    );
  }

  final String deviceId;

  /// converted | linked | has_account | pending
  final String status;
  final bool convertedNow;
  final AccountInfo? account;

  /// Present until the person has chosen their own credentials.
  final DeviceWelcome? welcome;

  bool get needsSetup => welcome != null;
}

/// Registers this installation with the server and asks for its account.
class DeviceAccountService {
  DeviceAccountService({AccountApi? api}) : _api = api ?? AccountApi();

  final AccountApi _api;

  /// Returns null when the server cannot be reached; the app keeps working
  /// offline and asks again the next time it starts.
  Future<DeviceClaim?> claim() async {
    try {
      return await _claimOnce();
    } on AccountApiException catch (e) {
      if (e.code == 'device_conflict') {
        // The saved device id belongs to another installation (for example a
        // copied browser profile). Start a fresh device record instead.
        await DeviceIdentity.forgetDeviceId();
        try {
          return await _claimOnce();
        } on AccountApiException {
          return null;
        }
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<DeviceClaim> _claimOnce() async {
    final claim = DeviceClaim.fromJson(await _api.claimDevice());
    if (claim.deviceId.isNotEmpty) {
      await DeviceIdentity.rememberDeviceId(claim.deviceId);
    }
    return claim;
  }
}
