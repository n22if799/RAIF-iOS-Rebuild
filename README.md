# RAIF iOS Rebuild

This repository is the inspection workspace for the uploaded iOS application package.

## Current status

- The uploaded IPA was successfully extracted by GitHub Actions.
- Extracted bundle: [`extracted/CINEMAX.app/`](extracted/CINEMAX.app/).
- Technical inspection: [`AUDIT-IPA-2026-12-12.md`](AUDIT-IPA-2026-12-12.md).
- Binary symbol reconstruction: [`BINARY-RECONSTRUCTION-2026-12-12.md`](BINARY-RECONSTRUCTION-2026-12-12.md).
- The bundled provider compatibility shim's SHA-1 defect was corrected and regression-tested (SHA-1, MD5, SHA-256, basic Cheerio selectors).
- GitHub Actions run [#48973139910](https://github.com/n22if799/RAIF-iOS-Rebuild/actions/runs/48973139910) passed and produced an unsigned IPA artifact (`raif-extracted-build-unsigned`).
- The workflow removes provisioning profiles and code-signature directories from the extracted copy.
- Token-like path segments in the public extracted add-on list were redacted to avoid publishing potentially private provider credentials. The original IPA/release asset is not modified.

## Importing a future IPA from iPhone

For files too large for the normal repository uploader, attach the IPA as an asset to a GitHub Release. The Actions workflow downloads the uploaded `.ipa` asset, extracts the app bundle, and commits the result.

## Critical limitation

An IPA is a compiled application package. Extraction recovers the app bundle, executable, frameworks, assets, plists, and bundled resources. It does **not** restore original Swift, Kotlin, Gradle, or Xcode project source files. The extracted executable cannot be treated as a maintainable source tree.

Real source-level fixes, UI/player redesign, tests, and a reproducible new IPA require the matching source repository/archive used to build this IPA. The unsigned IPA is repackaged from the extracted CINEMAX bundle; it is not a new Xcode/Gradle build, retains the CINEMAX bundle identity, and must be signed before installation. No successful Xcode/Gradle source build has been performed in this repository yet.

## Streaming and upstream integration status

- The remote add-on registry is maintained at `config/addon-registry.json` and validated by `config/validate-addon-registry.mjs`.
- Torrentio is registered as a Stremio stream provider. A valid Stremio manifest is not proof that torrent pieces can be fetched, buffered, or played by the extracted iOS binary.
- IPTV Nexus is registered as a live-TV source. Its published Stremio addon provides `tv` catalog, metadata and stream resources; its project documents a generated static manifest and free-to-air/FAST/public-service streams. The endpoint and playback path still require an in-app smoke test.
- Nuvio and community live-TV projects are indexed in `config/upstream-projects.json`. This is an integration reference list, not a vendored dependency or an installed runtime.
- NuvioMobile is GPL-3.0; NuvioStreamsAddon is archived. Review licenses and platform requirements before porting code. The USA TV and AIOLiveTV projects require a Node/Docker host rather than running as native iOS libraries.

**Important:** this repository currently contains an extracted compiled app bundle, not the original Swift/Kotlin/Xcode/Gradle source tree. The registry changes therefore do not alter the installed IPA until the original source/runtime is restored and wired to this registry. See `docs/STREAMING-INTEGRATION-STATUS.md`.
