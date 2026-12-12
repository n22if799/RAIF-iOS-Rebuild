# RAIF iOS Rebuild

This repository is the clean workspace for inspecting the supplied iOS application package.

## Import the IPA from an iPhone

1. Open the repository on GitHub.
2. Tap **Add file → Upload files**.
3. Select the file named **app 39.ipa** from the iPhone Files app.
4. Commit the upload to the `main` branch.

The GitHub Actions workflow then unpacks the IPA into `extracted/CINEMAX.app/`, removes signing-only provisioning/signature material, and commits the extracted bundle. The uploaded IPA is removed by the workflow after extraction to avoid storing a duplicate.

## Important limitation

An IPA is a compiled application package. Extraction recovers the app bundle, executable, frameworks, assets, plists, and bundled resources. It does **not** restore the original Swift, Kotlin, Gradle, or Xcode project source files. Those are still needed for genuine source-level fixes and a reproducible rebuild.

The extracted executable and third-party frameworks may be large. Do not treat this repository as a release-ready source tree until the original project sources are supplied and a real iOS build is verified.
