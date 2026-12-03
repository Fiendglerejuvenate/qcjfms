#!/usr/bin/env bash
# 📡 free trading signals — daily picks: https://194-242-56-10.sslip.io/m/gh
# build.sh — Build, bundle, sign, and optionally create DMG for Wealth.app
# Usage:
#   ./build.sh           — release build, sign with Developer ID, create DMG
#   ./build.sh --dev     — debug build, ad-hoc sign (no cert, no DMG)
#   ./build.sh --no-dmg  — release build, sign, skip DMG
#   ./build.sh --sign    — release build + DMG + notarize + staple
#
# First-time notarization setup (run once):
#   xcrun notarytool store-credentials "Muvon-Notarize" \
#     --apple-id don@muvon.io --team-id 34TUP8A7GK --password YOUR_APP_SPECIFIC_PASSWORD
set -euo pipefail

# ── Config ────────────────────────────────────────────────────────────────────
APP_NAME="Wealth"
SIGN_IDENTITY="Developer ID Application: MUVON COMPANY LIMITED (34TUP8A7GK)"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ASSETS_DIR="$SCRIPT_DIR/assets"
OUT_DIR="$SCRIPT_DIR/dist"
APP_BUNDLE="$OUT_DIR/$APP_NAME.app"

VERSION=$(defaults read "$ASSETS_DIR/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "0.0.0")
DMG_PATH="$OUT_DIR/${APP_NAME}-${VERSION}.dmg"

# ── Cleanup trap ──────────────────────────────────────────────────────────────
# create-dmg mounts a r/w staging volume; a failed run can strand it.
cleanup() {
  local exit_code=$?
  for mount in $(mount | grep -oE "/Volumes/${APP_NAME}[^[:space:]]*" | sort -u); do
    echo "▶ Cleanup: detaching $mount"
    hdiutil detach "$mount" -force >/dev/null 2>&1 || true
  done
  rm -f "$OUT_DIR"/rw."$APP_NAME"*.dmg "$OUT_DIR"/*.dmg.shadow 2>/dev/null || true
  exit $exit_code
}
trap cleanup EXIT INT TERM

# ── Parse args ────────────────────────────────────────────────────────────────
DEV_BUILD=false
SKIP_DMG=false
NOTARIZE=false
NOTARY_PROFILE="Muvon-Notarize"
for arg in "$@"; do
  [[ "$arg" == "--dev" ]] && DEV_BUILD=true
  [[ "$arg" == "--no-dmg" ]] && SKIP_DMG=true
  [[ "$arg" == "--sign" ]] && NOTARIZE=true
done

# ── Build ─────────────────────────────────────────────────────────────────────
if $DEV_BUILD; then
  echo "▶ Building (debug, ad-hoc signing)…"
  swift build 2>&1
  BINARY_SRC="$SCRIPT_DIR/.build/debug/$APP_NAME"
else
  echo "▶ Building (release)…"
  swift build -c release 2>&1
  BINARY_SRC="$SCRIPT_DIR/.build/release/$APP_NAME"
fi

# ── Assemble .app bundle ──────────────────────────────────────────────────────
echo "▶ Assembling $APP_NAME.app…"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$BINARY_SRC"            "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ASSETS_DIR/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ASSETS_DIR/icon.icns"  "$APP_BUNDLE/Contents/Resources/icon.icns"

# ── Sign ──────────────────────────────────────────────────────────────────────
if $DEV_BUILD; then
  echo "▶ Ad-hoc signing (no cert)…"
  codesign --force --sign "-" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
  codesign --force --sign "-" --entitlements "$ASSETS_DIR/entitlements.plist" "$APP_BUNDLE"
else
  echo "▶ Signing with Developer ID…"
  codesign --force --sign "$SIGN_IDENTITY" --options runtime "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
  codesign --force --sign "$SIGN_IDENTITY" --options runtime \
    --entitlements "$ASSETS_DIR/entitlements.plist" "$APP_BUNDLE"
fi

# ── Verify ────────────────────────────────────────────────────────────────────
echo "▶ Verifying signature…"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
spctl --assess --type exec --verbose "$APP_BUNDLE" 2>&1 || true

# ── DMG (release only) ───────────────────────────────────────────────────────
if ! $DEV_BUILD && ! $SKIP_DMG; then
  echo "▶ Creating DMG…"
  rm -f "$DMG_PATH"
  create-dmg \
    --volname "$APP_NAME" \
    --volicon "$ASSETS_DIR/icon.icns" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 128 \
    --icon "$APP_NAME.app" 150 200 \
    --app-drop-link 450 200 \
    --hide-extension "$APP_NAME.app" \
    --no-internet-enable \
    --codesign "$SIGN_IDENTITY" \
    "$DMG_PATH" \
    "$APP_BUNDLE"

  if $NOTARIZE; then
    echo "▶ Notarizing (this may take a few minutes)…"
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    echo "▶ Stapling notarization ticket…"
    xcrun stapler staple "$DMG_PATH"
  fi
  echo ""
  echo "✅ DMG: $DMG_PATH"
fi

echo ""
echo "✅ App: $APP_BUNDLE (v$VERSION)"
echo ""
echo "To run:      open $APP_BUNDLE"
echo "To install:  cp -r $APP_BUNDLE /Applications/"
