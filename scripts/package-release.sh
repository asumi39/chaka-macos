#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$REPO_DIR/build/Chaka.app"
DIST_DIR="$REPO_DIR/dist"

# Load local signing overrides without overwriting explicitly exported env vars.
if [[ -f "$REPO_DIR/.env.signing.local" ]]; then
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line#"${line%%[![:space:]]*}"}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    key="${line%%=*}"
    val="${line#*=}"
    key="${key%"${key##*[![:space:]]}"}"
    val="${val#"${val%%[![:space:]]*}"}"
    val="${val%"${val##*[![:space:]]}"}"
    if [[ "$val" =~ ^\"(.*)\"$ ]]; then
      val="${BASH_REMATCH[1]}"
    elif [[ "$val" =~ ^\'(.*)\'$ ]]; then
      val="${BASH_REMATCH[1]}"
    fi
    if [[ "$key" =~ ^[A-Z_][A-Z0-9_]*$ ]] && [[ -z "${!key+x}" ]]; then
      export "$key=$val"
    fi
  done < "$REPO_DIR/.env.signing.local"
fi

VERSION="${CHAKA_VERSION:-0.1.4}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-5}"
ARCH="${CHAKA_ARCH:-$(uname -m)}"
SIGN_IDENTITY="${APPLE_SIGN_IDENTITY:-}"

DMG_NAME="Chaka-${VERSION}-macos-${ARCH}.dmg"
ZIP_NAME="Chaka-${VERSION}-macos-${ARCH}.zip"
DMG_PATH="$DIST_DIR/$DMG_NAME"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"

has_notary_creds() {
  if [[ -n "${APPLE_API_KEY_PATH:-}" && -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER_ID:-}" ]]; then
    return 0
  fi
  if [[ -n "${APPLE_NOTARY_PROFILE:-}" ]]; then
    return 0
  fi
  return 1
}

submit_notary() {
  local target_file="$1"
  local auth_args=()
  if [[ -n "${APPLE_API_KEY_PATH:-}" && -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER_ID:-}" ]]; then
    auth_args=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")
  else
    auth_args=(--keychain-profile "$APPLE_NOTARY_PROFILE")
  fi

  local out_json
  out_json="$(mktemp "${TMPDIR:-/tmp}/chaka-notary.XXXXXX.json")"
  echo "==> Submitting $(basename "$target_file") for Apple notarization..."
  set +e
  xcrun notarytool submit "$target_file" "${auth_args[@]}" --wait --output-format json > "$out_json"
  local rc=$?
  set -e

  local status submission_id
  status="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("status",""))' "$out_json" 2>/dev/null || true)"
  submission_id="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("id",""))' "$out_json" 2>/dev/null || true)"
  cat "$out_json"
  rm -f "$out_json"

  if [[ "$rc" -ne 0 || "$status" != "Accepted" ]]; then
    echo "Notarization failed for $(basename "$target_file") (rc=$rc, status=${status:-unknown})" >&2
    if [[ -n "$submission_id" ]]; then
      echo "==> Fetching notarization log for ${submission_id}..." >&2
      xcrun notarytool log "$submission_id" "${auth_args[@]}" >&2 || true
    fi
    exit 1
  fi
}

CHAKA_VERSION="$VERSION" CHAKA_BUILD_NUMBER="$BUILD_NUMBER" CHAKA_ARCH="$ARCH" "$SCRIPT_DIR/build-app.sh" --release

mkdir -p "$DIST_DIR"
rm -f "$DIST_DIR/Chaka-${VERSION}-macos-${ARCH}."* "$DIST_DIR/SHA256SUMS.txt" "$DIST_DIR/build-meta.env"

SIGNED="false"
NOTARIZED="false"
if [[ -n "$SIGN_IDENTITY" ]]; then
  SIGNED="true"
fi

if [[ -n "$SIGN_IDENTITY" && "${CHAKA_SKIP_NOTARIZATION:-0}" != "1" ]] && has_notary_creds; then
  TMP_APP_ZIP="$(mktemp "${TMPDIR:-/tmp}/chaka-notary-app.XXXXXX.zip")"
  trap 'rm -f "$TMP_APP_ZIP"' EXIT
  echo "==> Creating temporary zip for app notarization..."
  ditto -c -k --keepParent "$APP_DIR" "$TMP_APP_ZIP"
  submit_notary "$TMP_APP_ZIP"
  rm -f "$TMP_APP_ZIP"

  echo "==> Stapling notarization ticket to $APP_DIR..."
  xcrun stapler staple "$APP_DIR"
  xcrun stapler validate "$APP_DIR"
  NOTARIZED="true"
fi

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

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "==> Signing $DMG_PATH..."
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"
fi

if [[ "$NOTARIZED" == "true" ]]; then
  submit_notary "$DMG_PATH"
  echo "==> Stapling notarization ticket to $DMG_PATH..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
  echo "==> Verifying Gatekeeper assessment..."
  spctl --assess --type execute --verbose=4 "$APP_DIR"
  spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
fi

echo "==> Generating SHA256SUMS.txt..."
(cd "$DIST_DIR" && shasum -a 256 "$DMG_NAME" "$ZIP_NAME" > SHA256SUMS.txt)

cat > "$DIST_DIR/build-meta.env" <<META
SIGNED=${SIGNED}
NOTARIZED=${NOTARIZED}
META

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

echo "==> Packaged release artifacts in $DIST_DIR (signed=${SIGNED}, notarized=${NOTARIZED}):"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt" "$DIST_DIR/chaka-update.json" "$DIST_DIR/build-meta.env"
