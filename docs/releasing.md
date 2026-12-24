# Release checks

Use the main checkout on an Apple Silicon Mac with Xcode 26 and Blood 0.0.22.
The local release gate works without GitHub. GitHub Actions also checks the build on pushes and pull requests.

1. Set `CFBundleShortVersionString` in `Info.plist`. Increment `CFBundleVersion`.
2. Integrate the changes on `main`. Record the commit with `git rev-parse HEAD`.
3. Export that exact commit to a clean directory with `git archive`. Run `sh package.sh` there.
4. Save the check log, commit ID and SHA-256 file together. Verify the archive with `shasum -a 256 -c` from `build/`.
5. On a test Mac, check first launch, reload, pause, resume, and quit. Use [the acceptance scenarios](intents/key-remap.md).
6. Before publication, verify that `main` still names the tested commit and the archive still matches the recorded checksum.
7. Publish the exact ZIP and checksum in a GitHub Release tagged `v<version>` at that commit.
8. Download the release assets and verify the checksum again.

`package.sh` checks the native code, runs Blood checks and lint, builds the app and compiles the icon.
It signs the bundle locally, verifies the extracted archive and validates the example profile.
The release notes must state the architecture, minimum macOS version and notarization status.
Personal profiles, credentials and signing keys stay outside the release.
