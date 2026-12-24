# Keyboard remapping

## Outcome

Mac users can remap keys and give a modifier a different action when tapped alone.
The menu stays compact regardless of the number of rules.

## Users

People and their agents edit the same local JSON file.

## Authority

The user owns their mappings.
The public app has no default mappings.

## Invariants

The app never records typed text or polls the keyboard.
It preserves unrelated HID mappings and rejects invalid configurations before changing the keyboard.
It requests Accessibility only when a configured action needs it.

## Behavior

macOS applies direct mappings once, then KeyRemap handles taps on the resulting logical modifiers.
An isolated release before the configured deadline sends one key press and release.
Any chord uses the modifier without a trailing tap.

## Acceptance scenarios

### KEY-001: Tap a modifier

An isolated tap sends the assigned key once.
A release at or after the configured deadline sends nothing.

### KEY-002: Use a shortcut

Pressing another key or clicking while holding the modifier delivers the shortcut without a tap.

### KEY-003: Apply direct mappings

Each physical source produces its configured destination without chaining.
Direct mappings alone require no resident event tap.

### KEY-004: Run at login

Open at Login controls the system login item.
The app loads the saved profile on launch.

### KEY-005: Pause and resume

Pause and Quit restore the keyboard.
Resume reapplies the profile.

### KEY-006: Resolve permissions

When a modifier tap needs Accessibility, the menu offers the relevant settings and a way to resume.

### KEY-007: Start without a profile

First launch creates an empty profile without changing the keyboard.
The menu lets the user open and reload the file.
It never enumerates the user's mappings.

### KEY-008: Reload safely

Reload accepts twenty or more distinct sources without changing menu size.
Invalid rules produce an actionable error and preserve the previous working profile.
The command line can validate a profile without changing the keyboard.

## Open decisions and unverified scenarios

A fresh login requires a manual check.
