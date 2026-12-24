<img src="docs/icon.png" width="88" alt="">

# KeyRemap

KeyRemap is a lightweight key remapper for macOS and Windows. On macOS it takes **2.05 MB** on disk and uses about **14 MiB of memory** at idle.

Remap keys and give a modifier a second action when you tap it alone.
Configure your mappings in one local JSON file and control them from the menu bar or system tray.

**[Download latest release](https://github.com/kevin-courbet/key-remap/releases/latest)** · [Configuration](docs/configuration.md) · [Build from source](#build-from-source)

## Install

### macOS (Apple Silicon, macOS 15+)

The ZIP includes the app and license. The app bundle includes a 291 KB executable.
The macOS build has an ad hoc signature and lacks Apple notarization. Gatekeeper can block the first launch.

#### Homebrew

```sh
brew install --cask kevin-courbet/tap/key-remap
```

If Homebrew prompts to trust the tap, run `brew trust kevin-courbet/tap` and re-run the install command.

#### Direct download

1. Download the ZIP and its `.sha256` file from the same release.
2. In the download folder, run `shasum -a 256 -c KeyRemap-*-macOS-arm64.zip.sha256`.
3. Extract the ZIP. Move `KeyRemap.app` to Applications and open it.
4. If Gatekeeper blocks the app, see [Apple’s instructions](https://support.apple.com/en-us/102445).

### Windows (x64, Windows 10 2004+ / Windows 11)

Build a Microsoft Store MSIX package and portable ZIP with `package-windows.ps1` (see [Release checks](docs/releasing.md)).

## Set up your keys

KeyRemap starts with **no mappings**. Click the drop in the menu bar or system tray and choose **Edit Mappings…**.
For example, this profile maps F13 to Home. A tap on Right Option (or `right_alt`) sends Return. Right Option still works in shortcuts.

```json
{
  "mappings": [{ "from": "f13", "to": "home" }],
  "taps": [{ "modifier": "right_option", "key": "return", "timeout_ms": 250 }]
}
```

Save the file and choose **Reload Mappings**.
On macOS, if you use tap actions, allow KeyRemap in **System Settings → Privacy & Security → Accessibility**.
Choose **Resume Remapping**. A filled drop means the profile is active.

The menu lets you pause, resume, or start the app at login.
See the [key names, validation command, and reload instructions](docs/configuration.md) for automation.

## Privacy and behavior

KeyRemap processes keyboard events locally and never saves typed text.
On macOS, direct mappings use HID `UserKeyMapping` and only tap actions install a Quartz event tap; Secure Input suspends tap actions while direct mappings stay active.
On Windows, active profiles use low-level user-mode keyboard hooks with `SendInput` (plus a mouse hook when tap rules exist) without administrator privileges; elevated UAC windows ignore non-elevated hooks.

To uninstall, turn off **Open at Login**, choose **Quit KeyRemap**, and remove the app.
Quit restores the keyboard. Your profile stays in `~/Library/Application Support/KeyRemap/` on macOS or `%USERPROFILE%\.config\KeyRemap\` on Windows.

## Build from source

Install [Blood 0.0.22](https://github.com/anomalyco/blood/releases/tag/v0.0.22).

On macOS (Xcode 26 or later):

```sh
sh build.sh
open build/KeyRemap.app
```

On Windows (Clang/LLVM and Windows 10/11 SDK):

```powershell
pwsh -NoProfile -File package-windows.ps1
```

Blood handles configuration, tap decisions, and menu state across all platforms. Small native bridges under `platform/mac/` and `platform/win/` connect Blood to IOKit, Quartz, AppKit, and Win32.
See [Release checks](docs/releasing.md) for packaging.

## License

The [MIT license](LICENSE) permits use, modification, and redistribution.
