<img src="docs/icon.png" width="88" alt="">

# KeyRemap

KeyRemap is a lightweight macOS key remapper. It takes **2.05 MB** on disk and uses about **14 MiB of memory** at idle.

Remap keys and give a modifier a second action when you tap it alone.
Configure your mappings in one local JSON file and control them from the menu bar.

**[Download for Apple Silicon (1.82 MB)](https://github.com/kevin-courbet/key-remap/releases/latest)** · [Configuration](docs/configuration.md) · [Build from source](#build-from-source)

## Install

KeyRemap requires macOS 15 or later on Apple Silicon. The ZIP includes the app and license.
The app bundle includes a 291 KB executable.
The app has an ad hoc signature and lacks Apple notarization. Gatekeeper can block the first launch.

### Homebrew

```sh
brew install --cask kevin-courbet/tap/key-remap
```

If Homebrew prompts to trust the tap, run `brew trust kevin-courbet/tap` and re-run the install command.

### Direct download

1. Download the ZIP and its `.sha256` file from the same release.
2. In the download folder, run `shasum -a 256 -c KeyRemap-*-macOS-arm64.zip.sha256`.
3. Extract the ZIP. Move `KeyRemap.app` to Applications and open it.
4. If Gatekeeper blocks the app, see [Apple’s instructions](https://support.apple.com/en-us/102445).

## Set up your keys

KeyRemap starts with **no mappings**. Click the drop in the menu bar and choose **Edit Mappings…**.
For example, this profile maps F13 to Home. A tap on Right Option sends Return. Right Option still works in shortcuts.

```json
{
  "mappings": [{ "from": "f13", "to": "home" }],
  "taps": [{ "modifier": "right_option", "key": "return", "timeout_ms": 250 }]
}
```

Save the file and choose **Reload Mappings**.
If you use tap actions, allow KeyRemap in **System Settings → Privacy & Security → Accessibility**.
Choose **Resume Remapping**. A filled drop means the profile is active.

The menu lets you pause, resume, or start the app at login.
See the [key names, validation command, and reload instructions](docs/configuration.md) for automation.

## Privacy and behavior

KeyRemap uses macOS HID mappings for direct changes.
Only tap actions need a Quartz event tap. The app processes those events locally and never saves typed text.
Secure Input can suspend tap actions while direct mappings remain active.

To uninstall, turn off **Open at Login**, choose **Quit KeyRemap**, and move the app to Trash.
Quit restores the keyboard. Your profile stays in `~/Library/Application Support/KeyRemap/`.

## Build from source

Install [Blood 0.0.22](https://github.com/anomalyco/blood/releases/tag/v0.0.22) and Xcode 26 or later.
Select the full Xcode installation in Xcode Settings → Locations.

```sh
sh build.sh
open build/KeyRemap.app
```

Blood handles configuration, tap decisions, and menu commands. The Objective-C bridge connects those to IOKit, Quartz, and AppKit.
See [Release checks](docs/releasing.md) for packaging.

## License

The [MIT license](LICENSE) permits use, modification, and redistribution.
