// mongo/setup.js
// Idempotent MongoDB schema setup for NexaMart.
//
// Usage (from the repository root):
//   mongosh "mongodb://127.0.0.1:27017/nexamart" --file mongo/setup.js
//
// What it does:
//   * Creates the five collections actually used by services/src/products.ts
//     and ai-engine/main.py + semantic.py:
//       catalog        - denormalized, typed product read model + lazy embeddings
//       carts          - one document per buyer (items array)
//       activity       - product-view events (30-day TTL)
//       review_chunks  - per-product cached review embeddings (_id = product_id)
//       chats          - buyer support conversation history
//   * Applies $jsonSchema validators (strict/error) matching the fields the
//     application writes. The optional `__verify_tag` field is only used by
//     mongo/verify.js for safe, tagged, self-cleaning fixtures.
//   * Creates the same indexes as prepareCatalog() in services/src/products.ts
//     (including the 30-day TTL index on activity.at), plus one supporting
//     unique index for the AI support chat lookup. It never drops an index;
//     createIndex is idempotent for identical key/options definitions.
//   * Optionally attempts to create the Atlas Search index `catalog_search`
//     matching mongo/atlas-search-index.json. Local mongod has no Atlas Search,
//     so that block is wrapped in try/catch and prints a clear skip note.
//
// Connect to the database you want to initialize (the URI path, e.g.
// .../nexamart or .../nexamart_mongo_test). If the URI has no database name
// (mongosh's default `test`), the script targets `nexamart`. Override with
// NEXAMART_MONGO_DB=<name> if needed.

const UUID_RE =
  "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$";
const SHA256_RE = "^[0-9a-f]{64}$";

const connectedName = db.getName();
const targetName =
  (typeof process !== "undefined" && process.env && process.env.NEXAMART_MONGO_DB) ||
  (connectedName === "test" ? "nexamart" : connectedName);
const appDb = db.getSiblingDB(targetName);

print(`NexaMart MongoDB setup: connected to '${connectedName}', applying schema to '${appDb.getName()}'`);

// ---------------------------------------------------------------------------
// Validators
// ---------------------------------------------------------------------------

const catalogValidator = {
  $jsonSchema: {
    bsonType: "object",
    required: ["product_id", "name", "slug", "vendor_id", "product_type", "specs", "attributes"],
    properties: {
      _id: {},
      product_id: { bsonType: "string", pattern: UUID_RE },
      name: { bsonType: "string" },
      description: { bsonType: ["string", "null"] },
      category: { bsonType: ["string", "null"] },
      product_type: { bsonType: "string" },
      specs: { bsonType: "object" },
      attributes: { bsonType: "object" },
      slug: { bsonType: "string" },
      vendor_id: { bsonType: "string", pattern: UUID_RE },
      // Added lazily by ai-engine/semantic.py (content-addressed vector cache).
      embedding: { bsonType: "array", items: { bsonType: "number" } },
      model_digest: { bsonType: "string", pattern: SHA256_RE },
      // Verification fixture marker (mongo/verify.js only; removed on cleanup).
      __verify_tag: { bsonType: "string" }
    },
    additionalProperties: false
  }
};

const cartsValidator = {
  $jsonSchema: {
    bsonType: "object",
    required: ["user_id", "items"],
    properties: {
      _id: {},
      user_id: { bsonType: "string", pattern: UUID_RE },
      items: {
        bsonType: "array",
        maxItems: 50,
        items: {
          bsonType: "object",
          required: ["product_id", "quantity"],
          properties: {
            product_id: { bsonType: "string", pattern: UUID_RE },
            quantity: {
              bsonType: ["int", "long", "double"],
              multipleOf: 1,
              minimum: 1,
              maximum: 99
            }
          },
          additionalProperties: false
        }
      },
      __verify_tag: { bsonType: "string" }
    },
    additionalProperties: false
  }
};

const activityValidator = {
  $jsonSchema: {
    bsonType: "object",
    required: ["action", "vendor_id", "product_id", "at"],
    properties: {
      _id: {},
      // services/src/products.ts currently writes "view"; the performance
      // pipeline also counts other actions as `events`, so any non-empty string
      // is accepted.
      action: { bsonType: "string", minLength: 1 },
      vendor_id: { bsonType: "string", pattern: UUID_RE },
      product_id: { bsonType: "string", pattern: UUID_RE },
      at: { bsonType: "date" },
      __verify_tag: { bsonType: "string" }
    },
    additionalProperties: false
  }
};

const reviewChunksValidator = {
  $jsonSchema: {
    bsonType: "object",
    required: ["_id", "model", "model_digest", "chunks", "updated_at"],
    properties: {
      _id: { bsonType: "string", pattern: UUID_RE },
      model: { bsonType: "string", minLength: 1 },
      model_digest: { bsonType: "string", pattern: SHA256_RE },
      chunks: {
        bsonType: "array",
        items: {
          bsonType: "object",
          required: ["text", "embedding"],
          properties: {
            text: { bsonType: "string" },
            embedding: { bsonType: "array", items: { bsonType: "number" } }
          },
          additionalProperties: false
        }
      },
      updated_at: { bsonType: "date" },
      __verify_tag: { bsonType: "string" }
    },
    additionalProperties: false
  }
};

const chatsValidator = {
  $jsonSchema: {
    bsonType: "object",
    required: ["account", "conversation", "messages", "at"],
    properties: {
      _id: {},
      account: { bsonType: "string", pattern: UUID_RE },
      conversation: { bsonType: "string", pattern: UUID_RE },
      number: { bsonType: ["string", "null"] },
      messages: {
        bsonType: "array",
        maxItems: 40,
        items: {
          bsonType: "object",
          required: ["role", "content"],
          properties: {
            role: { enum: ["user", "assistant"] },
            content: { bsonType: "string" }
          },
          additionalProperties: false
        }
      },
      at: { bsonType: "date" },
      __verify_tag: { bsonType: "string" }
    },
    additionalProperties: false
  }
};

