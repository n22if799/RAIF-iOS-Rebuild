# RAIFCore source discovery integration

This package now provides a reusable Stremio source-discovery pipeline:

1. `StremioAddonClient.fetchManifest(at:)` validates and downloads an add-on manifest.
2. `StremioAddonManifest.canHandleStream(type:id:)` checks the advertised resource, content type and ID prefixes.
3. `StremioAddonClient.fetchStreams(manifestURL:type:id:)` fetches stream descriptors with a timeout and response-size ceiling.
4. `StremioSourceService.discover(type:id:from:contentID:)` parses supported direct and magnet links, creates source candidates and ranks them using `SourcePreferencesStore`.
5. `StremioSourceService.discoverSubtitles(type:id:from:contentID:)` aggregates subtitle tracks from add-ons advertising the `subtitles` resource, rejects malformed or credential-bearing subtitle URLs, and prioritizes the saved preferred subtitle language (including ISO-639 two/three-letter aliases).

## SwiftUI/app call site

The host app should retain the user's installed add-on manifest URLs in its own secure/persistent settings layer, then pass them into the service. Do not hard-code private add-on URLs, API keys, account tokens or personal configuration into this repository.

```swift
let sourceService = StremioSourceService(
    preferencesStore: SourcePreferencesStore()
)

let result = await sourceService.discover(
    type: "movie",
    id: "tt1234567",
    from: installedAddons.map {
        StremioAddonInstall(manifestURL: $0.manifestURL)
    },
    contentID: "tt1234567"
)

// Render result.sources in the source picker.
let subtitleResult = await sourceService.discoverSubtitles(
    type: "movie",
    id: "tt1234567",
    from: installedAddons.map {
        StremioAddonInstall(manifestURL: $0.manifestURL)
    }
)
// Offer subtitleResult.subtitles to the player's subtitle-track selector.
// For .direct candidates, pass candidate.url to the existing player adapter.
// For .torrent candidates, pass stream.playableLink to the app's torrent engine adapter.
// Display result.failures as per-add-on errors, not as a global playback failure.
```

## Integration boundary

This package returns validated source metadata and ranked playback links. It does not itself implement torrent downloading, MPV playback, subtitle selection, PiP, or the app's SwiftUI screens. Those require the original host-app source and its player-engine bridge. A magnet result is therefore a hand-off request for the host torrent engine, not proof that a torrent has started playing.

Stremio `behaviorHints.proxyHeaders.request` is preserved in the direct-player handoff; the host player must apply those headers to its request. Quality is inferred only from explicit labels in the add-on's stream title/description/filename. Audio/subtitle languages, file size and seeds are copied only when explicitly supplied in the stream descriptor or behavior hints. Measured speed and latency remain unknown until the host app performs real measurements; the service does not invent those values.
