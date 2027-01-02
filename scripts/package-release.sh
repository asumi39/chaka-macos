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

VERSION="${CHAKA_VERSION:-0.2.0}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-6}"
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

  local submit_json wait_json timeout_val
  timeout_val="${CHAKA_NOTARY_TIMEOUT:-20m}"
  submit_json="$(mktemp "${TMPDIR:-/tmp}/chaka-notary-submit.XXXXXX.json")"
  wait_json="$(mktemp "${TMPDIR:-/tmp}/chaka-notary-wait.XXXXXX.json")"
  echo "==> Submitting $(basename "$target_file") to Apple Notary Service..."
  set +e
  xcrun notarytool submit "$target_file" "${auth_args[@]}" --output-format json > "$submit_json"
  local submit_rc=$?
  set -e

  local submission_id
  submission_id="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("id",""))' "$submit_json" 2>/dev/null || true)"
  cat "$submit_json"
  rm -f "$submit_json"
  if [[ "$submit_rc" -ne 0 || -z "$submission_id" ]]; then
    rm -f "$wait_json"
    echo "Failed to submit $(basename "$target_file") for notarization (rc=$submit_rc)" >&2
    exit 1
  fi
  echo "==> Submitted $(basename "$target_file") to Apple Notary Service (submission_id=${submission_id})"

  echo "==> Waiting for notarization ${submission_id} (timeout=${timeout_val})..."
  set +e
  xcrun notarytool wait "$submission_id" "${auth_args[@]}" --timeout "$timeout_val" --output-format json > "$wait_json"
  local wait_rc=$?
  set -e

  local status
  status="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("status",""))' "$wait_json" 2>/dev/null || true)"
  cat "$wait_json"
  rm -f "$wait_json"

  if [[ "$wait_rc" -eq 0 && "$status" == "Accepted" ]]; then
    return 0
  fi

  if [[ "$status" == "In Progress" || -z "$status" ]]; then
    echo "Notarization still in progress for submission_id=${submission_id} (rc=$wait_rc, status=${status:-timeout}). Apple may hold a new Developer ID team's first submission for additional review; check status with notarytool history/info before resubmitting." >&2
    exit 1
  fi

  echo "Notarization failed for $(basename "$target_file") (submission_id=${submission_id}, rc=$wait_rc, status=${status})" >&2
  echo "==> Fetching notarization log for ${submission_id}..." >&2
  xcrun notarytool log "$submission_id" "${auth_args[@]}" >&2 || true
  exit 1
}

CHAKA_VERSION="$VERSION" CHAKA_BUILD_NUMBER="$BUILD_NUMBER" CHAKA_ARCH="$ARCH" "$SCRIPT_DIR/build-app.sh" --release

mkdir -p "$DIST_DIR"
rm -f "$DIST_DIR/Chaka-${VERSION}-macos-${ARCH}."* "$DIST_DIR/SHA256SUMS.txt" "$DIST_DIR/build-meta.env"

SIGNED="false"
NOTARIZED="false"
if [[ -n "$SIGN_IDENTITY" ]]; then
  SIGNED="true"
fi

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

if [[ -n "$SIGN_IDENTITY" && "${CHAKA_SKIP_NOTARIZATION:-0}" != "1" ]] && has_notary_creds; then
  submit_notary "$DMG_PATH"
  echo "==> Stapling notarization tickets to DMG and app bundle..."
  xcrun stapler staple "$DMG_PATH"
  xcrun stapler validate "$DMG_PATH"
  xcrun stapler staple "$APP_DIR"
  xcrun stapler validate "$APP_DIR"
  echo "==> Verifying Gatekeeper assessment..."
  spctl --assess --type execute --verbose=4 "$APP_DIR"
  spctl --assess --type open --context context:primary-signature --verbose=4 "$DMG_PATH"
  NOTARIZED="true"
fi

echo "==> Creating $ZIP_PATH..."
ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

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
