#!/bin/sh
# Builds DeskChips.app.
#   --install  also move it to ~/Applications and launch it
#   --zip      also pack it as build/DeskChips-<version>.zip for a release
set -eu
cd "$(dirname "$0")"

# One app for Apple silicon and Intel Macs.
ARCHS="--arch arm64 --arch x86_64"
swift build -c release $ARCHS
BIN=$(swift build -c release $ARCHS --show-bin-path)

APP=build/DeskChips.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/DeskChips" "$APP/Contents/MacOS/DeskChips"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Sounds "$APP/Contents/Resources/Sounds"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"   # ad-hoc signature so macOS can ask for calendar access
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    pkill -x DeskChips 2>/dev/null || true
    rm -rf "$HOME/Applications/DeskChips.app"
    mv "$APP" "$HOME/Applications/"   # moved, not copied, so Spotlight finds only one DeskChips
    open "$HOME/Applications/DeskChips.app"
    echo "Installed and launched ~/Applications/DeskChips.app"
fi

if [ "${1:-}" = "--zip" ]; then
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
    ZIP="build/DeskChips-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    cp "$ZIP" build/DeskChips.zip   # same file under a fixed name, for the site's download link
    echo "Packed $ZIP"
fi
