# RAIF iOS Rebuild

This repository now holds two things: a native **RAIF PLUS** SwiftUI app, and the inspection workspace for the earlier CINEMAX IPA.

## Native app — RAIF PLUS

- Xcode project: [`RAIFPlus.xcodeproj`](RAIFPlus.xcodeproj), scheme `RAIFPlus`, sources in [`RAIFPlus/`](RAIFPlus/).
- Identity: display name `RAIF PLUS`, bundle id `app.raif.plus`, no CINEMAX or Nuvio naming anywhere in the target.
- Home: full-bleed cinematic hero with procedural artwork (no bundled or remote images), three curated shelves, detail sheet.
- Player: full-screen `AVPlayer` over an `AVPlayerLayer`, quiet chrome that fades after 2.8 s, custom timeline with scrubbing, ±10 s, options sheet for sources / audio / subtitle tracks / speed, Picture in Picture, and automatic source failover with a 3-second countdown that resumes at the saved position.
- Settings screen: installed repositories with per-add-on **health check** (latency, HTTP outcome, declared resources), **detected capabilities** (catalog count, types, version), refresh, enable/disable and delete; install by manifest URL; playback defaults; **subtitle section** (language, size, colour, active subtitle providers).
- Subtitles are fetched per title from the enabled subtitle add-ons, downloaded, parsed from SRT into timed cues, and drawn by the player with a live timing offset, size and colour that persist across films.
- Add-on protocol (manifest, catalog, meta, stream, subtitles) is implemented natively; catalog rows, search and per-title stream lists come from the enabled add-ons. Direct HTTP(S) streams play; torrent descriptors are listed with the missing-engine reason.
- Playback sources fall back to public HLS test streams for the bundled sample titles.
- Design reference: [`docs/DESIGN-RAIF-PLUS.md`](docs/DESIGN-RAIF-PLUS.md), interactive web prototype at [`index.html`](index.html).

Build status: Debug and Release both compile on the build Mac (`BUILD SUCCEEDED`, Xcode 27.2). A signed device build could not be produced in this session: `create_device_install_link` kept failing with "The build could not run on the build machine" after repeated retries. The previously published install link has expired, so there is currently **no valid IPA link** for this version.

## Legacy workspace — extracted CINEMAX IPA

- The uploaded IPA was extracted by GitHub Actions; the bundle is in [`extracted/CINEMAX.app/`](extracted/CINEMAX.app/).
- Technical inspection: [`AUDIT-IPA-2026-12-12.md`](AUDIT-IPA-2026-12-12.md).
- Binary symbol reconstruction: [`BINARY-RECONSTRUCTION-2026-12-12.md`](BINARY-RECONSTRUCTION-2026-12-12.md).
- The bundled provider compatibility shim's SHA-1 defect was corrected and regression-tested.
- An unsigned repackaged IPA artifact exists from run [#48973139910](https://github.com/n22if799/RAIF-iOS-Rebuild/actions/runs/48973139910); it is not a build of the extracted source, which does not exist.
- Token-like path segments in the public extracted add-on list were redacted. The original IPA/release asset is not modified.

### Critical limitation of the extracted bundle

An IPA is a compiled application package. Extraction recovers the app bundle, executable, frameworks, assets, plists, and bundled resources. It does **not** restore the original Swift, Kotlin, Gradle, or Xcode project. The CINEMAX bundle therefore stays as inspection material only; RAIF PLUS is a separate, newly written app.

## Streaming and upstream integration status

- The remote add-on registry is maintained at `config/addon-registry.json` and validated by `config/validate-addon-registry.mjs`.
- Torrentio is registered as a Stremio stream provider. A valid Stremio manifest is not proof that torrent pieces can be fetched, buffered, or played.
- IPTV Nexus is registered as a live-TV source. Its published Stremio addon provides `tv` catalog, metadata and stream resources; wiring it into the app is still pending.
- Nuvio and community live-TV projects are indexed in `config/upstream-projects.json`. This is an integration reference list, not a vendored dependency.
- NuvioMobile is GPL-3.0; NuvioStreamsAddon is archived. Review licenses before porting code.

See `docs/STREAMING-INTEGRATION-STATUS.md` for the endpoint checks and what remains unverified.

