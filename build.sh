#!/bin/sh
# Builds build/Unpill.app. With "install", also copies it to /Applications and opens it.
set -eu
cd "$(dirname "$0")"

app=build/Unpill.app
rm -rf build
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset

swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$app/Contents/MacOS/Unpill"
cp Info.plist "$app/Contents/Info.plist"

swift scripts/make-icon.swift build/icon.png
for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s * 2)) $((s * 2)) build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

# A stable signature keeps the Open at Login registration valid from one build to the next.
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ { print $2; exit }')
codesign --force --sign "${identity:--}" "$app"

if [ "${1:-}" = install ]; then
    osascript -e 'quit app id "com.firas.unpill"' 2>/dev/null || true
    # Opening the new copy while the old one is still quitting fails, so wait for it to go.
    while pgrep -xq Unpill; do sleep 0.2; done
    rm -rf /Applications/Unpill.app
    cp -R "$app" /Applications/Unpill.app
    open /Applications/Unpill.app
fi
