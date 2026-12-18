import 'web_user_identity_stub.dart'
    if (dart.library.js_interop) 'web_user_identity_web.dart';

/// Returns a persistent per-browser user identifier on Web (`localStorage`),
/// or `'local_user'` on native mobile/desktop.
String getWebUserId() => getWebUserIdImpl();

/// On Web, makes sure a readable sequential ID (e.g. `UA0001`) is stored for
/// new browsers. Existing IDs are kept. Falls back silently when offline.
Future<void> ensureWebUserId() => ensureWebUserIdImpl();

/// Adopts the device id the server assigned (web: stored in `localStorage`).
void adoptDeviceUserId(String id) => adoptDeviceUserIdImpl(id);

/// Forgets the stored device id so the server can register a fresh device.
void forgetDeviceUserId() => forgetDeviceUserIdImpl();
