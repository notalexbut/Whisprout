#!/bin/bash
set -euo pipefail
# Usage: bash dmg.sh DIRECTORY_CONTAINING_BUILT_APP
dir=$(cd "$1" && pwd)
test -d "$dir/Whisprout.app"
scratch=$(mktemp -d "${TMPDIR:-/tmp}/Whisprout-DMG.XXXXXXXX")
trap 'rm -rf "$scratch"' EXIT
ditto --norsrc --noextattr "$dir/Whisprout.app" "$scratch/Whisprout.app"
codesign --verify --strict --verbose=2 "$scratch/Whisprout.app"
ln -s /Applications "$scratch/Applications"
hdiutil create -srcfolder "$scratch" -fs HFS+ -format UDZO -volname Whisprout "$dir/Whisprout.dmg"
hdiutil verify "$dir/Whisprout.dmg"
