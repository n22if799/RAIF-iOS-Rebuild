# RAIF streaming integration status — 2026-12-14

## Registered sources

| Source | Purpose | Registry state | What is verified |
|---|---|---:|---|
| Cinemeta | Movie/series metadata and catalogs | Enabled | Manifest previously returned valid Stremio JSON |
| Anime Kitsu | Anime catalogs/metadata | Removed | Not required for RAIF |
| OpenSubtitles v3 | Subtitles | Enabled | Manifest previously returned valid Stremio JSON |
| Torrentio | Stremio stream resolver (torrent/debrid sources) | Enabled | Manifest previously returned a `stream` resource; P2P playback is not verified |
| IPTV Nexus | Live TV + openly licensed VOD | Enabled | Repository documents the hosted manifest and `tv` catalog/meta/stream implementation; endpoint still needs app-side smoke testing |
| Public Domain Movies | Public-domain torrent catalog | Disabled | Not independently verified in this pass |

## Nuvio and live-TV upstream projects

See [config/upstream-projects.json](../config/upstream-projects.json). It tracks:
- NuvioMobile (official app source, GPL-3.0) as an architecture/reference upstream.
- NuvioStreamsAddon (MIT, archived) as a direct HTTP-streaming addon reference. Its advertised public instance was not reachable during this check, so it is not added as an active manifest.
- AIOLiveTV as a self-hosted M3U/XMLTV/EPG and Stremio live-TV aggregator.
- IPTV Nexus as a hosted Stremio live-TV addon.
- USA TV as a self-hosted Node.js live-TV addon.

These are not all plug-and-play dependencies. Self-hosted projects require a server; app source repositories require license review and compatible platform integration.

## Runtime gaps still open

1. **Registry consumption:** no evidence in the extracted app bundle that the installed app reads `config/addon-registry.json`. It is currently repository-side configuration.
2. **HTTP/HTTPS playback:** cannot verify redirects, HLS/DASH, request headers, cookies, byte-range seeking, TLS failures, or timeout/retry behavior without the original player source and runtime tests.
3. **Torrent/P2P:** a Stremio `stream` result is only a descriptor. It does not implement torrent metadata exchange, peer discovery, piece selection, buffering, cancellation, or handoff to the player. No iOS torrent engine integration has been verified.
4. **Live TV / EPG:** IPTV Nexus exposes Stremio `tv` catalog/meta/stream resources. The client still needs to support `tv` items and route live stream URLs (including optional proxy headers) to a compatible playback engine. Native EPG requires the client to implement the Stremio EPG behavior.
5. **Build and install:** this repository does not contain the matching original Swift/Kotlin/Xcode/Gradle project. A source-built, newly signed IPA cannot be produced from the extracted binary alone.

## Live endpoint smoke checks

These were read-only external HTTP requests, not requests made by the RAIF app:

- **Cinemeta:** manifest, movie catalog, and `tt0133093` metadata returned valid Stremio JSON. The catalog request redirected to `cinemeta-catalogs.strem.io`; this confirms that endpoint's redirect, not that RAIF preserves headers or cookies across redirects.
- **OpenSubtitles v3:** manifest and subtitle lookup for `tt0133093` returned valid JSON with subtitle entries in multiple languages. A subtitle download returned SRT content, which this probe could not inspect or render.
- **Torrentio:** manifest and `tt0133093` stream lookup returned valid JSON with stream entries. The inspected results were torrent descriptors (`infoHash`), not direct playable URLs; this does not verify the torrent engine or fallback.
- **IPTV Nexus:** manifest, movie catalog, movie metadata, movie stream, TV catalog, TV metadata, and TV stream routes returned valid JSON. The movie stream is an HTTPS MP4 URL. The TV stream is an HTTP HLS URL and has `behaviorHints.notWebReady: true`; the playlist itself could not be verified because the available fetch tool upgrades HTTP to HTTPS.
- **Public Domain Movies:** the configured manifest host did not resolve in DNS. The source remains disabled by default.

## Verification

- The JSON registry was fetched back from GitHub after the changes and contains five unique sources.
- The validator accepts the `live_tv` category in addition to the existing categories.
- Live endpoint checks above validate provider responses only; they do not test add-on installation or any RAIF runtime path.
- Headers/Cookies propagation, stream redirect handling, direct HTTP/HTTPS playback, HLS/DASH playback, source failover, subtitle rendering, audio-track switching, and PiP remain unverified. This repository contains an extracted compiled IPA, not the matching app source or an Xcode project, so these require the original source and an iOS build/device run.
- The extracted app still has CINEMAX bundle identity and Nuvio compatibility naming. Do not modify the extracted executable/bundle as a substitute for a source-level branding change. A clean RAIF release requires the matching source project and a reproducible rebuild.
- No newly built IPA or full player-runtime test is claimed.
