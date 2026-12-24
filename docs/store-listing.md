# Microsoft Store Listing Copy

Ready-to-paste Partner Center metadata for KeyRemap (Windows x64 MSIX).

## Identity and Properties

- **Reserved app name / DisplayName:** `KeyRemap`
- **PublisherDisplayName:** `Kevin Courbet`
- **Publisher:** `CN=E7449C3B-2753-4F65-AE20-E4DF9A2107A7`
- **Category:** Utilities & tools
- **Privacy policy URL:** `https://github.com/kevin-courbet/key-remap/blob/main/PRIVACY.md`
- **Support contact:** `kevin.courbet@pm.me`
- **Website:** `https://github.com/kevin-courbet/key-remap`
- **Pricing:** Free

## Short Description

Remap keyboard keys and assign modifier tap actions from the Windows system tray.

## Description

KeyRemap is a minimalist Windows keyboard remapper that lives in the system tray. Map any physical key to another key, and give modifier keys a second action when tapped alone while keeping normal shortcuts working as usual.

All rules live in a single local JSON file (`%USERPROFILE%\.config\KeyRemap\config.json`) that you can edit in any text editor and reload live from the tray menu. KeyRemap starts with no mappings active and restores your keyboard immediately when you pause or quit.

Key capabilities:
- Remap individual physical keys directly, including two-way key swaps without chaining.
- Assign a tap action to any left or right modifier key (Control, Shift, Alt, or Windows) with a configurable timeout from 1 to 5000 ms.
- Hold any mapped modifier with another key, mouse click, or scroll wheel to deliver the normal chord without triggering the tap action.
- Pause, resume, open your configuration file, reload rules, or toggle Open at Login directly from a compact system tray menu.
- Validate profiles from the command line with `KeyRemap.exe --check` and reload a running instance with `KeyRemap.exe --reload`.

Requirements:
- Windows 10 (version 2004 or later) or Windows 11 on 64-bit x64 processors.
- KeyRemap runs without administrator privileges. Windows security (UIPI) suspends user-mode remapping while an elevated administrator window has focus.

Privacy and footprint:
KeyRemap runs entirely on your device with zero telemetry, zero analytics, and zero network requests. Keyboard events are processed strictly in memory and typed text is never saved. The Windows executable is 211 KB on disk.

## Search Terms

- `keyboard remapper`
- `key remap`
- `tap hold modifier`
- `hotkey`
- `keyboard utility`
- `caps lock remap`
- `system tray`

## Release Notes (1.0.0)

Initial Windows release of KeyRemap with direct key remapping, modifier tap actions, live JSON profile reload, Open at Login via Windows Startup Tasks, and `KeyRemap.exe --check` and `--reload` CLI commands.

## IARC Age Rating Answers

- All content descriptors (violence, sexual content, profanity, gambling, user-generated content, online interactions, location sharing, digital purchases): **No**.
- Expected rating: **Everyone (ESRB E / PEGI 3 / USK 0)**.

## Notes For Certification

```text
Overview:
KeyRemap is a lightweight Windows system tray utility that lets users remap keys and assign tap actions to modifier keys using a local JSON configuration file.

Capabilities / Extensions:
- runFullTrust: Required to install user-mode Win32 low-level keyboard and mouse hooks (SetWindowsHookExW with WH_KEYBOARD_LL and WH_MOUSE_LL) and inject mapped keystrokes via SendInput. KeyRemap requires no administrator privileges.
- windows.startupTask (KeyRemapStartup, disabled by default): Lets the user optionally enable Open at Login from the tray menu or Windows Settings > Apps > Startup.
- windows.appExecutionAlias (KeyRemap.exe): Lets users validate config files from a terminal with `KeyRemap.exe --check <file>` and reload a running instance with `KeyRemap.exe --reload`.

How to test:
1. Launch KeyRemap. It opens quietly in the Windows system tray with no console window and starts with no active mappings.
2. Click the drop icon in the system tray to open the menu. It displays "No Mappings", "Edit Mappings...", "Reload Mappings", "Open at Login", and "Quit KeyRemap".
3. Choose "Edit Mappings..." to open %USERPROFILE%\.config\KeyRemap\config.json, add a mapping such as {"mappings":[{"from":"f13","to":"home"}],"taps":[{"modifier":"right_alt","key":"return","timeout_ms":250}]}, save the file, and choose "Reload Mappings".
4. The tray icon turns ruby-filled to show remapping is active. Tapping Right Alt alone sends Return; holding Right Alt with another key delivers the normal shortcut.
5. Choose "Pause Remapping" or "Quit KeyRemap" to immediately unhook and restore standard keyboard behavior.

Privacy:
KeyRemap collects no personal data, keystrokes, analytics, or telemetry and makes zero network requests. All event handling stays strictly in memory on the device.
```
