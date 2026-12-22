#!/bin/bash
set -euo pipefail
# Usage: bash build.sh OUTPUT_DIR [PREBUILT_RUNTIME_TAR_GZ]
mkdir -p "$1"
out=$(cd "$1" && pwd)
src=$(cd "$(dirname "$0")" && pwd)
scratch=$(mktemp -d "${TMPDIR:-/tmp}/Whisprout.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
export MACOSX_DEPLOYMENT_TARGET=15.0
if [ -n "${2:-}" ]; then
    runtime=$2
else
    runtime="$scratch/runtime.tar.gz"
    bash "$src/runtime.sh" "$runtime"
fi
app="$out/Whisprout.app"
if [ -e "$app" ]; then echo "Choose a new output folder" >&2; exit 1; fi
bundle="$scratch/Whisprout.app"
resources="$bundle/Contents/Resources"
mkdir -p "$resources" "$bundle/Contents/MacOS"
cache="${SWIFT_MODULECACHE_PATH:-$scratch/cache}"
# Set DEVELOPER_ID_SHA1 to a Developer ID Application certificate fingerprint for distribution.
swiftflags=(-O)
if [[ -n "${DEVELOPER_ID_SHA1:-}" ]]; then swiftflags+=(-D DEVELOPER_ID); fi
swiftc "${swiftflags[@]}" -target arm64-apple-macosx15.0 -module-cache-path "$cache" "$src"/Source/*.swift -o "$bundle/Contents/MacOS/Whisprout"
if [ -n "${APP_ICON:-}" ]; then
    cp "$APP_ICON" "$resources/AppIcon.icns"
else
    swift -module-cache-path "$cache" "$src/icon.swift" "$scratch/AppIcon.iconset"
    iconutil -c icns "$scratch/AppIcon.iconset" -o "$resources/AppIcon.icns"
fi
plutil -lint "$src/Info.plist"
cp "$src/Info.plist" "$bundle/Contents/"
cp "$src/Source/engine.py" "$src/Source/models.json" "$resources/"
cp -R "$src"/Resources/*.lproj "$resources/"
cp "$src"/{LICENSE,THIRD_PARTY.md,requirements.txt} "$resources/"
if [[ -n "${DEVELOPER_ID_SHA1:-}" ]]; then
    mkdir "$resources/Runtime"
    /usr/bin/tar -xzf "$runtime" -C "$resources/Runtime"
    python3 -B "$src/Source/sign_runtime.py" "$resources/Runtime" "$DEVELOPER_ID_SHA1"
    /usr/bin/codesign --force --sign "$DEVELOPER_ID_SHA1" --timestamp --options runtime \
        --entitlements "$src/Resources/Whisprout.entitlements" "$bundle"
else
    cp "$runtime" "$resources/runtime.tar.gz"
    codesign --force --sign - --identifier app.whisprout.mac --timestamp=none "$bundle"
fi
codesign --verify --strict --verbose=2 "$bundle"
mv "$bundle" "$app"
echo "$app"
