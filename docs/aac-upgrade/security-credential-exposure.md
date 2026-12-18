# Security: database credential shipped in the app

**Finding.** The production Neon database connection string, including the
database owner's password, is a compile-time constant in `lib/app_config.dart`
and therefore ships inside every copy of the app. It is used directly by:

* `lib/services/sync_service.dart` (`NeonPostgresSyncBackend`)
* `lib/services/subscription_service.dart` (`NeonPostgresSubscriptionBackend`)

It is also in git history, and some tests reference it.

**Impact.** Anyone who unpacks the app can read or change every table,
including accounts, clinic data, payments and subscriptions. This bypasses all
server-side checks in `worker/` (clinic isolation, owner-only payment
confirmation, seat rules). The clinic and payment features are only as safe as
this credential is secret, and it is not secret.

**What this work did.** All new clinic and payment features talk to the Worker
only. Payment confirmation, prices and tenant isolation are enforced there.

**Update (branch `claude/move-db-password-to-worker`).** The app no longer
holds the connection string. Trial sync, phone + PIN sign-in and PRO records
now go through Worker routes in `worker/legacy.js` (`/api/legacy/*`). The PIN
is checked on the server, PIN hashes are no longer sent to the app, a sync can
no longer replace an existing PIN, and wrong PINs are rate limited. The
connection string is also gone from the test that held it. It is still in git
history, so rotating the password is what makes the old value useless.

**What is left for the owner (not done automatically).**

1. Rotate the Neon database password and update the Worker secret
   (`DATABASE_URL`). Treat the old password as compromised.
2. Replace the direct-database sync and subscription backends with Worker
   endpoints, then remove the connection string from the app and from history.
3. Until step 2 ships, installed apps keep working only with the old password,
   so rotation and the app release must be coordinated.
