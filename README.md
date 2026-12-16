# NexaMart PostgreSQL

Use PostgreSQL 16 and apply the numbered SQL migrations in order, once per database. The [stack initializer](https://github.com/shah-nexamart/nexamart-services) provisions an application login that inherits nexamart_app. The services share a transaction boundary for inventory, order lines, COD payments and event delivery. Set vendor identity only within transactions.

Seeds are for fresh disposable environments. They create predictable demo accounts and example orders. To inspect the vendor index on a demo database, run queries/benchmark.sql. The before and after plans share a transaction that rolls back the temporary index drop. The vendor revenue report tracks orders excluding refunds and cancellations. Payout eligibility is limited to delivered sales.

When upgrading an existing database, back it up first. Migration 008 disables direct login for the old group role, so provision a separate application login as shown in init.sh. Do not replay seeds on existing data.
