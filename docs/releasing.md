# Release checks

KeyRemap uses local builds and the Basecamp `gh-signoff` process on owned machines (`mac` for macOS, `beast` for Windows and Linux).
GitHub Actions is never used.

## Basecamp local signoff

Push a clean commit and run `sh signoff.sh` (or `sh signoff.sh mac` and `sh signoff.sh windows` separately).
`signoff.sh` exports the exact `HEAD` commit via `git archive`, runs the platform build and packaging gates, and posts `signoff/mac` and `signoff/windows` commit statuses on that exact SHA via `gh signoff`.
Use `SIGNOFF_DRY_RUN=1 sh signoff.sh <lane>` to validate locally without posting GitHub commit statuses.

## macOS release steps

Use the main checkout on an Apple Silicon Mac (`mac`) with Xcode 26 and Blood 0.0.22.

1. Set `CFBundleShortVersionString` in `Info.plist`. Increment `CFBundleVersion`.
2. Integrate the changes on `main`. Record the commit with `git rev-parse HEAD`.
3. Export that exact commit to a clean directory with `git archive`. Run `sh package.sh` there (or run `sh signoff.sh mac` on the pushed commit).
4. Save the check log, commit ID and SHA-256 file together. Verify the archive with `shasum -a 256 -c` from `build/`.
5. On a test Mac, check first launch, reload, pause, resume, and quit. Use [the acceptance scenarios](intents/key-remap.md).
6. Before publication, verify that `main` still names the tested commit and the archive still matches the recorded checksum.
7. Publish the exact ZIP and checksum in a GitHub Release tagged `v<version>` at that commit.
8. Download the release assets and verify the checksum again.
9. Update `Casks/key-remap.rb` in `kevin-courbet/homebrew-tap` with `sh cask.sh` (pass `--notarized` for notarized releases) and audit it with `brew audit --cask`.

`package.sh` checks the native code, runs Blood checks and lint, builds the app and compiles the icon.
It signs the bundle locally, verifies the extracted archive and validates the example profile.
The release notes must state the architecture, minimum macOS version and notarization status.
Personal profiles, credentials and signing keys stay outside the release.

## Developer ID signing and notarization

When an Apple Developer Program account is available, store notarization credentials in the macOS Keychain once:

```sh
xcrun notarytool store-credentials keyremap-notary \
  --apple-id "<apple-id>" \
  --team-id "<team-id>" \
  --password "<app-specific-password>"
```

Then run `package.sh` with both `SIGN_IDENTITY` and `NOTARY_PROFILE` set:

```sh
SIGN_IDENTITY="Developer ID Application: <Name> (<TEAMID>)" \
NOTARY_PROFILE="keyremap-notary" \
sh package.sh
```

`build.sh` signs the bundle with `--options runtime --timestamp`, and `package.sh` submits the archive to Apple's notary service, staples the ticket to `KeyRemap.app`, and verifies `codesign`, `stapler validate`, and `spctl --assess` on the unpacked release bundle.
Setting `NOTARY_PROFILE` without a Developer ID `SIGN_IDENTITY` exits with an error.

## Windows (Microsoft Store MSIX and portable ZIP)

Run `package-windows.ps1` on Windows x64 with Blood 0.0.22, Clang/LLVM, and the Windows 10/11 SDK (`makeappx.exe`):

```powershell
pwsh -NoProfile -File package-windows.ps1 `
  -IdentityName "<PartnerCenterIdentityName>" `
  -Publisher "<PartnerCenterPublisherDN>" `
  -PublisherDisplayName "<PublisherDisplayName>"
```

The script checks and builds `build\KeyRemap.exe`, verifies the `x64` `WINDOWS_GUI` PE header, validates `examples\config.json` and cross-platform modifier aliases, and outputs `build\KeyRemap-<version>-Windows-x64.msix`, `build\KeyRemap-<version>-Windows-x64.zip`, and their `.sha256` files.
Upload the `.msix` directly to Microsoft Partner Center; Microsoft signs Store MSIX packages with its store certificate during certification.
Pass `-SelfSign` only for local sideload testing.