const collections = [
  { name: "catalog", validator: catalogValidator },
  { name: "carts", validator: cartsValidator },
  { name: "activity", validator: activityValidator },
  { name: "review_chunks", validator: reviewChunksValidator },
  { name: "chats", validator: chatsValidator }
];

function ensureCollection(name, validator) {
  const exists = appDb.getCollectionInfos({ name }).length > 0;
  if (!exists) {
    appDb.createCollection(name, {
      validator,
      validationLevel: "strict",
      validationAction: "error"
    });
    print(`  created collection ${name}`);
    return;
  }
  // collMod updates the validator in place; it does not drop data or indexes.
  const result = appDb.runCommand({
    collMod: name,
    validator,
    validationLevel: "strict",
    validationAction: "error"
  });
  print(`  updated validator on existing collection ${name} (collMod ok=${result.ok})`);
}

print("Collections and validators:");
for (const c of collections) ensureCollection(c.name, c.validator);

// ---------------------------------------------------------------------------
// Indexes
// ---------------------------------------------------------------------------

function ensureIndex(collectionName, keys, options, label) {
  const result = appDb.getCollection(collectionName).createIndex(keys, options || {});
  if (typeof result === "string") {
    print(`  index ${collectionName}.${result} ok (${label})`);
  } else {
    print(`  index ${collectionName} ok (${label})`);
  }
}

print("Indexes (never dropped; createIndex is idempotent for identical specs):");
// Same calls as prepareCatalog() in services/src/products.ts.
ensureIndex("activity", { at: 1 }, { expireAfterSeconds: 2592000 }, "TTL 30 days on at");
ensureIndex("activity", { vendor_id: 1, at: -1 }, {}, "vendor timeline");
ensureIndex("carts", { user_id: 1 }, { unique: true }, "one cart per buyer");
ensureIndex("catalog", { product_id: 1 }, { unique: true }, "unique PG product id");
ensureIndex("catalog", { vendor_id: 1 }, {}, "vendor catalog lookups");
ensureIndex("catalog", { product_type: 1 }, {}, "category/spec filtering");
ensureIndex(
  "catalog",
  { name: "text", description: "text", category: "text" },
  { name: "catalog_text" },
  "local text search fallback"
);
// AI support thread lookup/upsert filter in ai-engine/main.py:
//   db.chats.update_one({"account": account, "conversation": conversation}, ...)
// The app code does not create this index itself; adding it keeps the query
// indexed without changing the document shape.
ensureIndex(
  "chats",
  { account: 1, conversation: 1 },
  { unique: true, name: "chats_account_conversation" },
  "one support thread per buyer + conversation"
);
// review_chunks is keyed by _id = str(product_id), so MongoDB's built-in _id
// index already serves every lookup in ai-engine/main.py. No extra index needed.

// ---------------------------------------------------------------------------
// Optional Atlas Search index (Atlas-only; skipped cleanly on local mongod)
// ---------------------------------------------------------------------------

const ATLAS_SEARCH_INDEX_NAME = "catalog_search";
// Keep in sync with mongo/atlas-search-index.json.
const ATLAS_SEARCH_DEFINITION = {
  mappings: {
    dynamic: false,
    fields: {
      name: { type: "string", analyzer: "lucene.standard" },
      description: { type: "string", analyzer: "lucene.standard" },
      category: { type: "string", analyzer: "lucene.standard" },
      product_type: { type: "string" },
      slug: { type: "string" },
      vendor_id: { type: "string" }
    }
  }
};

print("Atlas Search index (optional):");
try {
  const catalog = appDb.getCollection("catalog");
  let existingNames = [];
  if (typeof catalog.getSearchIndexes === "function") {
    existingNames = (catalog.getSearchIndexes() || []).map((idx) => idx.name);
  }
  if (existingNames.indexOf(ATLAS_SEARCH_INDEX_NAME) !== -1) {
    print(`  Atlas Search index '${ATLAS_SEARCH_INDEX_NAME}' already exists; leaving it untouched`);
  } else if (typeof catalog.createSearchIndex !== "function") {
    throw new Error("createSearchIndex helper is not available in this environment");
  } else {
    try {
      catalog.createSearchIndex({
        name: ATLAS_SEARCH_INDEX_NAME,
        definition: ATLAS_SEARCH_DEFINITION
      });
    } catch (firstError) {
      // Older Atlas deployments accept the two-argument form.
      catalog.createSearchIndex(ATLAS_SEARCH_INDEX_NAME, ATLAS_SEARCH_DEFINITION);
    }
    print(`  requested Atlas Search index '${ATLAS_SEARCH_INDEX_NAME}' creation`);
  }
} catch (err) {
  print(
    `  SKIPPED Atlas Search index '${ATLAS_SEARCH_INDEX_NAME}': ${err.message}`
  );
  print(
    "  Note: Atlas Search ($search, createSearchIndex, getSearchIndexes) only runs on MongoDB Atlas, not on a local mongod. " +
      "Local search falls back to the AI engine's dense embeddings. On Atlas, create the index from mongo/atlas-search-index.json (or rerun this script there) " +
      `and set ATLAS_SEARCH_INDEX=${ATLAS_SEARCH_INDEX_NAME} for the AI engine.`
  );
}

print(`NexaMart MongoDB setup complete for database '${appDb.getName()}'.`);
