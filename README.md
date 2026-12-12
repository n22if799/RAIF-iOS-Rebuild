# RAIF iOS Rebuild

This repository is the inspection workspace for the uploaded iOS application package.

## Current status

- The uploaded IPA was successfully extracted by GitHub Actions.
- Extracted bundle: [`extracted/CINEMAX.app/`](extracted/CINEMAX.app/).
- Technical inspection: [`AUDIT-IPA-2026-12-12.md`](AUDIT-IPA-2026-12-12.md).
- The workflow removes provisioning profiles and code-signature directories from the extracted copy.
- Token-like path segments in the public extracted add-on list were redacted to avoid publishing potentially private provider credentials. The original IPA/release asset is not modified.

## Importing a future IPA from iPhone

For files too large for the normal repository uploader, attach the IPA as an asset to a GitHub Release. The Actions workflow downloads the uploaded `.ipa` asset, extracts the app bundle, and commits the result.

## Critical limitation

An IPA is a compiled application package. Extraction recovers the app bundle, executable, frameworks, assets, plists, and bundled resources. It does **not** restore original Swift, Kotlin, Gradle, or Xcode project source files. The extracted executable cannot be treated as a maintainable source tree.

Real source-level fixes, UI/player redesign, tests, and a reproducible new IPA require the matching source repository/archive used to build this IPA. No successful Xcode/Gradle source build has been performed in this repository yet.
