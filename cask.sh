#!/bin/sh
set -eu
cd "$(dirname "$0")"

notarized=0
output=""
while [ $# -gt 0 ]; do
    case "$1" in
        --notarized)
            notarized=1
            shift
            ;;
        -*)
            echo "Usage: sh cask.sh [--notarized] [OUTPUT_PATH]" >&2
            exit 64
            ;;
        *)
            if [ -n "$output" ]; then
                echo "Usage: sh cask.sh [--notarized] [OUTPUT_PATH]" >&2
                exit 64
            fi
            output="$1"
            shift
            ;;
    esac
done

if command -v plutil >/dev/null 2>&1; then
    version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
else
    version=$(sed -n 's/.*<key>CFBundleShortVersionString<\/key><string>\([^<]*\)<\/string>.*/\1/p' Info.plist)
fi
if [ -z "$version" ]; then
    echo "Could not read CFBundleShortVersionString from Info.plist." >&2
    exit 1
fi

sha_file="build/KeyRemap-$version-macOS-arm64.zip.sha256"
if [ ! -f "$sha_file" ]; then
    echo "Missing checksum file: $sha_file. Run sh package.sh first." >&2
    exit 1
fi

sha256=$(awk 'NR == 1 { print $1 }' "$sha_file")
case "$sha256" in
    *[!0-9a-f]*|"")
        echo "Invalid SHA-256 in $sha_file: $sha256" >&2
        exit 1
        ;;
esac
if [ "${#sha256}" -ne 64 ]; then
    echo "Invalid SHA-256 length in $sha_file: $sha256" >&2
    exit 1
fi

render() {
    cat <<EOF
cask "key-remap" do
  version "$version"
  sha256 "$sha256"

  url "https://github.com/kevin-courbet/key-remap/releases/download/v#{version}/KeyRemap-#{version}-macOS-arm64.zip"
  name "KeyRemap"
  desc "Lightweight key remapper with modifier tap actions"
  homepage "https://github.com/kevin-courbet/key-remap"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :sequoia

  app "KeyRemap.app"

  uninstall quit: "io.github.kevin-courbet.KeyRemap"

  zap trash: "~/Library/Application Support/KeyRemap"
EOF
    if [ "$notarized" -eq 0 ]; then
        cat <<'EOF'

  caveats <<~EOS
    KeyRemap uses an ad hoc signature and lacks Apple notarization.
    If Gatekeeper blocks the first launch, see:
      https://support.apple.com/en-us/102445
  EOS
EOF
    fi
    printf 'end\n'
}

if [ -n "$output" ]; then
    mkdir -p "$(dirname "$output")"
    render > "$output"
else
    render
fi
