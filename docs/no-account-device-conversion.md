# No-Account Devices -> caregiver accounts

Every installation holds a random 256-bit **installation key** (`X-AAC-Device-Key`; browser
`localStorage`, or an app-private file on mobile/desktop). The worker stores only its SHA-256 hash
on the device's existing `UA####` row in `aac_users`. No hardware fingerprinting is used.

## What happens on the first open after the update
1. The app calls `POST /api/device/claim` (key + existing device id). The key is bound to the id
   (first claim wins; a second key for a bound id gets `409 device_conflict`).
2. A device with no account is converted in **one SQL statement** (`worker/device_accounts.js`,
   `convertSql`): device row flipped to `converted` only if it was not already (this is the
   duplicate guard), caregiver account inserted, every `owner_id` row + web state + uploaded images
   re-pointed to the account (UPDATE only: nothing is deleted or copied), ledger row written.
3. The ledger is verified (nothing left on the old id, account holds at least what moved) and marked
   `verified` / `needs_review`. The original device row is never deleted.
4. The device receives `welcome` (name `Caregiver 001`, username `caregiver_001`, six-digit code)
   and the app shows "Your account is ready!". The user sets name/username/password with
   `POST /api/device/confirm`; the temporary code is then destroyed.

## Data access afterwards
`resolveOwner` (index.js -> auth.js -> device_accounts.js) maps a converted device to its account id.
A claimed device must present its key (or the owner's sign-in token) to read/write data or upload
images; unclaimed devices (old clients) behave exactly as before.
Uploaded files get `aac_media_assets.owner_id`. Files are still *read* by their unguessable key
(`/api/media/<uuid>`), because `<img>` tags carry no headers; `GET /api/device/media` lists the
caller's own files.

## Secrets
* Temporary code: PBKDF2 hash (sign-in), HMAC fingerprint under a unique index (no two live codes
  alike), AES-GCM sealed copy so the device can re-show it until setup is done (deleted on confirm).
  Expires after 30 days; the origin device gets a fresh one while setup is unfinished.
* Until credentials are confirmed: no change-PIN, no username change, no linking another device.

## Many people / many devices
* Sign in (username + password) on another device, then `POST /api/device/link`: that device then
  uses the account's data. Its own earlier data stays where it was (never merged or deleted).
* Linking is refused while the device's own account is unfinished *and* holds data.
* A signed-in person opening a new install gets it linked, not a second account.
* Lost device + forgotten password: admin portal -> device -> "Issue new temporary code".

## Known limits
* Pre-update ids (`UA0001`...) were never secret. Whoever claims one first binds it; the real owner
  then gets `device_conflict`, registers as a new device and can recover via username/admin reset.
* The key of a lost device keeps working until the password is changed AND the account is re-linked;
  there is no per-device revoke yet.
* Worker integration test: `test/worker/device_conversion.test.mjs` (needs `@electric-sql/pglite`
  installed outside the project; see the file header).
