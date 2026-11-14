/// Central configuration constants for the Ethiopian AAC application.
library;

/// URL pointing to the remote `version.json` file used by the in-app update checker.
/// Must be an HTTPS URL (`https://...`). Replace with your actual server URL.
const String kUpdateJsonUrl = 'https://YOUR-HOST/version.json';

/// Minimum interval between automatic background update checks (24 hours).
const Duration kAutoUpdateCheckInterval = Duration(hours: 24);

/// Network timeout for checking `version.json` (10 seconds).
const Duration kUpdateCheckTimeout = Duration(seconds: 10);
