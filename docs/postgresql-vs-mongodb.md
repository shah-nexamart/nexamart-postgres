# PostgreSQL vs MongoDB in NexaMart

NexaMart deliberately uses two databases for two different jobs. **PostgreSQL 16 is the transactional system of record** for identity, catalog ownership, inventory, orders, order items, payments, reviews and payouts. **MongoDB 7 is the read/discovery side** for the denormalized product projection, buyer carts, product-view telemetry, cached embedding vectors and support chat threads. This is not a "which database is better" contest in the abstract; the repository shows a pragmatic polyglot split, with clear trade-offs and a few rough edges worth knowing about.

The split is visible in a single file. `services/src/shared.ts` creates both clients:

```ts
export const db = new PrismaClient();
export const mongo = new MongoClient(
  process.env.MONGO_URL || "mongodb://127.0.0.1:57018",
  { serverSelectionTimeoutMS: 3000 },
);
export const docs = mongo.db("nexamart");
```

`db` (Prisma/PostgreSQL) backs the users, products and orders services. `docs` (MongoDB database `nexamart`) backs the catalog projection, carts and activity in `services/src/products.ts`. The AI engine reads PostgreSQL directly for order/review facts and MongoDB for catalog vectors, review-chunk caches and support conversations (`ai-engine/main.py`).

## What lives in PostgreSQL

PostgreSQL owns everything where **a wrong answer costs money or leaks data**. Migrations `001`–`012` define three schemas (`identity`, `catalog`, `sales`) with real relational constraints:

- Foreign keys and cascades between `identity.users`, `identity.vendors`, `catalog.categories`, `catalog.products`, `catalog.product_images`, `sales.orders`, `sales.order_items`, `sales.payments`, `catalog.reviews` and `sales.payouts`.
- Check constraints such as `products.price >= 0`, `order_items.quantity > 0`, valid order/payment statuses, `vendors.commission_rate BETWEEN 0 AND 100`, and `payouts.amount > 0` (`postgres/migrations/003`–`008`).
- Unique constraints on user email, vendor store slug, `(vendor_id, sku)`, product slug, `order_number`, `(product_id, user_id)` for one review per buyer/product, and the idempotency index `one_checkout(user_id, request_key)`.
- Triggers (`set_updated_at`) and partial indexes such as `idx_products_status ... WHERE deleted_at IS NULL`, `idx_orders_user ... WHERE deleted_at IS NULL` and `idx_reviews_product ... WHERE deleted_at IS NULL`.
- Schema-qualified tables with `security_invoker` compatibility views in `public` (`009_service_schemas.sql`) so older callers can still read `products`, `orders` and similar names.

### Transactions and invariants: checkout

The clearest argument for PostgreSQL is checkout in `services/src/orders.ts`. Placing an order is one transaction that:

1. Scopes the transaction to the buyer and enables the controlled inventory bypass (`SET LOCAL app.checkout = 'yes'`).
2. Locks the buyer row `FOR UPDATE` and checks the idempotency key (`user_id`, `request_key`) so retries return the same order or reject a mismatched payload.
3. Sorts line items by `product_id` to avoid deadlocks, then atomically decrements stock with a conditional `updateMany`: active product, non-deleted, approved vendor, active vendor user, `stock_quantity >= quantity`.
4. Snapshots `product_name`, `unit_price`, `line_total` and `vendor_id` into `order_items`, applies the shipping setting from `identity.settings`, validates the client's expected total, creates the order, items, payment row and outbox event in the same transaction.

Core excerpt:

```ts
await scope(tx, user);
await inventory(tx); // SET LOCAL app.checkout = 'yes'
await tx.$queryRaw`SELECT id FROM users WHERE id=${user.id}::uuid FOR UPDATE`;
// ...
const available = await tx.products.updateMany({
  where: {
    id: product_id,
    deleted_at: null,
    status: "active",
    stock_quantity: { gte: quantity },
    vendors: { status: "approved", deleted_at: null, users: { is_active: true, role: "vendor" } },
  },
  data: { stock_quantity: { decrement: quantity } },
});
if (!available.count) throw new ConflictException("An item is unavailable in the requested quantity");
```

MongoDB has multi-document transactions in replica sets, but NexaMart does not use them for checkout; the demo/tests run against a standalone `mongo:7` container where transactions are unavailable. More importantly, the stock/price/payment invariants are naturally relational and already enforced by PostgreSQL constraints and a single ACID commit.

