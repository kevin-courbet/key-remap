# AGENTS.md

KeyRemap is a lightweight cross-platform key remapper built on a shared Blood 0.0.22 core (`main.blood`, `menu.blood`, `profile.blood`) with thin native adapters under `platform/mac/` and `platform/win/`.

## Local builds and Basecamp signoff

- Never add or use GitHub Actions workflows. All builds, checks, packaging, and signoff run locally on owned machines (`mac` for macOS, `beast` for Linux and Windows).
- macOS build and package: `sh build.sh` and `sh package.sh` (set `SIGN_IDENTITY` and `NOTARY_PROFILE` for Developer ID notarized builds).
- Windows build and MSIX package: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File package-windows.ps1` (or `pwsh`).
- Homebrew cask generation: `sh cask.sh` (`--notarized` for notarized macOS releases) against `build/KeyRemap-<version>-macOS-arm64.zip.sha256`.
- Basecamp exact-SHA signoff: push a clean commit and run `sh signoff.sh` (or `sh signoff.sh mac` / `sh signoff.sh windows`) to post `signoff/mac` and `signoff/windows` via `gh signoff`. Never run `gh signoff create` directly without running `signoff.sh`. Set `SIGNOFF_DRY_RUN=1` to validate a clean `HEAD` without posting GitHub commit statuses.
- GitHub CLI identity: `kevin-courbet`.

## Authority

- Observable behavior and acceptance scenarios: `docs/intents/key-remap.md`.
- Menu and visual principles: `DESIGN.md`.
- Release and store packaging procedure: `docs/releasing.md`.
