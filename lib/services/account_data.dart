import 'dart:convert';

import 'account_data_store_stub.dart'
    if (dart.library.js_interop) 'account_data_store_web.dart'
    if (dart.library.io) 'account_data_store_io.dart';
import 'auth_token_store.dart';

/// Decides whose tiles are open on this device.
///
/// Every account has its own tiles, folders, favourites and settings. On a
/// phone each account has its own database file; on the web each account has
/// its own device ID on the server. Tiles made before accounts were separated
/// go to the first account that signs in.

Map<String, String> _saved = <String, String>{};

/// Loads what was saved. Call once at start-up, before [openAccountId] is used.
Future<void> initAccountData() async {
  _saved = <String, String>{};
  try {
    final raw = jsonDecode(await readAccountDataImpl() ?? '{}') as Map;
    for (final e in raw.entries) {
      if (e.value is String) _saved['${e.key}'] = e.value as String;
    }
  } catch (_) {}
}

Future<void> _save() async {
  try {
    await writeAccountDataImpl(jsonEncode(_saved));
  } catch (_) {
    // Storage full or blocked: still right until the app is closed.
  }
}

/// The account named in a sign-in token. The server checks the signature; here
/// it is only read to choose which tiles to show, so it also works offline.
String? accountIdFromToken(String? token) {
  try {
    final part = (token ?? '').split('.').first;
    if (part.isEmpty) return null;
    final json = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(part)))) as Map;
    final id = json['sub'];
    return id is String && RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(id)
        ? id
        : null;
  } catch (_) {
    return null;
  }
}

String? get signedInAccountId => accountIdFromToken(readAuthToken());

/// The account whose tiles are open now. Kept after an expired sign-in or a
/// sign-out, so the same person finds their own tiles again.
String? get openAccountId => _saved['open'];

/// True when the signed-in account is not the one whose tiles are open.
bool get accountDataSwitchPending {
  final id = signedInAccountId;
  return id != null && id != openAccountId;
}

/// Marks the signed-in account's data as open and returns its database file.
Future<String> openAccountDatabaseName() async {
  final id = signedInAccountId ?? openAccountId;
  if (id == null) return 'aac.db';
  if (_saved['first'] != id || openAccountId != id) {
    _saved.putIfAbsent('first', () => id);
    _saved['open'] = id;
    await _save();
  }
  return _saved['first'] == id ? 'aac.db' : 'aac_$id.db';
}

/// Whether the tiles on this phone belong to nobody yet, so the account that
/// is signing in takes them over and nothing has to be reloaded.
bool get accountDataUnclaimed => openAccountId == null;

/// The device ID this browser last used for [accountId] (web only).
String? savedOwnerFor(String accountId) => _saved['owner_$accountId'];

/// Remembers that [accountId]'s data, stored under [ownerId], is open (web).
Future<void> saveOpenOwner(String accountId, String ownerId) async {
  _saved['open'] = accountId;
  _saved['owner_$accountId'] = ownerId;
  await _save();
}

/// Reopens the app with the signed-in account's tiles. Set by main(); null in
/// tests that do not start the whole app.
Future<void> Function()? reopenWithAccountData;

/// Changes of [ownerId] that the server has not confirmed yet (web only).
Future<String?> readPendingOps(String ownerId) => readPendingOpsImpl(ownerId);

Future<void> writePendingOps(String ownerId, String? data) =>
    writePendingOpsImpl(ownerId, data);
