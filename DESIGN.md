# KeyRemap for macOS

People remap a few keys and then forget about the app.
They open the menu to pause remapping, change their mappings, or fix a problem.
People and agents edit the mappings in a JSON file, so the menu stays the same size for any number of mappings.

## Menu

Use one `NSMenu` with standard text items so that macOS controls alignment, type, color, keyboard use and VoiceOver.
Do not add custom views, submenus or item icons.
Never list the mappings.

Order the items by use: remapping, mappings file, login and quit.
Show a disabled status item only when something prevents remapping, with the recovery action directly below it.
The pause and resume commands already show the normal states.
Missing mappings take priority over missing Accessibility access because an empty app needs no access.
Mention Accessibility access only when the current mappings need it.

## Menu bar symbol

The app's signature is a drop.
A filled drop means active, an outline means paused or no mappings, and a warning triangle means that access is missing.
Use the template symbol, and give each state its own tooltip and accessibility label.
The ruby color belongs to the app icon.

## Words

Use "mappings" for the user's rules and "remapping" for the activity.
Use title case for commands and complete sentences for tooltips and alerts.
End a command with an ellipsis when it continues in another window.