### Row-level security in PostgreSQL

PostgreSQL also carries the authorisation boundary. Rather than trusting every query to remember `WHERE user_id = ...`, migration `011_rls_isolation.sql` enables row-level security on all tenant tables. Policies call small `STABLE` helper functions:

```sql
CREATE OR REPLACE FUNCTION sales.current_user_uuid() RETURNS uuid
LANGUAGE sql STABLE AS $$
  SELECT NULLIF(current_setting('app.current_user_id', true), '')::uuid
$$;
```

The application role `marketplace` (inheriting `nexamart_app`) is not the table owner and has no `BYPASSRLS`. Every service transaction calls `scope(tx, user)` which sets local GUCs with `set_config(..., true)`:

```ts
export async function scope(tx: Prisma.TransactionClient, user: Actor) {
  await tx.$queryRaw`SELECT set_config('app.current_user_id',${user.id},true)`;
  if (user.role === "admin") {
    await tx.$queryRaw`SELECT set_config('app.is_admin','yes',true)`;
    await tx.$queryRaw`SELECT set_config('app.current_vendor_id','',true)`;
  } else if (user.role === "vendor" && user.vendor) {
    await tx.$queryRaw`SELECT set_config('app.current_vendor_id',${user.vendor},true)`;
    await tx.$queryRaw`SELECT set_config('app.is_admin','no',true)`;
  } else {
    await tx.$queryRaw`SELECT set_config('app.current_vendor_id','',true)`;
    await tx.$queryRaw`SELECT set_config('app.is_admin','no',true)`;
  }
}
```

Policies separate read/write/delete. For example, buyers can insert only their own reviews, vendors cannot update another vendor's order items, only admins can hard-delete orders/payments, and `catalog.products` has a public `visible_products` read policy plus an owner/admin `manage_products` policy and a transaction-only `checkout_inventory` policy. The outbox worker uses `app.outbox_worker = 'yes'` only inside its transaction. `postgres/queries/full_crud.sql` runs as `marketplace` inside a rolled-back transaction and asserts both allowed CRUD and forbidden cross-user/cross-vendor operations, so RLS is tested behaviourally rather than assumed.

## What lives in MongoDB

MongoDB owns data whose shape changes fast, is read as a document, or is naturally a cache/event/log:

- `catalog`: denormalized product projection built from PostgreSQL by `syncCatalog()` in `services/src/products.ts`. Each document is keyed by `product_id` (the PostgreSQL UUID), not `_id`.
- `carts`: one document per buyer containing the full `items` array, with a unique index on `user_id`.
- `activity`: product-view events with a 30-day TTL index on `at` (`expireAfterSeconds: 2592000`).
- `review_chunks`: per-product cached review chunks and embedding vectors, keyed by `_id = str(product_id)` (`ai-engine/main.py`).
- `chats`: buyer support threads keyed by `account` + `conversation`, storing the last 40 messages and the last order number (`ai-engine/main.py`).

### Flexible product attributes without schema churn

PostgreSQL stores raw attributes in `catalog.products.attributes jsonb`, but the typed query/display shape is projected into MongoDB. `catalogSpecs()` in `services/src/products.ts` coerces numeric/boolean-looking strings and keeps only type-appropriate keys:

```ts
const typeFields: Record<string, string[]> = {
  phones: ["brand", "model", "storage_gb", "ram_gb", "battery_mah", "camera_mp", "color"],
  laptops: ["brand", "model", "cpu", "ram_gb", "storage_gb", "screen_inches", "color"],
  kitchen: ["brand", "material", "color", "capacity_ml", "dimensions"],
  // ...
};
function coerce(value: unknown) {
  if (typeof value !== "string") return value;
  const trimmed = value.trim();
  if (trimmed && /^-?\d+(?:\.\d+)?$/.test(trimmed)) return Number(trimmed);
  if (trimmed === "true") return true;
  if (trimmed === "false") return false;
  return value;
}
```

`syncCatalog()` bulk-upserts active products and removes documents that are no longer visible:

