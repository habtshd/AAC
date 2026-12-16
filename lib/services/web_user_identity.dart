import 'web_user_identity_stub.dart'
    if (dart.library.js_interop) 'web_user_identity_web.dart';

/// Returns a persistent per-browser user identifier on Web (`localStorage`),
/// or `'local_user'` on native mobile/desktop.
String getWebUserId() => getWebUserIdImpl();
