# Source registry validation

Run locally with Node.js 18 or newer:

```sh
node config/validate-addon-registry.mjs
```

The validator checks JSON syntax, schema version, required fields, unique stable IDs,
supported categories, boolean activation flags, HTTPS-only endpoints, and Stremio
manifest paths. It does not claim that a provider is reachable or that its returned
streams are playable; those require live integration tests in the app runtime.

## Activation policy

- Catalog and subtitle add-ons may be enabled by default after their manifest endpoint
  has been checked.
- Torrent/P2P providers require an explicit activation decision because they can
  initiate peer-to-peer network traffic.
- Torrentio's manifest was reachable and returned a Stremio stream resource manifest
  during the 2026-12-14 check. It is enabled in the remote registry.
- Public Domain Movies remains disabled by default pending an independent live check.
