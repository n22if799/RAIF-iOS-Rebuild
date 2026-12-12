const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync("extracted/CINEMAX.app/nuvio-compat.js", "utf8");
const context = { console };
context.globalThis = context;
vm.runInNewContext(source, context, { filename: "nuvio-compat.js" });

const crypto = context.CryptoJS;
function hex(value) { return crypto.SHA1(value).toString(crypto.enc.Hex); }
function md5(value) { return crypto.MD5(value).toString(crypto.enc.Hex); }
function sha256(value) { return crypto.SHA256(value).toString(crypto.enc.Hex); }

assert.equal(hex(""), "da39a3ee5e6b4b0d3255bfef95601890afd80709");
assert.equal(hex("abc"), "a9993e364706816aba3e25717850c26c9cd0d89d");
assert.equal(hex("The quick brown fox jumps over the lazy dog"), "2fd4e1c67a2d28fced849ee1bb76e7391b93eb12");
assert.equal(hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"), "84983e441c3bd26ebaae4aa1f95129e5e54670f1");
assert.equal(hex("a".repeat(1000000)), "34aa973cd4c4daa4f61eeb2bdbad27316534016f");
assert.equal(md5("abc"), "900150983cd24fb0d6963f7d28e17f72");
assert.equal(sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");

const $ = context.require("cheerio").load('<div class="entry"><a href="/watch">Movie</a></div>');
assert.equal($(".entry a").attr("href"), "/watch");
assert.equal($(".entry").text(), "Movie");

console.log("PASS: SHA-1, MD5, SHA-256 and basic Cheerio compatibility vectors");
