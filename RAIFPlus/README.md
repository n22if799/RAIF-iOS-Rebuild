# RAIF PLUS — what the app does

Arabic-first cinematic streaming client built on the Stremio add-on protocol.

## Requirements

- iOS 17.0+
- Xcode 26 or newer (the project uses a file-system-synchronised group)
- No third-party packages

## Building

```bash
xcodebuild -project RAIFPlus.xcodeproj -scheme RAIFPlus \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

CI does exactly this on every push to `main` and publishes an unsigned IPA to a
GitHub release named `raifplus-build-<run>`.

## Structure

| Path | Purpose |
|---|---|
| `RAIFPlus/RAIFPlusApp.swift` | App entry point, environment injection |
| `RAIFPlus/HomeView.swift` | Hero, shelves, continue-watching, top bar |
| `RAIFPlus/DetailSheet.swift` | Title page: meta, episodes, streams |
| `RAIFPlus/Detail/EpisodePicker.swift` | Season tabs and per-episode source counts |
| `RAIFPlus/Player/` | AVPlayer surface, quiet chrome, options, subtitles |
| `RAIFPlus/Addon/` | Stremio manifest/catalog/meta/stream/subtitles client and stores |
| `RAIFPlus/Library/` | Watchlist and resume positions |
| `RAIFPlus/Settings/` | Add-on manager with health check, playback and subtitle settings |

## Add-on protocol

Implemented natively with `URLSession`: `manifest.json`, `/catalog/…`,
`/meta/…`, `/stream/…`, `/subtitles/…`. Manifests are validated before an
add-on is enabled; direct HTTP(S) streams play in `AVPlayer`. Torrent
(`infoHash`) descriptors are listed but cannot play — no torrent engine is
linked into this build.

Series use the Stremio video id form `tt1234567:season:episode` when requesting
streams, so episode selection resolves real sources per episode.

## Known limits

- No torrent/P2P playback.
- DASH manifests are not decoded; HLS and progressive HTTP(S) play.
- Subtitles are fetched from add-ons and parsed from SRT; ASS/SSA styling is not applied.
- Not tested on a physical device from this environment.
