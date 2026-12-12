# Stremio add-on discovery and stream normalization

## Manifest registration
- Accept HTTPS manifest URLs. Permit HTTP only for explicit loopback development hosts.
- Reject URLs containing embedded usernames/passwords. Never print credential-bearing URLs.
- Decode both Stremio resource forms: string names and objects with name/types/idPrefixes.
- Validate id, version, name and resources. Mark an add-on as a catalog-only provider when it has no stream resource; do not present it as a playable source.
- Preserve catalogs, types, idPrefixes, behaviorHints and config as metadata; do not assume every add-on implements every resource.

## Stream response handling
For a selected IMDb/Stremio content ID, request only stream-capable providers using their advertised resource and supported type/prefix. Preserve the original provider response and normalize each stream:
- `url`: allow HTTP(S) direct links only; reject file:, data:, javascript: and unknown schemes.
- `infoHash` / magnet: accept only valid 40-character hexadecimal or 32-character base32 BitTorrent info hashes. Do not infer a hash from a display title.
- `behaviorHints`: retain proxy/filename metadata but do not bypass platform network security.
- `name` / `title`: display metadata only, never trust it as a URL.
- `description`: parse labels such as resolution/audio/size conservatively; keep confidence and raw text. Unknown remains unknown.
- `sources`, `subtitles`, `fileIdx`, `ytId`: preserve only when supported by the provider contract and route to the correct player adapter.

## Reliability
- Use per-provider request timeout and cancellation; one slow provider must not block all others.
- Bound response size and JSON depth. Validate content type but tolerate providers that return JSON with a generic content type.
- Apply per-provider backoff after repeated failures; distinguish timeout, DNS/TLS, HTTP status, invalid JSON, unsupported resource and empty streams.
- Do not mark a source playable from manifest success alone. A stream response must contain a valid supported URL or info hash, then the playback layer must confirm it can open.
- Never log API keys, user tokens, cookies, signed URLs or full credential-bearing paths.
- Do not automatically install add-ons from deep links. Require a confirmation screen showing provider name and manifest host.

## Integration boundary
The Swift models and validators in RAIFCore are platform-independent. This repository still has no original Xcode project or app source tree, so these types are not connected to the extracted app executable. The production integration must call them from the actual add-on registry and playback adapter, then test with real providers under their terms.
