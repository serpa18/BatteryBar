#!/bin/zsh
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$ROOT"

INSTALL_TO_APPLICATIONS=true
for arg in "$@"; do
    case "$arg" in
        --no-install)
            INSTALL_TO_APPLICATIONS=false
            ;;
        *)
            echo "Unknown option: $arg" >&2
            exit 2
            ;;
    esac
done
if [[ "${CI:-false}" == "true" ]]; then
    INSTALL_TO_APPLICATIONS=false
fi

APP_NAME="BatteryBar"
APP_BUNDLE="$ROOT/build/$APP_NAME.app"
EXECUTABLE="$APP_BUNDLE/Contents/MacOS/$APP_NAME"
RESOURCES_DIR="$APP_BUNDLE/Contents/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$RESOURCES_DIR"

if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
    echo "-> Generating AppIcon.icns"
    swift "$ROOT/scripts/make-icon.swift" "$ROOT/Resources/AppIcon.icns"
fi

echo "-> Compiling $APP_NAME (arm64)"
swiftc \
    -parse-as-library \
    -O \
    -target arm64-apple-macos14.0 \
    -framework AppKit \
    -framework SwiftUI \
    -framework IOKit \
    -framework Combine \
    -framework UserNotifications \
    -framework ServiceManagement \
    Sources/**/*.swift \
    -o "$EXECUTABLE"

chmod 755 "$EXECUTABLE"
cp "$ROOT/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"

echo "-> Codesigning $APP_NAME.app (ad-hoc)"
/usr/bin/codesign --force --deep --timestamp=none --sign - "$APP_BUNDLE"
/usr/bin/codesign --verify --strict --deep "$APP_BUNDLE"

echo "Built: $APP_BUNDLE"

if [[ "$INSTALL_TO_APPLICATIONS" == true ]]; then
    echo "-> Installing to /Applications/$APP_NAME.app"
    rm -rf "/Applications/$APP_NAME.app"
    /usr/bin/ditto "$APP_BUNDLE" "/Applications/$APP_NAME.app"
    /usr/bin/codesign --verify --strict --deep "/Applications/$APP_NAME.app"
    echo "Installed: /Applications/$APP_NAME.app"
fi
