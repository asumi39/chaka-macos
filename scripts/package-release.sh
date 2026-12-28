#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/build/Chaka.app"
DIST_DIR="$REPO_DIR/dist"

VERSION="${CHAKA_VERSION:-0.2.0}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-2}"
ARCH="$(uname -m)"

DMG_NAME="Chaka-${VERSION}-macos-${ARCH}.dmg"
ZIP_NAME="Chaka-${VERSION}-macos-${ARCH}.zip"
DMG_PATH="$DIST_DIR/$DMG_NAME"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

CHAKA_VERSION="$VERSION" CHAKA_BUILD_NUMBER="$BUILD_NUMBER" "$SCRIPT_DIR/build-app.sh" --release

mkdir -p "$DIST_DIR"
rm -f "$DIST_DIR/Chaka-${VERSION}-macos-${ARCH}."* "$DIST_DIR/SHA256SUMS.txt"

echo "==> Creating $ZIP_PATH..."
ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

echo "==> Creating $DMG_PATH..."
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/chaka-dmg.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT
cp -R "$APP_DIR" "$STAGE_DIR/Chaka.app"
ln -s /Applications "$STAGE_DIR/Applications"

hdiutil create \
  -volname "Chaka ${VERSION}" \
  -srcfolder "$STAGE_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

echo "==> Generating SHA256SUMS.txt..."
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo "==> Packaged release artifacts in $DIST_DIR:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt"
