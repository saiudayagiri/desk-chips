#!/bin/sh
# Builds DeskChips.app.
#   --install  also copy it to ~/Applications and launch it
#   --zip      also pack it as build/DeskChips-<version>.zip for a release
set -eu
cd "$(dirname "$0")"

swift build -c release

APP=build/DeskChips.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/DeskChips "$APP/Contents/MacOS/DeskChips"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"   # ad-hoc signature so macOS can ask for calendar access
echo "Built $APP"

if [ "${1:-}" = "--install" ]; then
    mkdir -p "$HOME/Applications"
    pkill -x DeskChips 2>/dev/null || true
    rm -rf "$HOME/Applications/DeskChips.app"
    cp -R "$APP" "$HOME/Applications/"
    open "$HOME/Applications/DeskChips.app"
    echo "Installed and launched ~/Applications/DeskChips.app"
fi

if [ "${1:-}" = "--zip" ]; then
    VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
    ZIP="build/DeskChips-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "Packed $ZIP"
fi
