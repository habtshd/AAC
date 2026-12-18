# No-Account Devices → registered caregiver accounts

Every device that uses the app without signing up (a **No-Account Device**) is
turned into an Individual Caregiver account the first time it opens the new
version. Nothing is copied, moved or deleted.

## How it works

| Piece | Where |
|---|---|
| Installation ID: random 128-bit, generated once per install, kept in `localStorage` (`aac_install_id`), sent as `X-AAC-Install-Id`. No hardware fingerprinting. Only its SHA-256 is stored (`aac_installations`). | `lib/services/web_user_identity_web.dart`, `worker/conversion.js` |
| Device (owner) ID `UA0001…` is still the data key. All content rows keep `owner_id = UA…`. | unchanged |
| Conversion: one atomic SQL statement creates the account, the `aac_device_conversions` row, the ownership links and a before-snapshot of row counts. Duplicate conversions are impossible (primary key on `owner_id`). | `convertDevice()` |
| Ownership moves by link, not by rewrite: `aac_users.account_id`, `aac_media_assets.account_id`, `aac_accounts.device_user_id`. Image storage keys and every original row are untouched. | |
| Verification: `verifyConversion()` recounts what the account owns and compares with the snapshot; `verified_at` is stored. Original device records are never deleted. | `GET /api/device/verify` |
| Default account: `Caregiver 001` / `caregiver_001` / random 6-digit temporary code (uniform, CSPRNG; stored only as PBKDF2 hash + keyed HMAC). | |
| First access: `POST /api/device/status` returns name, username and (only to the owning installation) the code. Dialog: `lib/ui/device_account_gate.dart`. | |
| Set permanent credentials: `POST /api/device/confirm` (needs installation proof **and** the temporary code). Until then the account cannot get a session token, so it can reach no sensitive operation. | |
| Sign in: `POST /api/device/login` (username + password). The temporary code is never a login. | |
| Several devices, one person: signed-in device → `POST /api/device/link-code` (10 min, single use) → new device → `POST /api/device/link`. | Profile → "Link another device" / "I have a link code" |
| Lost / replaced device, or another person on a shared device: `POST /api/device/recover` with username + password, optionally revoking all other installations. | First-access dialog → "Restore my data" |
| Data protection: once a device is converted, `/api/web-state`, `/api/sync/ops` and `POST /api/library` require a recognised installation. | `guardConvertedOwner()` |
| Admin: **No-Account Devices** section (total, active in 30 days, first seen, last activity, images, conversion status, username, conversion date, conversion/confirmation rates). | `worker/admin.js`, `lib/ui/admin_devices_view.dart` |

One device is not assumed to be one person: ownership belongs to the account, an
installation is only a key to it, a person can hold several installations, and a
second person on a shared device uses "Restore my data" with their own account.

## Tests

* Worker, against a real Postgres (never production): `scripts/test_device_conversion.mjs` (82 checks: account creation, data untouched, image ownership, credential change, lock-out, duplicate prevention incl. parallel requests, link, recovery, admin analytics).
  `PGURL=postgres://… NODE_PATH=<dir with the pg package> node scripts/test_device_conversion.mjs`
* Flutter: `test/device_account_gate_test.dart`, `test/admin_dashboard_test.dart`.

## Rolling out (not done automatically)

1. Deploy the Worker. The new tables/columns are created on first use (`ensureConversionSchema`), all additive.
2. Deploy the web build. Each existing device converts the next time it is opened.
3. Optional: set a Cloudflare rate-limit rule on `/api/device/*`.

## Known limits

* Existing devices have no secret yet, so the first installation that opens the new version of a device is bound to it ("trust on first use"). Until then the device ID (`UA…`) is the only proof, exactly as before. Devices that are never opened again stay in that state.
* Linked devices share one data set (same owner ID). Merging two separate data sets into one is not implemented.
* A brand-new empty install also gets an (empty) automatic account; "Restore my data" then points it at the real data.
* Native (non-web) builds have no server-side device ID, so they are not converted.
