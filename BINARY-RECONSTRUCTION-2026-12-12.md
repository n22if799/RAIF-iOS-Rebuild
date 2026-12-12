# Binary reconstruction report — 2026-12-12

## Scope and method
Static inspection of the supplied IPA's extracted ARM64 Mach-O executable using LLVM Mach-O symbol inspection. This is reverse-engineering metadata, not recovered source code and not a runtime playback test.

## Confirmed executable contents
- Main executable: 81,730,272 bytes, ARM64 Mach-O.
- The executable contains 321,553 Mach-O symbol-table entries.
- 4,253 Kotlin/Native symbols under `com.cinemax.app` were identified.
- Engine-related symbol counts include 14,263 references containing `libtorrent`, 138 containing `mpv_`, 53 containing `avcodec_`, and 32 containing `avformat_`.
- Actual compiled function symbols include `_mpv_create`, `_avformat_open_input`, and `_avcodec_open2`.
- This confirms the player/media and torrent engine code is present in the main executable. It does not prove that all playback paths work on a device.

## Recovered architecture names
The binary retains enough symbol metadata to identify substantial parts of the app's structure:

### Stremio add-ons and metadata
- `AddonRepository.loadManifest`
- `AddonRepository.loadCatalog`
- `AddonRepository.searchCatalog`
- `AddonRepository.loadMeta`
- `AddonRepository.loadStreams`
- `AddonRepository.loadSubtitles`
- `StremioAddonClient.manifestUrl`
- `StremioAddonClient.resourceUrl`
- `StremioAddonClient.isSupportedResource`
- `AddonCapabilities.supportsStreams`

### Source selection and health
- `SourceStatsStore.recordSuccess`
- `SourceStatsStore.recordFailure`
- `core.bestSource`
- `core.nextUntriedSource`
- `core.normalizeStreamUrl`
- `SourceStats` includes failure count, recent failure/success timestamps, and time-to-first-frame fields.

### Torrent / P2P
- `TorrentEngine.prepare`
- `TorrentEngine.ensureEngine`
- `TorrentEngine.streamURL`
- `TorrentEngine.addTorrent`
- `TorrentEngine.prepareStream`
- `TorrentEngine.awaitEvent`
- `TorrentEngine.checkStatus`
- `TorrentEngine.stopLocked`
- `TorrentEngine.stop`
- `CinemaAPIC.torrentURL`
- `CinemaxAppleBridge.streamTorrent`
- `CinemaxAppleBridge.stopTorrent`
- 14,263 libtorrent-related symbol entries are present, covering sessions, peers, trackers, hashing, and web seeds. This is strong evidence that the torrent engine code is statically linked into the main executable.

### Player and UI names
The binary contains names including `PlayerScreen`, `MPVSurface`, `MPVViewController`, `SystemPlayerScreen`, `ExternalPlayerScreen`, `StreamProber`, `PlayerOptionsPanel`, `PlayerChaptersSheet`, `AddonCatalogBrowser`, and `InstalledAddonRow`.

The recovered Swift symbol signatures show:
- `StreamProber.speed(for:headers:)` and `StreamProber.speeds(for:limit:)`, including concurrent task-group work and a speed cache.
- `MPVSurface` is a `UIViewControllerRepresentable` wrapper around `MPVViewController`.
- Player state names include buffering, source switching, auto-retry counters, sleep timer, chapter/episode controls, brightness, zoom, and subtitle position.
- `PlayerOptionsPanel` exposes audio tracks, subtitle tracks, subtitle appearance, playback speed, audio delay, aspect ratio, external audio, and picture controls.

These names provide a useful map for reconstruction, but not the original SwiftUI or Kotlin source bodies.

## Recovered source-health and selection interfaces
- `SourceStatsStore.loadAll`, `load`, `recordSuccess`, `recordFailure`, and `clear`.
- `SourceStats` exposes failure count, whether a source has played, last success/failure timestamps, and time-to-first-frame.
- `core.bestSource` and `core.nextUntriedSource` accept candidate streams, source history, quality/selection context, and time inputs. This gives a concrete starting point for rebuilding source ranking and fallback behavior.

## Embedded framework clarification
The bundle contains 27 framework directories whose Mach-O files are approximately 51 KB each. LLVM inspection found zero-sized `__text` sections and zero symbol-table entries in those framework binaries. The main executable does not list these custom frameworks as dynamic dependencies. Therefore these embedded framework files appear to be stub shells, not the actual media libraries. The actual mpv/FFmpeg/libtorrent code appears in the main executable itself.

## Privacy and transport metadata recovered
- Bundle identity: `com.cinemax.app`, display name `CINEMAX`, version `1.1.0`, build `339`, minimum iOS `17.0`.
- `NSAppTransportSecurity.NSAllowsArbitraryLoads` is set to `true`. This broadly relaxes App Transport Security and should be replaced with narrowly scoped exceptions or removed after endpoint compatibility testing.
- The privacy manifest declares UserDefaults access (reason `CA92.1`) and file timestamp access (reason `C617.1`), with no collected data types and tracking disabled. This is a declaration snapshot, not proof that all SDK/API use is correctly covered.

## Repair already made
- Fixed the SHA-1 implementation in `extracted/CINEMAX.app/nuvio-compat.js`; it previously returned an MD5 digest.
- Added regression tests for SHA-1, MD5, SHA-256, and a basic Cheerio selector case.
- GitHub Actions run 48973139910 completed successfully, including the tests, static inventory, and unsigned IPA packaging.

Important limitation: the JS shim header says the same compatibility code must also be kept in `IosNuvioScriptRuntime.kt`. That Kotlin source is not present in the IPA extraction. The bundled JS resource was fixed and tested, but the native embedded copy (if used by this build) cannot yet be synchronized without source-level access.

## Build artifact
The workflow produced `RAIF-unsigned.ipa` from the extracted app bundle. It is unsigned, retains the original CINEMAX bundle identity (`com.cinemax.app`), and is not a new RAIF-branded release. It must be signed and device-tested before installation. Packaging success is not an Xcode rebuild.

## Next engineering steps
1. Reconstruct the Kotlin/Swift project layout from the retained symbol map and binary interfaces where practical.
2. Trace the Stremio manifest/catalog/meta/stream/subtitle calls and provider JS execution path.
3. Trace direct HTTP/HLS/DASH streams and libtorrent magnet/infohash/file-index flows through the bridge into mpv.
4. Add executable contract tests for add-on responses, URL/header propagation, torrent selection, cancellation, and player startup.
5. Replace the extracted CINEMAX identity and UI only after the reconstructed project is buildable and testable.
