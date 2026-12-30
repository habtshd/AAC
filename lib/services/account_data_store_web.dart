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
