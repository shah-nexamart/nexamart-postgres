# NexaMart MongoDB

MongoDB is NexaMart's **read/discovery side**, not the source of truth for checkout. PostgreSQL owns products, inventory, orders, order items, payments, reviews and payouts (enforced by constraints and RLS). The services in `services/src/products.ts` project active catalog rows into MongoDB and use it for:

- the denormalized `catalog` read model with typed `specs` (one shape per product type),
- buyer shopping carts (`carts`),
- product-view telemetry (`activity`) with 30-day TTL,
- lazy dense-embedding caches (`catalog.embedding`, `catalog.model_digest`),
- cached review embeddings (`review_chunks`) and buyer support threads (`chats`) used by `ai-engine`.

This folder contains the database setup and verification scripts. **No migrations or data from PostgreSQL are duplicated here**; PostgreSQL remains authoritative and `syncCatalog()` in `services/src/products.ts` refreshes `catalog` from PostgreSQL every 60 seconds.

## Files

| File | Purpose |
|---|---|
| `setup.js` | Idempotent `mongosh` setup: creates collections, strict `$jsonSchema` validators, all indexes (including TTL), and optionally attempts the Atlas Search index. Never drops collections or existing indexes. |
| `verify.js` | `mongosh` checks with self-cleaning tagged fixtures (`__verify_tag: "__verify_"`): validators, indexes, TTL metadata, catalog shape/text search, cart `$set`/`$push` upserts, activity + exact vendor performance aggregation pipeline, `review_chunks`, `chats`, and optional `$search`. Exits non-zero via `quit(1)` on failure. |
| `atlas-search-index.json` | Atlas Search index definition (`catalog_search`) for `name` and `description` fuzzy search. Import via Atlas UI/CLI. |

## Quick start

Run from the repository root with `mongosh`:

```bash
# Local mongod on the default port (or the dev-stack port 57018)
mongosh "mongodb://127.0.0.1:27017/nexamart" --file mongo/setup.js
mongosh "mongodb://127.0.0.1:27017/nexamart" --file mongo/verify.js

# Dev stack from services/compose.dev.yaml (mongo published on 127.0.0.1:57018)
mongosh "mongodb://127.0.0.1:57018/nexamart" --file mongo/setup.js
mongosh "mongodb://127.0.0.1:57018/nexamart" --file mongo/verify.js

# Root docker-compose.yml (mongo:7 with root auth)
mongosh "mongodb://nexamart:nexamart_secret@127.0.0.1:27017/nexamart?authSource=admin" \
  --file mongo/setup.js
mongosh "mongodb://nexamart:nexamart_secret@127.0.0.1:27017/nexamart?authSource=admin" \
  --file mongo/verify.js
```

The scripts operate on the database named in the connection URI (for example `.../nexamart`). If you run `mongosh` without a database path (its default is `test`), they target `nexamart`; set `NEXAMART_MONGO_DB=<name>` to override. You can test safely against a scratch database:

```bash
mongosh "mongodb://127.0.0.1:27017/nexamart_mongo_test" --file mongo/setup.js
mongosh "mongodb://127.0.0.1:27017/nexamart_mongo_test" --file mongo/verify.js
```

`setup.js` can be re-run at any time. It updates validators with `collMod` and calls `createIndex` with the same names/options as `prepareCatalog()`; identical indexes are a no-op and no index is ever dropped. Existing data is preserved.

> `verify.js` is designed to run against a database initialized by `setup.js`. It inserts only synthetic UUID fixtures prefixed/tagged with `__verify_`, and removes them at the start and in a `finally` block. It does not touch real catalog, cart, activity, review or chat rows.

## Collections and document shapes

### `catalog`

Written by `syncCatalog()` in `services/src/products.ts` (upsert keyed by `product_id`) and lazily enriched by `ai-engine/semantic.py` with `embedding` + `model_digest`.

