# Stremio add-on discovery and stream normalization

Protocol reference: the official [Stremio Addon SDK](https://github.com/Stremio/stremio-addon-sdk) documents manifest-driven resource calls. Stremio chooses applicable add-ons from advertised types and ID prefixes, then calls resources such as stream and subtitles. RAIF must not assume every add-on supports every resource.

## Manifest registration
- Accept HTTPS manifest URLs. Permit HTTP only for explicit loopback development hosts.
- Reject URLs containing embedded usernames/passwords. Never print credential-bearing URLs.
- Decode resource names in both supported forms: strings and objects with name/types/idPrefixes.
- Validate id, version, name and resources. Mark an add-on as catalog-only when it has no stream resource.
- Preserve catalogs, types, idPrefixes, behaviorHints and config as metadata.

## Fetching streams
- Request `/{resource}/{type}/{id}.json` relative to the add-on's manifest directory.
- Use independent bounded request timeouts. A slow provider must not block other providers.
- Bound response bytes; reject non-2xx HTTP responses and malformed JSON with distinct errors.
- Query only providers whose manifest advertises stream support and whose types/idPrefixes match the content ID.
- Preserve provider identity and the original stream object.

## Stream normalization
- `url`: allow HTTP(S) direct links only; reject file:, data:, javascript: and unknown schemes.
- `infoHash` / magnet: accept only valid 40-character hexadecimal or 32-character base32 BitTorrent info hashes.
- `externalUrl`: navigation action, not a playable media URL; do not pass it to the player as a stream.
- `name` / `title`: display metadata only, never trust it as a URL.
- `description`: parse resolution/audio/size labels conservatively; retain raw text and confidence. Unknown remains unknown.
- Preserve `fileIdx` and behavior hints for a future torrent/player adapter.

## Reliability and security
- Distinguish timeout, DNS/TLS, HTTP status, invalid JSON, unsupported resource and empty streams.
- Apply per-provider backoff after repeated failures.
- Do not mark a source playable from manifest success alone. The playback layer must confirm it can open.
- Never log API keys, user tokens, cookies, signed URLs or full credential-bearing paths.
- Require confirmation before installing an add-on from a deep link; show provider name and manifest host.

## Integration boundary
RAIFCore contains platform-independent preferences, validation, endpoint construction and stream parsing. This repository still has no original Xcode project or app source tree, so these types are not connected to the extracted app executable. Production integration requires the actual app source and playback adapter.
