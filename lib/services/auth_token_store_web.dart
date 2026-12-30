// ignore: depend_on_referenced_packages
import 'package:web/web.dart' as web;

const _kTokenKey = 'aac_auth_token';

String? readAuthTokenImpl() {
  try {
    final v = web.window.localStorage.getItem(_kTokenKey);
    return (v == null || v.isEmpty) ? null : v;
  } catch (_) {
    return null;
  }
}

void writeAuthTokenImpl(String? token) {
  try {
    if (token == null || token.isEmpty) {
      web.window.localStorage.removeItem(_kTokenKey);
    } else {
      web.window.localStorage.setItem(_kTokenKey, token);
    }
  } catch (_) {}
}

const _kReadyKey = 'aac_account_ready';

bool readAccountReadyImpl() {
  try {
    return web.window.localStorage.getItem(_kReadyKey) == 'true';
  } catch (_) {
    return false;
  }
}

void setAccountReadyImpl(bool ready) {
  try {
    if (ready) {
      web.window.localStorage.setItem(_kReadyKey, 'true');
    } else {
      web.window.localStorage.removeItem(_kReadyKey);
    }
  } catch (_) {}
}

Future<void> initAuthTokenStoreImpl() async {}
