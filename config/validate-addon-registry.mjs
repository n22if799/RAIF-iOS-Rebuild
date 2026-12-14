import fs from "node:fs";
import assert from "node:assert/strict";

const path = new URL("./addon-registry.json", import.meta.url);
const registry = JSON.parse(fs.readFileSync(path, "utf8"));

assert.equal(registry.schemaVersion, 1, "Unsupported registry schema");
assert.ok(Array.isArray(registry.sources), "sources must be an array");
const ids = new Set();
for (const source of registry.sources) {
  assert.ok(source.id && typeof source.id === "string", "source.id is required");
  assert.ok(!ids.has(source.id), `duplicate source id: ${source.id}`);
  ids.add(source.id);
  assert.ok(source.name && typeof source.name === "string", `${source.id}: name is required`);
  assert.ok(["catalog", "subtitles", "torrent", "streams", "live_tv"].includes(source.category),
    `${source.id}: unsupported category`);
  assert.equal(typeof source.enabledByDefault, "boolean",
    `${source.id}: enabledByDefault must be boolean`);
  const url = new URL(source.manifestUrl);
  assert.equal(url.protocol, "https:", `${source.id}: manifest must use HTTPS`);
  assert.ok(url.pathname.endsWith("/manifest.json"),
    `${source.id}: manifest URL must end in /manifest.json`);
}
console.log(`Validated ${registry.sources.length} add-ons (${ids.size} unique IDs).`);
