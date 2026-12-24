#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=build/KeyRemap.app
bin=$app/Contents/MacOS/KeyRemap
resources=$app/Contents/Resources
mkdir -p build
if [ -e "$app" ]; then rm -rf "$app"; fi
mkdir -p "$app/Contents/MacOS" "$resources"
plutil -lint Info.plist
clang -fobjc-arc -Iplatform -Iplatform/mac -Wall -Wextra -Werror -fsyntax-only platform/mac/mac.m platform/mac/menu.m platform/mac/profile.m
blood check
blood lint
blood build -o "$bin"
cp Info.plist "$app/Contents/"
icons=$(mktemp -d)
trap 'rm -rf "$icons"' EXIT
xcrun actool --compile "$icons" --platform macosx --minimum-deployment-target 15.0 \
    --target-device mac --app-icon KeyRemap --output-partial-info-plist "$icons/icons.plist" KeyRemap.icon
cp "$icons/KeyRemap.icns" "$icons/Assets.car" "$resources/"
/usr/libexec/PlistBuddy -c "Merge $icons/icons.plist" "$app/Contents/Info.plist"
if [ -n "${SIGN_IDENTITY:-}" ] && [ "$SIGN_IDENTITY" != "-" ]; then
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
else
    codesign --force --options runtime --sign - "$app"
fi
codesign --verify --strict "$app"
"$bin" --check examples/config.json
