#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ -n "${NOTARY_PROFILE:-}" ]; then
    if [ -z "${SIGN_IDENTITY:-}" ] || [ "$SIGN_IDENTITY" = "-" ]; then
        echo "NOTARY_PROFILE requires SIGN_IDENTITY to be a Developer ID Application identity." >&2
        exit 2
    fi
fi
sh build.sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
cd build
archive="KeyRemap-$version-macOS-arm64.zip"
bin=KeyRemap.app/Contents/MacOS/KeyRemap
test "$(lipo -archs "$bin")" = arm64
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
if [ -n "${NOTARY_PROFILE:-}" ]; then
    ditto -c -k --norsrc --keepParent KeyRemap.app "$stage/notarize.zip"
    xcrun notarytool submit "$stage/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$stage/notary.plist"
    status=$(plutil -extract status raw "$stage/notary.plist")
    id=$(plutil -extract id raw "$stage/notary.plist")
    if [ "$status" != "Accepted" ]; then
        echo "Notarization failed ($status). Inspect with: xcrun notarytool log $id --keychain-profile $NOTARY_PROFILE" >&2
        exit 1
    fi
    xcrun stapler staple KeyRemap.app
    xcrun stapler validate KeyRemap.app
    spctl --assess --type execute --verbose=4 KeyRemap.app
fi
mkdir "$stage/dist"
ditto KeyRemap.app "$stage/dist/KeyRemap.app"
cp ../LICENSE "$stage/dist/"
ditto -c -k --norsrc "$stage/dist" "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/unpacked"
codesign --verify --strict "$stage/unpacked/KeyRemap.app"
if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun stapler validate "$stage/unpacked/KeyRemap.app"
    spctl --assess --type execute --verbose=4 "$stage/unpacked/KeyRemap.app"
fi
"$stage/unpacked/$bin" --check ../examples/config.json
mv "$stage/$archive" "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