```js
{
  product_id: "<PostgreSQL product UUID>", // unique, NOT _id
  name: "Studio wireless headphones",
  description: "…",                       // string or null
  category: "Audio & Headphones",           // category name or null
  product_type: "audio",                    // category slug or "general"
  specs: { brand: "Aurora", battery_mah: 600 }, // coerced typed subset (see catalogSpecs)
  attributes: { brand: "Aurora", battery_mah: "600" }, // raw PostgreSQL jsonb
  slug: "product-1",
  vendor_id: "<PostgreSQL vendor UUID>",
  // added lazily by ai-engine when ATLAS_SEARCH_INDEX is unset:
  embedding: [/* 256 floats for local-hash-256-v1, or OpenAI dims */],
  model_digest: "<sha256(model + '\\n' + name + ' ' + category + ' ' + description)>"
}
```

`catalogSpecs()` in `services/src/products.ts` coerces numeric/boolean-looking attribute strings and keeps only `typeFields` keys for `phones`, `laptops`, `mens-clothing`, `womens-clothing`, `furniture`, `kitchen`, `decor` and `home-living`; other product types keep all coerced attributes. This is why `specs` is intentionally polymorphic while `attributes` stays the raw source object.

### `carts`

```js
{
  user_id: "<buyer UUID>", // unique index: one document per buyer
  items: [{ product_id: "<product UUID>", quantity: 2 }] // 1..99, max 50 lines (cart zod schema)
}
```

The current `PUT /api/cart` handler (`Catalog.save`) does:

```ts
await carts.updateOne({ user_id: user.id }, { $set: { items } }, { upsert: true });
```

`verify.js` exercises that full-array `$set` upsert and also demonstrates an atomic single-line `$push` upsert (`$push: { items: {...} }` + `$setOnInsert`) against the same unique index. Product IDs are validated by `verify.js` and app-side zod; the JSON Schema validator enforces array/range/shape rules.

### `activity`

```js
{
  action: "view",               // products.ts currently writes "view"; other actions count as events
  vendor_id: "<vendor UUID>",
  product_id: "<product UUID>",
  at: ISODate("…")              // TTL index: expireAfterSeconds = 2592000 (30 days)
}
```

