#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
export MACOSX_DEPLOYMENT_TARGET=15.0
compile() {
    swiftc -target arm64-apple-macosx15.0 -module-cache-path "${SWIFT_MODULECACHE_PATH:-$build/cache}" "$@"
}
compile Source/Runtime.swift Tests/main.swift -o "$build/plans"
"$build/plans" Source/models.json
compile Source/Insertion.swift Tests/Insertion/main.swift -o "$build/insertion"
"$build/insertion"
compile Source/{Runtime,Input,Shortcut,Insertion,Dictation,Views,PermissionGuide}.swift Tests/Setup/main.swift -o "$build/setup"
"$build/setup"
plutil -lint Info.plist Resources/*.lproj/InfoPlist.strings
python3 -B -c 'import ast,pathlib; [ast.parse(p.read_text()) for p in pathlib.Path("Source").glob("*.py")]'
