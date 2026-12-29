#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/build/Chaka.app"
DIST_DIR="$REPO_DIR/dist"

VERSION="${CHAKA_VERSION:-0.1.1}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-2}"
ARCH="${CHAKA_ARCH:-$(uname -m)}"

DMG_NAME="Chaka-${VERSION}-macos-${ARCH}.dmg"
ZIP_NAME="Chaka-${VERSION}-macos-${ARCH}.zip"
DMG_PATH="$DIST_DIR/$DMG_NAME"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

CHAKA_VERSION="$VERSION" CHAKA_BUILD_NUMBER="$BUILD_NUMBER" CHAKA_ARCH="$ARCH" "$SCRIPT_DIR/build-app.sh" --release

mkdir -p "$DIST_DIR"
rm -f "$DIST_DIR/Chaka-${VERSION}-macos-${ARCH}."* "$DIST_DIR/SHA256SUMS.txt"

echo "==> Creating $ZIP_PATH..."
ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

echo "==> Creating $DMG_PATH..."
STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/chaka-dmg.XXXXXX")"
trap 'rm -rf "$STAGE_DIR"' EXIT
cp -R "$APP_DIR" "$STAGE_DIR/Chaka.app"
ln -s /Applications "$STAGE_DIR/Applications"

for attempt in 1 2 3; do
  if hdiutil create \
    -volname "Chaka ${VERSION}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"; then
    break
  fi
  if [[ "$attempt" -eq 3 ]]; then
    echo "hdiutil create failed after 3 attempts" >&2
    exit 1
  fi
  echo "hdiutil create failed (attempt ${attempt}), retrying in 3s..."
  rm -f "$DMG_PATH"
  sleep 3
done

echo "==> Generating SHA256SUMS.txt..."
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

echo "==> Generating chaka-update.json template..."
DMG_SHA256="$(shasum -a 256 "$DMG_PATH" | awk '{print $1}')"
RELEASE_BASE_URL="${CHAKA_RELEASE_BASE_URL:-}"
RELEASE_BASE_URL="${RELEASE_BASE_URL%/}"
DMG_DOWNLOAD_URL=""
NOTES_URL=""
if [[ -n "$RELEASE_BASE_URL" ]]; then
  DMG_DOWNLOAD_URL="${RELEASE_BASE_URL}/${DMG_NAME}"
  NOTES_URL="${RELEASE_BASE_URL}"
fi
PUBLISHED_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
cat > "$DIST_DIR/chaka-update.json" <<JSON
{
  "schema_version": 1,
  "latest_version": "${VERSION}",
  "min_version": "",
  "published_at": "${PUBLISHED_AT}",
  "notes_url": "${NOTES_URL}",
  "platforms": {
    "darwin-${ARCH}": {
      "download_url": "${DMG_DOWNLOAD_URL}",
      "sha256": "${DMG_SHA256}"
    }
  }
}
JSON

echo "==> Packaged release artifacts in $DIST_DIR:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt" "$DIST_DIR/chaka-update.json"
