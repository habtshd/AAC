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

**What is left for the owner (not done automatically).**

1. Rotate the Neon database password and update the Worker secret
   (`DATABASE_URL`). Treat the old password as compromised.
2. Replace the direct-database sync and subscription backends with Worker
   endpoints, then remove the connection string from the app and from history.
3. Until step 2 ships, installed apps keep working only with the old password,
   so rotation and the app release must be coordinated.
