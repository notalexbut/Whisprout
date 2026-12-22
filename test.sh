#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
export MACOSX_DEPLOYMENT_TARGET=15.0
compile() {
    swiftc -target arm64-apple-macosx15.0 -module-cache-path "${SWIFT_MODULECACHE_PATH:-$build/cache}" "$@"
}
compile Source/{Localization,Runtime}.swift Tests/main.swift -o "$build/plans"
"$build/plans" Source/models.json
compile Source/Insertion.swift Tests/Insertion/main.swift -o "$build/insertion"
"$build/insertion"
compile Source/{Localization,Runtime,Input,Shortcut,Insertion,Dictation,Views,PermissionGuide,Installer,InstallImage}.swift Tests/Setup/main.swift -o "$build/setup"
"$build/setup"
plutil -lint Info.plist Resources/*.lproj/InfoPlist.strings Packaging/Installer/{Info.plist,*.lproj/InfoPlist.strings}
python3 -B -c 'import ast,pathlib; [ast.parse(p.read_text()) for p in pathlib.Path("Source").glob("*.py")]'

# Resolve the actual bundle localizations without changing the Mac's preferences.
probe="$build/Whisprout.app/Contents"
mkdir -p "$probe/MacOS" "$probe/Resources"
cp Info.plist "$probe/"
plutil -replace CFBundleIdentifier -string app.whisprout.testlocalization "$probe/Info.plist"
cp -R Resources/*.lproj "$probe/Resources/"
compile Source/{Localization,Runtime,Input,Shortcut,Insertion,Dictation,Views,PermissionGuide,Installer,InstallImage}.swift Tests/Localization/main.swift -o "$probe/MacOS/Whisprout"
"$probe/MacOS/Whisprout" en -AppleLanguages '(en-US,zh-Hans)' -AppleLocale zh_CN
"$probe/MacOS/Whisprout" zh-Hans -AppleLanguages '(zh-Hans-CN,en)' -AppleLocale en_US
"$probe/MacOS/Whisprout" zh-Hant -AppleLanguages '(zh-Hant-TW,en)' -AppleLocale en_US

if [[ -n "${TEST_DMG_APP:-}" ]]; then
    compile Source/{Localization,Runtime,Input,Shortcut,Insertion,Dictation,Views,PermissionGuide,Installer,InstallImage}.swift Tests/Install/main.swift -o "$build/install"
    "$build/install" "$TEST_DMG_APP"
fi
