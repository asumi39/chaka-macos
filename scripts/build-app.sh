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

VERSION="${CHAKA_VERSION:-0.1.3}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-4}"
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
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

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
    <string>xyz.asumi.chaka</string>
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
            <string>xyz.asumi.chaka.auth</string>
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

echo "==> Ad-hoc signing $APP_DIR..."
codesign --force --deep --sign - "$APP_DIR"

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
