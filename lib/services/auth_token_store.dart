import 'auth_token_store_stub.dart'
    if (dart.library.js_interop) 'auth_token_store_web.dart'
    if (dart.library.io) 'auth_token_store_io.dart';

/// Loads the saved sign-in. Call once before the token is first read.
Future<void> initAuthTokenStore() => initAuthTokenStoreImpl();

/// Keeps the server login token on this device only (browser `localStorage`
/// on web, a private app file elsewhere). It is deliberately NOT part of the
/// synced settings or backups.
String? readAuthToken() => readAuthTokenImpl();

void writeAuthToken(String? token) => writeAuthTokenImpl(token);

/// Remembers (in the browser) that this device has had an account, so the
/// communicator still opens if the sign-in later expires.
bool readAccountReady() => readAccountReadyImpl();

void markAccountReady() => markAccountReadyImpl();
