#!/bin/bash
# Builds and signs build/CommandTab.app. Set SIGN_ID to choose the signing identity.
# A stable identity matters: macOS ties the granted permissions to it.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product CommandTab
app=build/CommandTab.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/CommandTab "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp -R Resources/Localization/*.lproj "$app/Contents/Resources/"
id="${SIGN_ID:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
if [ -z "$id" ]; then
    echo "warning: no Apple Development identity, signing ad hoc; permissions reset on every build" >&2
    id=-
fi
codesign --force --options runtime --sign "$id" "$app"
codesign --verify --strict "$app"
echo "$app"
