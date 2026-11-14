/// Central configuration constants for the Ethiopian AAC application.
library;

/// URL pointing to the remote `version.json` file used by the in-app update checker.
/// Hosted on your public GitHub updates repository (`habtshd/aac-updates`).
const String kUpdateJsonUrl =
    'https://raw.githubusercontent.com/habtshd/aac-updates/main/version.json';

/// Minimum interval between automatic background update checks (24 hours).
const Duration kAutoUpdateCheckInterval = Duration(hours: 24);

/// Network timeout for checking `version.json` (10 seconds).
const Duration kUpdateCheckTimeout = Duration(seconds: 10);
