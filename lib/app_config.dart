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

/// Neon Serverless PostgreSQL connection string for storing user registration,
/// daily app usage count, and 2-month (60-day) free trial period when online.
const String kNeonDatabaseUrl =
    'postgresql://neondb_owner:npg_yQDwr0eMnj3k@ep-hidden-rice-bdfhqlol-pooler.c-8.us-east-2.aws.neon.tech/neondb?sslmode=require&channel_binding=require';
