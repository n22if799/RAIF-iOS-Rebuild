# RAIF iOS

RAIF is the iOS-focused streaming application built from the official NuvioMobile
open-source source tree and maintained as an independent RAIF product.

## Source and licensing

- Upstream source: https://github.com/NuvioMedia/NuvioMobile
- Imported upstream branch: `cmp-rewrite`
- Upstream license: GPL-3.0 (see `LICENSE.NUVIO-GPL-3.0`)
- Provenance and compliance notes: [UPSTREAM-SOURCE.md](UPSTREAM-SOURCE.md)

RAIF branding and application changes do not remove the upstream copyright,
license notices, or the GPL obligations for distributed derivative source.

## Current work branches

- `raif/upstream-base`: complete imported iOS/Kotlin application source,
  RAIFCore compatibility work, add-on and stream parsing fixes, and build setup.
- `raif/brand-refresh`: RAIF display identity, RAIF dark teal theme, and
  safer add-on manifest parsing/log handling, pending validation and merge.

## Application scope

The imported source includes the Compose Multiplatform application, iOS SwiftUI
shell, MPVKit player bridge, Stremio add-on support, stream discovery, torrent
handoff, subtitle/audio controls, and playback features.

RAIF-specific work prioritizes:
1. Add-on installation, manifest validation, source discovery, and resilient
   stream parsing.
2. Direct links and magnet/info-hash playback handoff.
3. MPV playback controls, audio/subtitle tracks, and iOS background/PiP behavior.
4. A distinct RAIF interface and application identity.

## Build status

GitHub Actions performs iOS Simulator unit tests and attempts an unsigned
arm64 iOS IPA build on macOS. A completed green build and uploaded IPA artifact
are required before claiming the app is build-ready. See
[GitHub Actions](https://github.com/n22if799/RAIF-iOS-Rebuild/actions).

The earlier extracted IPA under `extracted/` is retained as a reference only;
it is not the source tree used for the new RAIF build.
