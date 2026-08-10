#!/bin/bash
#
# build.sh — build AppForClaude for release and package a distributable artifact.
#
# Produces:
#   build/Release/AppForClaude.app       — the built app bundle
#   dist/AppForClaude-<version>.zip      — signed-app zip for manual distribution
#   dist/AppForClaude-<version>.dmg      — drag-and-drop disk image (macOS only)
#
# Usage: ./build.sh [--skip-dmg] [--clean]
set -euo pipefail

cd "$(dirname "$0")"

SCHEME="AppForClaude"
CONFIGURATION="Release"
DERIVED_DATA="$(pwd)/build"
DIST_DIR="$(pwd)/dist"

# Read MARKETING_VERSION from the project so the artifact name stays in sync.
VERSION=$(grep -m1 "MARKETING_VERSION = " AppForClaude.xcodeproj/project.pbxproj | sed -E 's/.*MARKETING_VERSION = ([0-9.]+);.*/\1/')
if [ -z "$VERSION" ]; then
    VERSION="1.0.0"
fi

DO_DMG=1
for arg in "$@"; do
    case "$arg" in
        --skip-dmg) DO_DMG=0 ;;
        --clean)
            rm -rf "$DERIVED_DATA" "$DIST_DIR"
            ;;
    esac
done

echo "▸ Building $SCHEME ($CONFIGURATION) — v$VERSION"
xcodebuild \
    -project AppForClaude.xcodeproj \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -derivedDataPath "$DERIVED_DATA" \
    -quiet build

APP_PATH="$DERIVED_DATA/Build/Products/$CONFIGURATION/AppForClaude.app"
if [ ! -d "$APP_PATH" ]; then
    echo "❌ Build output not found at $APP_PATH" >&2
    exit 1
fi

mkdir -p "$DIST_DIR"

# --- /Applications shortcut (symlink) ---
# Point /Applications/AppForClaude.app at the freshly built bundle so
# Launchpad/Spotlight always open the latest build.
APPS_SYMLINK="/Applications/AppForClaude.app"
echo "▸ Symlinking $APP_PATH → $APPS_SYMLINK"
rm -f "$APPS_SYMLINK"
ln -s "$APP_PATH" "$APPS_SYMLINK"
echo "  ✓ $APPS_SYMLINK"

# --- ZIP ---
ZIP_PATH="$DIST_DIR/AppForClaude-$VERSION.zip"
rm -f "$ZIP_PATH"
echo "▸ Zipping $APP_PATH → $ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"
echo "  ✓ $ZIP_PATH ($(du -h "$ZIP_PATH" | cut -f1))"

# --- DMG ---
if [ "$DO_DMG" = "1" ]; then
    DMG_PATH="$DIST_DIR/AppForClaude-$VERSION.dmg"
    rm -f "$DMG_PATH"
    STAGING_DIR="$(mktemp -d)"
    echo "▸ Creating DMG → $DMG_PATH"
    ditto "$APP_PATH" "$STAGING_DIR/AppForClaude.app"
    ln -s /Applications "$STAGING_DIR/Applications"
    hdiutil create \
        -volname "AppForClaude $VERSION" \
        -srcfolder "$STAGING_DIR" \
        -ov -format UDZO \
        "$DMG_PATH" >/dev/null
    rm -rf "$STAGING_DIR"
    echo "  ✓ $DMG_PATH ($(du -h "$DMG_PATH" | cut -f1))"
fi

echo "✅ Done."
