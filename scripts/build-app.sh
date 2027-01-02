#!/usr/bin/env bash
set -euo pipefail

MODE="debug"
if [[ "${1:-}" == "--release" ]]; then
  MODE="release"
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CORE_DIR="$(cd "$REPO_DIR/../chaka-core" && pwd)"
APP_DIR="$REPO_DIR/build/Chaka.app"
CONTENTS="$APP_DIR/Contents"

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
BUNDLE_ID="${CHAKA_BUNDLE_ID:-xyz.asumi.chaka}"
SIGN_IDENTITY="${APPLE_SIGN_IDENTITY:-}"
ARCH="${CHAKA_ARCH:-$(uname -m)}"
case "$ARCH" in
  arm64)  GO_ARCH="arm64" ;;
  x86_64) GO_ARCH="amd64" ;;
  *) echo "Unsupported macOS arch: $ARCH" >&2; exit 1 ;;
esac

echo "==> Building chaka-daemon (mihomo v1.19.36 + with_gvisor, $MODE, darwin/$GO_ARCH)..."
mkdir -p "$CORE_DIR/bin"
if [[ "$MODE" == "release" ]]; then
  (cd "$CORE_DIR" && CGO_ENABLED=0 GOOS=darwin GOARCH="$GO_ARCH" go build -tags with_gvisor -trimpath -ldflags "-s -w" -o bin/chaka-daemon ./cmd/chaka-daemon)
else
  (cd "$CORE_DIR" && CGO_ENABLED=0 GOOS=darwin GOARCH="$GO_ARCH" go build -tags with_gvisor -trimpath -o bin/chaka-daemon ./cmd/chaka-daemon)
fi

echo "==> Building ChakaMacOS and ChakaServiceHelper ($MODE, $ARCH)..."
if [[ "$MODE" == "release" ]]; then
  (cd "$REPO_DIR" && swift build -c release --arch "$ARCH")
  BIN_DIR="$(cd "$REPO_DIR" && swift build -c release --arch "$ARCH" --show-bin-path)"
else
  (cd "$REPO_DIR" && swift build --arch "$ARCH")
  BIN_DIR="$(cd "$REPO_DIR" && swift build --arch "$ARCH" --show-bin-path)"
fi

echo "==> Assembling $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources" "$CONTENTS/Library/LaunchDaemons"

cp "$BIN_DIR/ChakaMacOS" "$CONTENTS/MacOS/ChakaMacOS"
cp "$BIN_DIR/ChakaServiceHelper" "$CONTENTS/MacOS/ChakaServiceHelper"
cp "$CORE_DIR/bin/chaka-daemon" "$CONTENTS/MacOS/chaka-daemon"
chmod +x "$CONTENTS/MacOS/ChakaMacOS" "$CONTENTS/MacOS/ChakaServiceHelper" "$CONTENTS/MacOS/chaka-daemon"

cp "$REPO_DIR/Assets/Chaka.icns" "$CONTENTS/Resources/Chaka.icns"
if [[ -d "$BIN_DIR/ChakaMacOS_ChakaMacOS.bundle" ]]; then
  cp -R "$BIN_DIR/ChakaMacOS_ChakaMacOS.bundle" "$CONTENTS/Resources/"
fi

# Ship tray icons directly in Contents/Resources so TrayIconLoader resolves
# them via Bundle.main regardless of the SwiftPM accessor or bundle layout.
cp "$REPO_DIR/Sources/ChakaMacOS/Resources"/tray-*.png "$CONTENTS/Resources/"
for icon in tray-off@2x.png tray-proxy@2x.png tray-proxy_tailnet@2x.png; do
  if [[ ! -f "$CONTENTS/Resources/$icon" ]]; then
    echo "Missing required tray icon in bundle: $CONTENTS/Resources/$icon" >&2
    exit 1
  fi
done

HELPER_PLIST_PATH="$CONTENTS/Library/LaunchDaemons/${BUNDLE_ID}.kernel.plist"
cat > "$HELPER_PLIST_PATH" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${BUNDLE_ID}.kernel</string>
    <key>BundleProgram</key>
    <string>Contents/MacOS/chaka-daemon</string>
    <key>ProgramArguments</key>
    <array>
        <string>chaka-daemon</string>
        <string>--kernel-helper</string>
        <string>--socket</string>
        <string>/var/run/chaka-kernel.sock</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardOutPath</key>
    <string>/var/log/chaka-kernel-helper.log</string>
    <key>StandardErrorPath</key>
    <string>/var/log/chaka-kernel-helper.log</string>