```ts
await collection.bulkWrite(
  rows.map((p) => {
    const productType = p.categories?.slug ?? "general";
    return {
      updateOne: {
        filter: { product_id: p.id },
        update: {
          $set: {
            product_id: p.id, name: p.name, description: p.description,
            category: p.categories?.name, product_type: productType,
            specs: catalogSpecs(p.attributes, productType),
            attributes: p.attributes, slug: p.slug, vendor_id: p.vendor_id,
          },
        },
        upsert: true,
      },
    };
  }),
);
await collection.deleteMany({ product_id: { $nin: rows.map((p) => p.id) } });
```

Notice what is **not** in `catalog`: price and stock. Those live in PostgreSQL and are rechecked at checkout. The Mongo projection is for fast catalog/AI reads, not for charging customers. This is a good design choice: the storefront product list itself comes from Prisma/PostgreSQL (`db.products.findMany`), while MongoDB stores the typed specs used by AI/support lookups and performance joins, prepares a text index (`catalog_text`, currently exercised by `mongo/verify.js` rather than a service route), caches embeddings and backs vendor performance analytics.

### Carts, telemetry and AI caches

Carts are a single document per buyer. `PUT /api/cart` replaces the `items` array atomically:

```ts
await carts.updateOne(
  { user_id: user.id },
  { $set: { items } },
  { upsert: true },
);
```

The unique `carts.user_id` index prevents two cart documents for the same buyer; `items` is capped at 50 lines, each product unique, quantity 1–99 (zod `cart` schema in `shared.ts`, mirrored by the `$jsonSchema` validator in `mongo/setup.js`). `mongo/verify.js` additionally demonstrates atomic `$push` upserts for single-line additions. Product detail views append lightweight `activity` documents; MongoDB's TTL monitor later removes events older than 30 days.

The AI engine uses MongoDB in three distinct ways:

1. **Lazy vector cache on `catalog`.** `semantic_search()` loads catalog documents (minus `attributes`), computes a SHA-256 digest of `model + name + category + description`, and only re-embeds documents whose `model_digest` or `embedding` is missing/stale. With no external provider it uses the deterministic 256-dimensional `local-hash-256-v1` model (`ai-engine/embeddings.py`); setting `OPENAI_API_KEY` and `OPENAI_EMBEDDING_MODEL` switches providers and automatically invalidates the cache by model/digest.
2. **Review retrieval cache in `review_chunks`.** `_store_review_chunks()` replaces one document keyed by the product UUID `_id`, containing `model`, `model_digest`, `chunks: [{ text, embedding }]` and `updated_at`. If PostgreSQL reviews change, the next summary recomputes chunks and digest and replaces the document.
3. **Support thread memory in `chats`.** `db.chats.update_one({"account": ..., "conversation": ...}, {"$set": {...last 40 messages..., at}}, upsert=True)`. `mongo/setup.js` adds the unique `{account: 1, conversation: 1}` index because the application queries and upserts on exactly that pair.

When `ATLAS_SEARCH_INDEX` is set, `/api/ai/search` switches from local embedding ranking to Atlas Search:

```python
if os.getenv("ATLAS_SEARCH_INDEX"):
    return [d["product_id"] for d in catalog.aggregate([
        {"$search": {"index": os.environ["ATLAS_SEARCH_INDEX"],
                     "text": {"query": q, "path": ["name", "description"], "fuzzy": {"maxEdits": 1}}}},
        {"$limit": 24}])]
```

`mongo/atlas-search-index.json` supplies the matching `catalog_search` definition. On local mongod, `$search` is unavailable, so the setup script skips Atlas index creation cleanly and verification reports `SKIP`; the dense-embedding path remains the default.

### One concrete MongoDB pipeline issue

Running the real `GET /api/catalog/performance` pipeline in `mongo/verify.js` surfaced a bug: `cart_units: { $sum: "$cart_matches.items.quantity" }` returns `0` whenever carts match, because `$cart_matches` is an array of `{ items: [...] }` documents and `$sum` ignores the nested arrays. `cart_adds` (array size) and `conversion_rate` still work, and views/events/joins are correct, but units are wrong. The fix belongs in `services/src/products.ts`:

```js
cart_units: {
  $sum: {
    $map: {
      input: "$cart_matches",
      as: "m",
      in: { $sum: "$$m.items.quantity" },
    },
  },
}
```

`verify.js` asserts the current pipeline's actual `cart_units === 0` with an explicit `NOTE`, and separately checks that the corrected expression yields the intended fixture totals (5 and 3 units). This illustrates a broader trade-off: MongoDB's aggregation language is expressive, but computed fields are not protected by database constraints the way a SQL view/check would be; they need integration tests like `verify.js`.

