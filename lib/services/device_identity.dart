import 'dart:convert';
import 'dart:math';

import 'auth_token_store.dart';
import 'device_key_store.dart';
import 'web_user_identity.dart';

/// The persistent, random identity of THIS installation.
///
/// The installation key is 256 random bits from a secure generator. It is not
/// derived from hardware, accounts or people: one person can use many
/// installations and one installation can be used by many people. The server
/// stores only a hash of it and uses it to recognise a previously used device.
class DeviceIdentity {
  DeviceIdentity._();

  static const _keyName = 'installation_key';
  static const _idName = 'device_user_id';
  static final RegExp _valid = RegExp(r'^[A-Za-z0-9_-]{32,128}$');
  static String? _key;

  static String generateKey() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Loads (or creates, once) the installation key and the saved device id.
  static Future<void> init() async {
    var stored = await readDeviceValue(_keyName);
    if (stored == null || !_valid.hasMatch(stored)) {
      stored = generateKey();
      await writeDeviceValue(_keyName, stored);
    }
    _key = stored;
    final id = await readDeviceValue(_idName);
    if (id != null && id.isNotEmpty) adoptDeviceUserId(id);
  }

  /// The installation key (created on first use if [init] has not run).
  static String get key {
    final k = _key;
    if (k != null) return k;
    final fresh = generateKey();
    _key = fresh;
    writeDeviceValue(_keyName, fresh);
    return fresh;
  }

  /// Remembers the id the server gave this device.
  static Future<void> rememberDeviceId(String id) async {
    adoptDeviceUserId(id);
    await writeDeviceValue(_idName, id);
  }

  /// Drops the saved id so the next claim registers a new device record.
  static Future<void> forgetDeviceId() async {
    forgetDeviceUserId();
    await writeDeviceValue(_idName, null);
  }

  /// Test hook.
  static void debugSetKey(String? k) => _key = k;
}

/// Headers every server call from this device carries: who the device is, the
/// proof that it is that device, and the sign-in token when there is one.
Map<String, dynamic> deviceHeaders({bool withToken = true}) {
  final token = readAuthToken();
  return <String, dynamic>{
    'X-AAC-User-Id': getWebUserId(),
    'X-AAC-Device-Key': DeviceIdentity.key,
    if (withToken && token != null && token.isNotEmpty)
      'Authorization': 'Bearer $token',
  };
}
