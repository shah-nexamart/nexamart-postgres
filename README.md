# NexaMart PostgreSQL

Use PostgreSQL 16 and apply the numbered SQL migrations in order, once per database. The [stack initializer](https://github.com/shah-nexamart/nexamart-services) provisions an application login that inherits nexamart_app. The services share a transaction boundary for inventory, order lines, COD payments and event delivery. Set vendor identity only within transactions.

Seeds are for fresh disposable environments. They create predictable demo accounts and example orders. `queries/full_crud.sql` exercises Create/Read/Update/Delete and RLS isolation for every marketplace entity as the `marketplace` role inside a rolled-back transaction. `queries/benchmark.sql` measures the seeded indexes without and with each index inside a rolled-back transaction; see `docs/postgres-benchmark.md` for methodology, `EXPLAIN (ANALYZE, BUFFERS)` guidance and the results table. The vendor revenue report tracks delivered orders (excluding refunds and cancellations), matching payout eligibility.

MongoDB setup and verification live in `mongo/` (`setup.js`, `verify.js`, `atlas-search-index.json`, `README.md`); the architecture comparison is in `docs/postgresql-vs-mongodb.md`.

When upgrading an existing database, back it up first. Migration 008 disables direct login for the old group role, so provision a separate application login as shown in init.sh. Do not replay seeds on existing data.
