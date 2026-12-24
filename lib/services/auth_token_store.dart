import 'auth_token_store_stub.dart'
    if (dart.library.js_interop) 'auth_token_store_web.dart';

/// Keeps the server login token on this device only (browser `localStorage`
/// on web, memory elsewhere). It is deliberately NOT part of the synced
/// settings or backups.
String? readAuthToken() => readAuthTokenImpl();

void writeAuthToken(String? token) => writeAuthTokenImpl(token);

/// Remembers (in the browser) that this device has had an account, so the
/// communicator still opens if the sign-in later expires.
bool readAccountReady() => readAccountReadyImpl();

void markAccountReady() => markAccountReadyImpl();