</dict>
</plist>
PLIST
plutil -lint "$HELPER_PLIST_PATH" >/dev/null

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Chaka</string>
    <key>CFBundleDisplayName</key>
    <string>Chaka</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleExecutable</key>
    <string>ChakaMacOS</string>
    <key>CFBundleIconFile</key>
    <string>Chaka</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hans</string>
        <string>zh-Hant</string>
    </array>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>${BUNDLE_ID}.auth</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>chaka</string>
                <string>asumi</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "==> Signing $APP_DIR inside-out with Developer ID + Hardened Runtime..."
  codesign --force --options runtime --timestamp --identifier "${BUNDLE_ID}.daemon" --sign "$SIGN_IDENTITY" "$CONTENTS/MacOS/chaka-daemon"
  codesign --force --options runtime --timestamp --identifier "${BUNDLE_ID}.service-helper" --sign "$SIGN_IDENTITY" "$CONTENTS/MacOS/ChakaServiceHelper"
  codesign --force --options runtime --timestamp --identifier "${BUNDLE_ID}" --sign "$SIGN_IDENTITY" "$APP_DIR"
  codesign --verify --deep --strict --verbose=2 "$APP_DIR"
else
  echo "==> Ad-hoc signing $APP_DIR..."
  codesign --force --deep --sign - "$APP_DIR"
fi

HOST_ARCH="$(uname -m)"
if [[ "${CHAKA_SKIP_SMOKE_TEST:-0}" == "1" ]]; then
  echo "==> Skipping live startup smoke test (CHAKA_SKIP_SMOKE_TEST=1)"
elif [[ "$HOST_ARCH" != "$ARCH" ]]; then
  echo "==> Skipping live startup smoke test (cross-compiling $ARCH on $HOST_ARCH host)"
else
  echo "==> Smoke test: ChakaServiceHelper --self-test..."
  HELPER_OUT="$("$CONTENTS/MacOS/ChakaServiceHelper" --self-test)"
  echo "$HELPER_OUT"
  if [[ "$HELPER_OUT" != *"CHAKA_HELPER_RESULT:OK"* ]]; then
    echo "Smoke test FAILED: ChakaServiceHelper --self-test did not report OK" >&2
    exit 1
  fi

  # Startup smoke test: launches with --smoke-test so it exercises AppKit/SwiftUI
  # and TrayIconLoader inside the signed .app without touching any running daemon
  # or LaunchAgent, then exits cleanly via _exit(0).
  echo "==> Smoke test: launching $APP_DIR with --smoke-test..."
  SMOKE_LOG="$(mktemp "${TMPDIR:-/tmp}/chaka-smoke.XXXXXX.log")"
  SMOKE_PID=""
  cleanup_smoke() {
    if [[ -n "$SMOKE_PID" ]] && kill -0 "$SMOKE_PID" 2>/dev/null; then
      kill -9 "$SMOKE_PID" 2>/dev/null || true
    fi
    rm -f "$SMOKE_LOG"
  }
  trap cleanup_smoke EXIT

  "$APP_DIR/Contents/MacOS/ChakaMacOS" --smoke-test > "$SMOKE_LOG" 2>&1 &
  SMOKE_PID=$!

  EXITED=0
  for _ in $(seq 1 30); do
    if ! kill -0 "$SMOKE_PID" 2>/dev/null; then
      EXITED=1
      break
    fi
    sleep 0.5
  done

  if [[ "$EXITED" -eq 0 ]]; then
    echo "Smoke test FAILED: app binary did not exit within 15s" >&2
    cat "$SMOKE_LOG" >&2
    exit 1
  fi

  set +e
  wait "$SMOKE_PID"
  SMOKE_RC=$?
  set -e
  SMOKE_PID=""

  if [[ "$SMOKE_RC" -ne 0 ]]; then
    echo "Smoke test FAILED (exit code ${SMOKE_RC}):" >&2
    cat "$SMOKE_LOG" >&2
    exit 1
  fi

  cat "$SMOKE_LOG"
  cleanup_smoke
  trap - EXIT
  echo "==> Smoke test passed ($ARCH)"
fi

echo "==> Built $APP_DIR ($VERSION build $BUILD_NUMBER)"