## Side-by-side comparison

| Dimension | PostgreSQL (NexaMart core) | MongoDB (NexaMart read/discovery) |
|---|---|---|
| Primary role | System of record: users, vendors, catalog ownership, inventory, orders, order items, payments, reviews, payouts, outbox, sessions, settings | Projection/cache/telemetry: `catalog`, `carts`, `activity`, `review_chunks`, `chats` |
| Data model | Normalized tables across `identity`, `catalog`, `sales` schemas; joins preserve referential integrity | Document collections; denormalized typed `specs`, embedded cart `items`, embedded review chunks/messages |
| Schema enforcement | Typed columns, `NOT NULL`, `CHECK`, `UNIQUE`, foreign keys, triggers | `$jsonSchema` strict validators in `mongo/setup.js` (the app itself does not create validators) plus index uniqueness |
| Transactions | Multi-statement ACID checkout: row locks, conditional stock decrement, order/items/payment/outbox in one commit; serializable/retry patterns available | No multi-document transactions in NexaMart (standalone-compatible); single-document atomic updates (`$set`, `$push`, `updateOne` upsert, `replace_one`) |
| Access control | RLS policies keyed on transaction-local GUCs (`app.current_user_id`, `app.current_vendor_id`, `app.is_admin`, `app.login`, `app.checkout`); least-privilege roles | Database credentials only; role scoping is done in service code (`vendor(user)`, buyer checks); no per-document RLS |
| Indexes | B-tree, partial indexes with `WHERE deleted_at IS NULL`, composite unique `one_checkout`, expression via constraints | Unique `catalog.product_id`, `carts.user_id`; TTL `activity.at`; compound `activity{vendor_id,at}`; text index `catalog_text`; optional Atlas Search |
| Text / fuzzy search | `LIKE`/trigram/full-text possible, but not used for discovery | `catalog_text` index prepared by `prepareCatalog()` (checked by `verify.js`); current AI search ranks with deterministic dense embeddings in `ai-engine` or optional Atlas Search fuzzy `$search` |
| Dynamic attributes | Raw `attributes jsonb`, validated/coerced by application code | Typed `specs` object varies by `product_type`, projected from PostgreSQL |
| Consistency | Immediate, transactional, strongly consistent | Eventually consistent projection refreshed by `syncCatalog()` on startup and every 60 seconds; AI caches refreshed lazily by digest |
| Scaling style | Vertical + read replicas; SQL/relational joins and constraints stay centralized | Horizontal sharding/replica sets; document reads and event writes scale naturally; TTL handles ephemeral telemetry |
| Operational complexity | Backups, migration ordering, connection pooling, RLS testing, index/EXPLAIN tuning | Backups, validator/index setup (`mongo/setup.js`), TTL monitor, sync job monitoring, vector cache invalidation, optional Atlas Search |
| Code touchpoints | Prisma (`db`), `services/src/users.ts`, `orders.ts`, `products.ts`, `postgres/migrations/*`, `full_crud.sql`, `benchmark.sql` | `docs`/`mongo` in `shared.ts`, `products.ts`, `ai-engine/main.py`, `semantic.py`, `mongo/setup.js`, `verify.js` |
| Best fit in NexaMart | Checkout, payments, inventory, permissions, reviews, payouts, any invariant with money or ownership | Catalog read model, polymorphic specs, carts, activity analytics, embeddings, review RAG cache, chat memory |

## Trade-offs of the split

**Strengths**

- PostgreSQL keeps financial and inventory invariants in one transactional boundary. Idempotent checkout (`one_checkout`), stock checks and payment rows cannot partially commit, and RLS provides defence in depth even if a route forgets a filter.
- MongoDB lets catalog documents change shape per product type without altering relational migrations. It also gives natural homes for ephemeral telemetry (TTL), per-buyer carts (one document), and AI caches/embeddings, without bloating the transactional database.
- Discovery/AI failures degrade gracefully: if MongoDB is down, PostgreSQL product browsing and checkout still work; if Atlas Search is not configured, the AI engine falls back to local dense embeddings.
- Each side has an executable contract: `postgres/queries/full_crud.sql` tests CRUD + RLS; `postgres/queries/benchmark.sql` measures index impact; `mongo/setup.js` applies index/validator definitions; `mongo/verify.js` exercises real document shapes, cart upserts, pipelines and optional `$search`.

