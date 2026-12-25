#!/bin/sh
# Builds build/Unpill.app.
#   ./build.sh           build only
#   ./build.sh install   build, copy to /Applications and open it
#   ./build.sh release   build with an ad hoc signature and zip it for a download
# Needs the Xcode Command Line Tools (xcode-select --install). Full Xcode is not required.
set -eu
cd "$(dirname "$0")"

app=build/Unpill.app
rm -rf build
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/AppIcon.iconset

swiftc -O -swift-version 5 -target arm64-apple-macos14.0 Sources/*.swift -o "$app/Contents/MacOS/Unpill"
cp Info.plist "$app/Contents/Info.plist"

# Translations. macOS quietly shows English for a file it cannot read, so check each one here.
for strings in Localization/*.lproj/*.strings; do
    plutil -lint "$strings" >/dev/null || { echo "$strings is not a valid strings file." >&2; exit 1; }
done
cp -R Localization/*.lproj "$app/Contents/Resources/"

swift scripts/make-icon.swift build/icon.png
for s in 16 32 128 256 512; do
    sips -z $s $s build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
    sips -z $((s * 2)) $((s * 2)) build/icon.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"

# Apple silicon runs nothing unsigned. If this Mac has an Apple Development identity, use it: a
# stable signature keeps the Open at Login registration valid from one build to the next. With no
# identity the signature is ad hoc, which works too. A release is always ad hoc, because a personal
# identity carries its owner's Apple ID inside the signature.
identity=-
if [ "${1:-}" != release ]; then
    found=$(security find-identity -v -p codesigning 2>/dev/null | awk '/Apple Development/ { print $2; exit }')
    identity=${found:--}
fi
codesign --force --sign "$identity" "$app"

if [ "${1:-}" = release ]; then
    version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
    ditto -c -k --keepParent "$app" "build/Unpill-$version.zip"
    echo "build/Unpill-$version.zip"
fi

if [ "${1:-}" = install ]; then
    osascript -e 'quit app id "com.firas.unpill"' 2>/dev/null || true
    # Opening the new copy while the old one is still quitting fails, so wait for it to go.
    tries=50
    while pgrep -f /Applications/Unpill.app/Contents/MacOS/Unpill >/dev/null; do
        tries=$((tries - 1))
        [ "$tries" -gt 0 ] || { echo "Unpill is still open. Quit it, then run this again." >&2; exit 1; }
        sleep 0.2
    done
    rm -rf /Applications/Unpill.app
    ditto "$app" /Applications/Unpill.app
    open /Applications/Unpill.app
fi
