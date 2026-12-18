# Payments and pricing (monthly and yearly)

No real payment is taken anywhere in the app. There is no payment gateway.
People pay **outside** the app (Telebirr, CBE Birr, a bank transfer, cash) and
send the receipt reference. The app owner checks it against the real receipt in
the admin portal and confirms or rejects it. Only a confirmation changes access.

## Prices

| Plan | Independent caregiver | Clinic (per caregiver seat) |
| --- | --- | --- |
| Monthly | 1,200 Birr | 1,200 Birr |
| Yearly | 12,000 Birr | 12,000 Birr per seat |

**Standard price: 1,200 Birr per month.** It is only the default. The owner
changes it in *Admin → Pricing & Methods*, and the server setting always wins
(`personal_price_birr`, `clinic_seat_price_birr`). The app contains no price.

### Yearly price: 12,000 Birr (10 months charged, 2 months free)

Twelve monthly payments would cost 14,400 Birr. The yearly plan charges ten
months, so it saves 2,400 Birr (16.7%). Why ten:

* **Easy to explain.** "Pay for 10 months, get 12" and a round 12,000 Birr.
* **Rewards commitment** with a real saving without making the monthly plan
  look expensive.
* **Fewer manual steps.** Every payment is a receipt that a person verifies by
  hand. One yearly payment replaces twelve, for the caregiver and for the owner.
* **Adjustable.** `yearly_months_charged` (1-12) is a server setting, so the
  discount can be changed without a new app release.

## Payment methods

A server-configurable list (Telebirr, CBE Birr, CBE transfer, Awash, Dashen,
Bank of Abyssinia, cash). Each has a label, an on/off switch and free-text
instructions. **Instructions are empty by default: no account numbers are
invented.** Until the owner fills them in, the payment screen tells people to
contact the app owner.

## How a payment works

1. Choose monthly or yearly (and, for a clinic, the seats).
2. Server creates an `awaiting_payment` row with the amount it computed itself
   (the client's amount is ignored).
3. Person pays outside the app, picks the method, types the receipt reference.
4. Row becomes `submitted`. **Nothing is active yet.**
5. Owner confirms. One atomic SQL statement marks the payment confirmed and
   extends the subscription (30 or 365 days, stacked on any unexpired time).
   A second confirm is refused. A reference cannot be reused.

Clinics: yearly clinics get a 365-day period. Extra seats mid-term are charged
only for the remaining days (rounded up, never above a full term). Reducing
seats never refunds.

## Endpoints

* Public: `GET /api/auth/billing/plans`, `GET /api/org/plans`
* Independent caregiver (signed in): `GET /api/auth/billing/me`,
  `POST /api/auth/billing/checkout {cycle}`,
  `POST /api/auth/billing/payments/:id/reference {reference, method}`,
  `POST /api/auth/billing/payments/:id/cancel`
* Clinic admin: `/api/org/admin/billing/*` (checkout takes `billing_cycle`,
  reference takes `method`)
* Owner: `GET /api/admin/billing/payments`,
  `POST /api/admin/billing/payments/:id {action: confirm|reject, note}`,
  `/api/admin/orgs/:id/payments/:pid`, `GET|POST /api/admin/clinic-settings`

## Not done on purpose (goes live only with the owner)

* Real gateway / automatic verification (Telebirr API, bank webhooks).
* Setting the production price and the real account numbers.
* Deploying the worker and applying the new tables to the live database.
* The older local "PRO" flow (`ProSubscriptionPage`, 499 / 5,329 Birr
  constants, activation from a typed reference without server check) is
  unchanged and still reachable from the free-trial screens. The caregiver
  portal no longer uses it. Retire it when the owner is ready.
