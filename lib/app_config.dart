/// Central configuration constants for the Ethiopian AAC application.
library;

import 'package:flutter/foundation.dart';

/// URL pointing to the remote `version.json` file used by the in-app update checker.
/// Hosted on your public GitHub updates repository (`habtshd/aac-updates`).
const String kUpdateJsonUrl =
    'https://raw.githubusercontent.com/habtshd/aac-updates/main/version.json';

/// Minimum interval between automatic background update checks (24 hours).
const Duration kAutoUpdateCheckInterval = Duration(hours: 24);

/// Network timeout for checking `version.json` (10 seconds).
const Duration kUpdateCheckTimeout = Duration(seconds: 10);

/// The deployed Cloudflare Worker. Only the Worker holds the database
/// credentials; the app never connects to the database itself.
const String kAacWorkerUrl = 'https://ethiopian-aac.habtshdelelew.workers.dev';

/// Override with `--dart-define=AAC_API_BASE=https://...`.
const String _kAacApiBaseOverride = String.fromEnvironment('AAC_API_BASE');

/// Base URL for Worker API calls: the page's own origin on the deployed web
/// app (empty string), otherwise the live Worker (web on localhost, Android,
/// desktop).
String aacWorkerBase() {
  if (_kAacApiBaseOverride.isNotEmpty) return _kAacApiBaseOverride;
  if (kIsWeb) {
    final host = Uri.base.host;
    final isLocal = host == 'localhost' || host == '127.0.0.1';
    return isLocal ? kAacWorkerUrl : '';
  }
  return kAacWorkerUrl;
}
