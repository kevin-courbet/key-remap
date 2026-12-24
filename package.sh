#!/bin/sh
set -eu
cd "$(dirname "$0")"
sh build.sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
cd build
archive="KeyRemap-$version-macOS-arm64.zip"
bin=KeyRemap.app/Contents/MacOS/KeyRemap
test "$(lipo -archs "$bin")" = arm64
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/dist"
ditto KeyRemap.app "$stage/dist/KeyRemap.app"
cp ../LICENSE "$stage/dist/"
ditto -c -k --norsrc "$stage/dist" "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/unpacked"
codesign --verify --strict "$stage/unpacked/KeyRemap.app"
"$stage/unpacked/$bin" --check ../examples/config.json
mv "$stage/$archive" "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
shasum -a 256 -c "$archive.sha256"
