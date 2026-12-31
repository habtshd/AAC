// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

const _key = 'aac_account_data';

Future<String?> readAccountDataImpl() async {
  try {
    return web.window.localStorage.getItem(_key);
  } catch (_) {
    return null;
  }
}

Future<void> writeAccountDataImpl(String data) async {
  try {
    web.window.localStorage.setItem(_key, data);
  } catch (_) {}
}

String _pendingKey(String ownerId) => 'aac_pending_ops_$ownerId';

Future<String?> readPendingOpsImpl(String ownerId) async =>
    web.window.localStorage.getItem(_pendingKey(ownerId));

Future<void> writePendingOpsImpl(String ownerId, String? data) async {
  if (data == null) {
    web.window.localStorage.removeItem(_pendingKey(ownerId));
  } else {
    web.window.localStorage.setItem(_pendingKey(ownerId), data);
  }
}
