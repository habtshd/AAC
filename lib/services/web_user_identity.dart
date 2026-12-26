import 'package:flutter/foundation.dart' show kIsWeb;

import 'web_user_identity_stub.dart'
    if (dart.library.js_interop) 'web_user_identity_web.dart'
    if (dart.library.io) 'web_user_identity_io.dart';

/// Returns a persistent per-browser user identifier on Web (`localStorage`),
/// or `'local_user'` on native mobile/desktop.
String getWebUserId() => getWebUserIdImpl();

/// On Web, makes sure a readable sequential ID (e.g. `UA0001`) is stored for
/// new browsers. Existing IDs are kept. Falls back silently when offline.
Future<void> ensureWebUserId() => ensureWebUserIdImpl();

/// A random 128-bit ID generated once per app installation and kept on the
/// device. It proves which installation is asking, so a stranger who guesses a
/// device ID (UA0001...) still cannot read or change that device's data. It is
/// random, not derived from hardware. Empty on native builds.
String getInstallId() => getInstallIdImpl();

/// Switches this installation to another device's data after a verified
/// account recovery or link (call [reloadApp] afterwards).
void setWebUserId(String id) => setWebUserIdImpl(id);

/// Reloads the web app so it loads the data of the (new) device ID.
void reloadApp() => reloadAppImpl();

/// Whether this browser has already been offered its automatic account.
bool wasAccountPromptShown() => wasAccountPromptShownImpl();

void markAccountPromptShown() => markAccountPromptShownImpl();

/// Headers that identify this device and installation to the server.
///
/// A web app on localhost calls the live server across origins, and that server
/// does not yet allow the install header: the browser would block every request
/// ("Could not reach the server"). So it is left out there.
Map<String, String> webIdentityHeaders() {
  final host = Uri.base.host;
  final localWeb = kIsWeb && (host == 'localhost' || host == '127.0.0.1');
  final install = localWeb ? '' : getInstallId();
  return <String, String>{
    'X-AAC-User-Id': getWebUserId(),
    if (install.isNotEmpty) 'X-AAC-Install-Id': install,
  };
}
