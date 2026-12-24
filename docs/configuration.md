# Configure KeyRemap

Choose **Edit Mappings…** to open the profile file:

- **macOS:** `~/Library/Application Support/KeyRemap/config.json`
- **Windows:** `%USERPROFILE%\.config\KeyRemap\config.json`

Keep the file under 64 KiB. Use UTF-8 JSON with lowercase key names.

```json
{
  "mappings": [
    { "from": "f13", "to": "home" },
    { "from": "f14", "to": "end" }
  ],
  "taps": [
    { "modifier": "right_option", "key": "return", "timeout_ms": 250 }
  ]
}
```

Both arrays are optional. An empty object `{}` clears all rules.
The app rejects unknown fields, unknown names, duplicate sources, duplicate tap modifiers, and mappings to the same key.

## How rules interact

1. Direct mappings translate each `from` key to its `to` key once. Two rules can swap keys.
2. Tap rules apply to the **resulting modifier**. Physical keys that produce the same modifier share its tap rule.
3. A release before `timeout_ms` sends `key` once. The default is 250 ms. The range is 1–5000 ms.
4. Another key press, mouse click, or scroll uses the held modifier and cancels the tap.

The `modifier` field accepts only the eight modifiers below (and their cross-platform aliases).
The `key` field accepts any listed key except modifiers and `caps_lock`.
Direct mappings accept all listed keys.

## Key names

Names refer to physical positions on a US keyboard. The current input source determines the resulting character.

| Group | Names |
| --- | --- |
| Letters and numbers | `a`–`z`, `0`–`9` |
| Function keys | `f1`–`f20` |
| Modifiers | `left_shift`, `right_shift`, `left_control`, `right_control`, `left_option` (`left_alt`), `right_option` (`right_alt`), `left_command` (`left_win`, `left_super`), `right_command` (`right_win`, `right_super`) |
| Editing | `return`, `escape`, `tab`, `space`, `caps_lock`, `backspace`, `forward_delete` |
| Navigation | `home`, `end`, `page_up`, `page_down`, `left`, `right`, `up`, `down` |
| Punctuation | `minus`, `equal`, `left_bracket`, `right_bracket`, `backslash`, `semicolon`, `quote`, `grave`, `comma`, `period`, `slash` |

## Validate and reload from a shell

`--check FILE` validates the specified file without changing the keyboard. It returns zero on success.
`--reload` asks the running app to reload its profile.

On macOS (replace `/Applications` with `"$HOME/Applications"` if installed in your user Applications folder):

```sh
app=/Applications/KeyRemap.app/Contents/MacOS/KeyRemap
profile="$HOME/Library/Application Support/KeyRemap/config.json"
"$app" --check "$profile" && "$app" --reload
```

On Windows (PowerShell, using the `KeyRemap.exe` execution alias from Microsoft Store or the path to your standalone binary):

```powershell
$profile = "$env:USERPROFILE\.config\KeyRemap\config.json"
KeyRemap.exe --check $profile; if ($LASTEXITCODE -eq 0) { KeyRemap.exe --reload }
```

On macOS, `pkill -HUP -u "$(id -u)" -x KeyRemap` also triggers a reload.
You can also choose **Reload Mappings** from the menu. A validation error keeps the previous profile active.
Reload preserves a manual pause. A new launch starts with the saved profile.

## Troubleshooting

- **A different remapper owns the keyboard (macOS).** Quit that app before you resume KeyRemap. Inspect the current mappings with `hidutil property --get UserKeyMapping`.
- **Accessibility looks enabled after an update (macOS).** macOS can retain a previous build’s signature. Quit KeyRemap. Remove its old Accessibility entry, add the current app, and reopen it.
- **Elevated windows ignore remapping (Windows).** KeyRemap runs without administrator privileges, so Windows UIPI suspends hooks while an elevated UAC window has focus.
- **The app stopped unexpectedly.** Reopen it and choose **Quit KeyRemap** to clear its mappings.