Inserted asynchronously on product detail views (`GET /api/products/:slug`). TTL deletion is asynchronous (MongoDB's TTL monitor runs roughly every 60 seconds), so `verify.js` checks the index metadata (`expireAfterSeconds`) rather than waiting for a clock sweep.

### `review_chunks`

Written by `_store_review_chunks()` in `ai-engine/main.py` via `replace_one({_id: str(product_id)}, …, {upsert: true})`:

```js
{
  _id: "<product UUID string>", // NOT a separate product_id field; _id is the key
  model: "local-hash-256-v1",
  model_digest: "<sha256 of model + '\\n' + chunks joined by NUL>",
  chunks: [{ text: "…", embedding: [/* floats */] }],
  updated_at: ISODate("…")
}
```

Because lookups use `_id`, MongoDB's built-in `_id` index already serves them; `setup.js` adds no redundant `product_id` index.

### `chats`

Written by `/api/ai/support` (and its `/api/ai/chat` alias) in `ai-engine/main.py`:

```js
{
  account: "<buyer UUID>",
  conversation: "<conversation UUID>",
  number: "NXM-2026-000001", // last order number discussed, or null
  messages: [{ role: "user" | "assistant", content: "…" }], // last 40 entries
  at: ISODate("…")
}
```

The app filters/upserts by `{ account, conversation }`; `setup.js` adds a unique `{ account: 1, conversation: 1 }` index (`chats_account_conversation`) so that thread lookup and upsert are indexed and one thread cannot be duplicated. The app code itself did not create this index.

## Indexes

`setup.js` creates the same indexes as `prepareCatalog()` (`services/src/products.ts`) plus the chat thread index:

| Collection | Index key | Options | Why |
|---|---|---|---|
| `catalog` | `{ product_id: 1 }` | unique | Sync upsert key and AI/recommendation lookups. |
| `catalog` | `{ vendor_id: 1 }` | — | Vendor catalog filtering and performance lookups. |
| `catalog` | `{ product_type: 1 }` | — | Product-type facets/filtering. |
| `catalog` | `{ name: "text", description: "text", category: "text" }` | name `catalog_text` | Text index created by `prepareCatalog()`; `verify.js` exercises `$text`, while current AI search uses dense embeddings or optional Atlas Search. |
| `carts` | `{ user_id: 1 }` | unique | One cart document per buyer; required by upsert race safety. |
| `activity` | `{ at: 1 }` | `expireAfterSeconds: 2592000` | 30-day TTL cleanup of view telemetry. |
| `activity` | `{ vendor_id: 1, at: -1 }` | — | Vendor activity/performance reads. |
| `chats` | `{ account: 1, conversation: 1 }` | unique, name `chats_account_conversation` | AI support thread lookup/upsert. |
| `review_chunks` | `_id` (built-in) | unique | `_id = str(product_id)` cache key. |

`verify.js` asserts these index keys/options directly via `getIndexes()` (not just by name where names are autogenerated).

## Atlas Search

`ai-engine/main.py` uses Atlas Search only when `ATLAS_SEARCH_INDEX` is set:

```python
catalog.aggregate([
  {"$search": {"index": os.environ["ATLAS_SEARCH_INDEX"],
               "text": {"query": q, "path": ["name", "description"], "fuzzy": {"maxEdits": 1}}}},
  {"$limit": 24},
])
```

1. Create a Search Index on `nexamart.catalog` named `catalog_search` using `mongo/atlas-search-index.json` (Atlas UI: Search → Create Search Index → JSON editor / Atlas CLI: `atlas clusters search indexes create --clusterName <cluster> --file mongo/atlas-search-index.json`). The definition disables dynamic mapping and maps `name`, `description` and `category` as analyzed strings; `product_type`, `slug` and `vendor_id` are string token fields. The `embedding` array is not indexed by Search.
2. Make sure the AI engine's `ATLAS_SEARCH_INDEX=catalog_search` is set (see `services/compose.yaml`, which passes `${ATLAS_SEARCH_INDEX:-}`). The service URL uses `CATALOG_MONGO_URL` / `MONGO_URL`.
3. When `ATLAS_SEARCH_INDEX` is empty, the AI engine uses local dense embeddings (`ai-engine/semantic.py`, `local-hash-256-v1` by default, or OpenAI embeddings when configured) cached on `catalog.embedding` / `catalog.model_digest` — no Atlas dependency.

A local `mongod` has no Atlas Search commands or `$search` stage. `setup.js` wraps Atlas Search index creation in `try/catch` and prints a clear skip note; `verify.js` likewise reports `SKIP` for `$search` on local mongod while still testing everything else. On Atlas, both should run for real.

## Known issues surfaced by these scripts

- **`cart_units` in `GET /api/catalog/performance` is always `0` when there are cart matches.** The pipeline in `services/src/products.ts` uses `cart_units: { $sum: "$cart_matches.items.quantity" }`, where `cart_matches` is an array of `{ items: [...] }` documents. `$sum` ignores the nested arrays, so it returns `0`. `verify.js` runs the app pipeline verbatim, asserts the actual `cart_units === 0` (documented with a `NOTE`), and separately verifies the intended units with a corrected expression:

  ```js
  cart_units: {
    $sum: {
      $map: {
        input: "$cart_matches",
        as: "m",
        in: { $sum: "$$m.items.quantity" }
      }
    }
  }
  ```

  With fixtures containing 2 + 3 units of product A and 1 + 2 units of product B, the current pipeline returns `0` for both; the corrected expression returns `5` and `3`.
- **`reviews`/`catalog` uniqueness on the PostgreSQL side is separate:** MongoDB validators enforce document shape and index uniqueness, but cross-database consistency is eventually consistent via `syncCatalog()` every 60 seconds and on service startup. The storefront rechecks product IDs and stock/price against PostgreSQL before checkout.

## Manual verification commands

```bash
# 1. Setup (twice to prove idempotence; never drops indexes)
mongosh --quiet "mongodb://127.0.0.1:27017/nexamart" --file mongo/setup.js
mongosh --quiet "mongodb://127.0.0.1:27017/nexamart" --file mongo/setup.js

# 2. Verify all checks and confirm exit code 0
mongosh --quiet "mongodb://127.0.0.1:27017/nexamart" --file mongo/verify.js

# 3. Inspect indexes / validators
mongosh --quiet "mongodb://127.0.0.1:27017/nexamart" --eval '
  for (const c of ["catalog","carts","activity","review_chunks","chats"]) {
    print(c, JSON.stringify(db.getCollection(c).getIndexes()));
    printjson(db.getCollectionInfos({name:c})[0].options.validator);
  }'
```
