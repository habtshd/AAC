# Worker tests (clinic organizations)

These drive the real worker `fetch` handler against an in-process Postgres
([PGlite](https://github.com/electric-sql/pglite)), so no network, Neon account
or deployed worker is involved. Nothing here is part of the app build.

```sh
cd worker/test
npm i --no-save @electric-sql/pglite   # test-only, not added to any manifest
node clinic_flow.test.mjs    # acceptance flow, tenant isolation, security checks
node clinic_rules.test.mjs   # concurrency, seat rules, expiry/renewal, recovery, rate limit
node make_fixtures.mjs       # regenerates test/fixtures/clinic/*.json used by the Flutter tests
```

Each script prints PASS/FAIL lines and `ALL PASSED` at the end.
