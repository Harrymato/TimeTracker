#!/bin/bash
set -euo pipefail

# ─────────────────────────────────────────────
# Time Tracker — Build, Sign & Notarize Script
# ─────────────────────────────────────────────

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$PROJECT_DIR/TimeTracker.xcodeproj"
SCHEME="TimeTracker"
ARCHIVE_PATH="$PROJECT_DIR/build/TimeTracker.xcarchive"
EXPORT_PATH="$PROJECT_DIR/build/export"
EXPORT_OPTIONS="$PROJECT_DIR/ExportOptions.plist"
DMG_PATH="$PROJECT_DIR/build/TimeTracker.dmg"

# Notarytool keychain profile name
# Store credentials first: xcrun notarytool store-credentials "TimeTracker" --apple-id "YOUR_EMAIL" --team-id "Z4RUHZ2C3K"
NOTARY_PROFILE="TimeTracker"

echo ""
echo "═══════════════════════════════════════"
echo "  Step 1: Clean build directory"
echo "═══════════════════════════════════════"
rm -rf "$PROJECT_DIR/build"
mkdir -p "$PROJECT_DIR/build"
echo "  Done."

echo ""
echo "═══════════════════════════════════════"
echo "  Step 2: Archive (Release)"
echo "═══════════════════════════════════════"
xcodebuild archive \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration Release \
    -archivePath "$ARCHIVE_PATH" \
    2>&1 | while IFS= read -r line; do
        case "$line" in
            *error:*|*warning:*|*ARCHIVE*|*"Archive Succeeded"*|*BUILD*)
                echo "  $line" ;;
        esac
    done

if [ ! -d "$ARCHIVE_PATH" ]; then
    echo "  ERROR: Archive not found at $ARCHIVE_PATH"
    exit 1
fi
echo "  Archive created."

echo ""
echo "═══════════════════════════════════════"
echo "  Step 3: Export (Developer ID signed)"
echo "═══════════════════════════════════════"
xcodebuild -exportArchive \
    -archivePath "$ARCHIVE_PATH" \
    -exportPath "$EXPORT_PATH" \
    -exportOptionsPlist "$EXPORT_OPTIONS" \
    2>&1 | while IFS= read -r line; do
        case "$line" in
            *error:*|*warning:*|*Export*|*Signing*)
                echo "  $line" ;;
        esac
    done

if [ ! -d "$EXPORT_PATH/TimeTracker.app" ]; then
    echo "  ERROR: Exported app not found."
    exit 1
fi
echo "  Exported app."

echo ""
echo "═══════════════════════════════════════"
echo "  Step 4: Verify code signing"
echo "═══════════════════════════════════════"
codesign --verify --deep --strict --verbose=2 "$EXPORT_PATH/TimeTracker.app" 2>&1 | tail -3
echo ""
spctl --assess --type execute --verbose "$EXPORT_PATH/TimeTracker.app" 2>&1 || echo "  (spctl check will pass after notarization)"

echo ""
echo "═══════════════════════════════════════"
echo "  Step 5: Create DMG"
echo "═══════════════════════════════════════"
hdiutil create -volname "Time Tracker" \
    -srcfolder "$EXPORT_PATH/TimeTracker.app" \
    -ov -format UDZO \
    "$DMG_PATH" 2>&1 | tail -2

echo "  DMG created: $DMG_PATH"

echo ""
echo "═══════════════════════════════════════"
echo "  Step 6: Sign DMG"
echo "═══════════════════════════════════════"
codesign --force --sign "Developer ID Application: StoreConnect Pty Ltd (Z4RUHZ2C3K)" "$DMG_PATH"
echo "  DMG signed."

echo ""
echo "═══════════════════════════════════════"
echo "  Step 7: Notarize DMG"
echo "═══════════════════════════════════════"
echo "  Submitting to Apple..."
xcrun notarytool submit "$DMG_PATH" \
    --keychain-profile "$NOTARY_PROFILE" \
    --wait

echo ""
echo "═══════════════════════════════════════"
echo "  Step 8: Staple ticket"
echo "═══════════════════════════════════════"
xcrun stapler staple "$DMG_PATH"

echo ""
echo "═══════════════════════════════════════"
echo "  DONE"
echo "═══════════════════════════════════════"
echo ""
echo "  Distributable: $DMG_PATH"
echo "  No Gatekeeper warnings on install."
echo ""
