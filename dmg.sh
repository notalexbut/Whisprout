#!/bin/bash
set -euo pipefail
# Usage: bash dmg.sh DIRECTORY_CONTAINING_BUILT_APP
dir=$(cd "$1" && pwd)
src=$(cd "$(dirname "$0")" && pwd)
test -d "$dir/Whisprout.app"
test ! -e "$dir/Whisprout.dmg"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/Whisprout-DMG.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
name="Install Whisprout.app"
test ! -e "$dir/$name"
wrapper="$scratch/$name"
contents="$wrapper/Contents"
pack="$src/Packaging/Installer"
payload="$contents/Helpers/Whisprout.app"
cache="${SWIFT_MODULECACHE_PATH:-$scratch/cache}"
mkdir -p "$contents"/{MacOS,Helpers,Resources}
ditto --norsrc --noextattr "$dir/Whisprout.app" "$payload"
codesign --verify --strict --verbose=2 "$payload"
cp "$pack/Info.plist" "$contents/"
for key in CFBundleVersion CFBundleShortVersionString; do
    value=$(plutil -extract "$key" raw "$payload/Contents/Info.plist")
    plutil -insert "$key" -string "$value" "$contents/Info.plist"
done
cp "$payload/Contents/Resources/AppIcon.icns" "$contents/Resources/"
cp -R "$pack"/*.lproj "$contents/Resources/"
swiftc -O -target arm64-apple-macosx15.0 -module-cache-path "$cache" \
    "$src"/Source/{Localization,Installer}.swift "$pack/main.swift" -o "$contents/MacOS/Installer"
if [[ -n "${DEVELOPER_ID_SHA1:-}" ]]; then
    codesign --force --sign "$DEVELOPER_ID_SHA1" --options runtime --timestamp "$wrapper"
else
    codesign --force --sign - --timestamp=none "$wrapper"
fi
codesign --verify --deep --strict --verbose=2 "$wrapper"
swift -module-cache-path "${SWIFT_MODULECACHE_PATH:-$scratch/cache}" \
    "$src/Packaging/Background.swift" "$scratch"
uvx --from dmgbuild==1.6.5 dmgbuild -s "$src/Packaging/layout.py" \
    -D "app=$wrapper" -D "art=$scratch/install.png" Whisprout "$dir/Whisprout.dmg"
if [[ -n "${DEVELOPER_ID_SHA1:-}" ]]; then
    codesign --force --sign "$DEVELOPER_ID_SHA1" --timestamp --identifier app.whisprout.mac.dmg "$dir/Whisprout.dmg"
    codesign --verify --strict --verbose=2 "$dir/Whisprout.dmg"
fi
hdiutil verify "$dir/Whisprout.dmg"
mv "$wrapper" "$dir/$name"