**Costs and risks**

- **Dual-write/eventual consistency.** `syncCatalog()` is a full snapshot every 60 seconds (`setInterval(refresh, 60000)`), not CDC. A new/edited product can be missing or stale in `catalog` for up to a minute; if `refresh()` throws, it logs and retries on the next cycle. The `sales.outbox` table already records events, so an outbox relay or change stream would be a natural future improvement for near-real-time sync and deletion propagation.
- **Stale derived data can leak into analytics.** `activity`, carts and performance reports are read from Mongo and reflect the projection at query time. For example, if a product is removed from `catalog`, old `activity` rows still appear in performance results with missing product fields because the pipeline uses `preserveNullAndEmptyArrays: true`.
- **Bug risk in untested aggregation expressions.** The `cart_units` bug above is exactly the kind of mistake RLS/constraints do not catch. `verify.js` now covers it and prevents silent regressions in the current behaviour while documenting the fix; the application code still needs the one-line pipeline fix.
- **Cart upsert race.** `updateOne({user_id}, {$set:{items}}, {upsert:true})` relies on the unique `user_id` index, but two concurrent first-time requests for the same buyer can still race and one may receive a duplicate-key error; retrying on E11000 is advisable if high concurrency matters. `mongo/verify.js` verifies the unique index and upsert behaviour but not concurrent races.
- **No RLS in MongoDB.** Any service holding the Mongo connection string can read/write any document; access control relies on service boundaries and query filters. Keep MongoDB on a private network and avoid exposing it directly.
- **Operational surface.** Two stores mean two backup/restore processes, two monitoring setups, schema migration discipline in PostgreSQL plus validator/index updates in MongoDB. `mongo/setup.js` reduces drift by matching `prepareCatalog()` indexes and validating documents, but it must be rerun when collection shapes change.
- **Atlas dependency is optional but not free.** Atlas Search requires an Atlas deployment or Atlas CLI local deployment and an index named by `ATLAS_SEARCH_INDEX`; local mongod ignores the index-creation path and falls back to embedding ranking. The JSON definition and setup script document the contract.

## Recommendations

1. **Keep PostgreSQL as the source of truth for all money, stock, orders, payments, payouts and ownership.** The checkout transaction and RLS tests are strong; do not move these flows into MongoDB to chase schema flexibility.
2. **Keep MongoDB as a derived read/discovery store.** Its best uses here are the typed catalog projection, carts, short-lived activity, vector caches and support threads. Treat every MongoDB document as rebuildable from PostgreSQL or from events, and design fallbacks so the storefront does not depend on Mongo for authoritative price/stock.
3. **Upgrade catalog sync from polling to events when freshness matters.** The existing `sales.outbox` plus a small relay/consumer could publish product upserts/deletes to `catalog` within seconds, while keeping the 60-second full reconciliation as a safety net. Continue upserting by `product_id`, and preserve AI `embedding`/`model_digest` fields unless the content digest changes.
4. **Fix `cart_units` in `services/src/products.ts`** using the `$map` + `$sum` expression above, then update `mongo/verify.js` to assert `5` and `3` on the exact pipeline instead of the current `0` workaround.
5. **Retain and extend executable verification.** Run `postgres/queries/full_crud.sql` and `postgres/queries/benchmark.sql` in CI against a seeded PostgreSQL, and run `mongosh --file mongo/setup.js` followed by `mongosh --file mongo/verify.js` against a disposable MongoDB (verified locally during authoring). Add the `chats` index and strict validators from `mongo/setup.js` to environment provisioning so a fresh deployment matches development.
6. **Harden operations.** Use least-privilege PostgreSQL roles (`marketplace` inherits `nexamart_app`, no superuser), keep MongoDB private, monitor catalog sync failures and TTL/index health, back up both databases, and add retention/privacy rules for `chats` and `activity` beyond the existing 30-day activity TTL. If MongoDB must run in a replica set later, a retry wrapper around the cart upsert and, optionally, transactional outbox consumers are reasonable next steps.

In short: PostgreSQL earns its complexity by protecting correctness, while MongoDB earns its place by making discovery, polymorphic catalog data and AI caches simple and flexible. The architecture works precisely because the boundary is respected: **PostgreSQL decides what is true; MongoDB helps present and explore it.**
