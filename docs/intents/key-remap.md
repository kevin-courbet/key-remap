# Keyboard remapping

## Outcome

Users on macOS and Windows can remap keys and give a modifier a different action when tapped alone.
The menu stays compact regardless of the number of rules.

## Users

People and their agents edit the same local JSON file.
On macOS the file lives at `~/Library/Application Support/KeyRemap/config.json`.
On Windows the file lives at `%USERPROFILE%\.config\KeyRemap\config.json` so packaged Microsoft Store builds share the unvirtualized file with external editors and agents.

## Authority

The user owns their mappings.
The public app has no default mappings.

## Invariants

The app never records typed text or polls the keyboard.
It preserves unrelated HID mappings on macOS and rejects invalid configurations before changing the keyboard.
It requests Accessibility on macOS only when a configured action needs it.
It runs without administrator privileges on Windows.

## Behavior

Direct mappings apply once to each physical key without chaining, then KeyRemap handles taps on the resulting logical modifiers.
An isolated release before the configured deadline sends one key press and release.
Any chord uses the modifier without a trailing tap.
Modifier aliases (`left_alt`, `right_alt`, `left_win`, `right_win`, `left_super`, `right_super`) resolve to the same canonical USB HID keys as `left_option`, `right_option`, `left_command`, and `right_command`.
On macOS, direct mappings use HID `UserKeyMapping` and tap rules use a Quartz event tap.
On Windows, active profiles use low-level user-mode keyboard hooks with `SendInput` (filtering injected events) and install a low-level mouse hook only when tap rules exist.
Secure Input on macOS and elevated UAC windows on Windows suspend user-mode hook interception.

## Acceptance scenarios

### KEY-001: Tap a modifier

An isolated tap sends the assigned key once.
A release at or after the configured deadline sends nothing.

### KEY-002: Use a shortcut

Pressing another key or clicking while holding the modifier delivers the shortcut without a tap.

### KEY-003: Apply direct mappings

Each physical source produces its configured destination without chaining.
On macOS, direct mappings alone require no resident event tap.

### KEY-004: Run at login

Open at Login controls the system login item (macOS `SMAppService`, Windows MSIX `StartupTask` when packaged or `HKCU\...\Run` when unpackaged).
The app loads the saved profile on launch.

### KEY-005: Pause and resume

Pause and Quit restore the keyboard.
Resume reapplies the profile.

### KEY-006: Resolve permissions

When a modifier tap on macOS needs Accessibility, the menu offers the relevant settings and a way to resume.

### KEY-007: Start without a profile

First launch creates an empty profile without changing the keyboard.
The menu lets the user open and reload the file.
It never enumerates the user's mappings.

### KEY-008: Reload safely

Reload accepts twenty or more distinct sources without changing menu size.
Invalid rules produce an actionable error and preserve the previous working profile.
The command line can validate a profile without changing the keyboard.

### KEY-009: Accept cross-platform modifier aliases

Profiles may name modifiers with `left_alt`, `right_alt`, `left_win`, `right_win`, `left_super`, or `right_super` interchangeably with `left_option`, `right_option`, `left_command`, and `right_command`.
Duplicate mappings or tap rules targeting the same underlying key through different aliases are rejected.

### KEY-010: Run as a tray app on Windows

Launching KeyRemap on Windows shows a single system tray icon with no console window.
The tray menu exposes pause or resume, edit mappings, reload mappings, open at login, and quit in the same order as macOS.

### KEY-011: Reload via command line

Running `KeyRemap --reload` signals the running instance to reload its profile on macOS and Windows.

## Open decisions and unverified scenarios

A fresh login requires a manual check on macOS and Windows.
Interactive keyboard hook remapping and MSIX Store installation on a Windows desktop require manual verification on Windows hardware.
