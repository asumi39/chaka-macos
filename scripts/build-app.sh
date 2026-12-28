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

VERSION="${CHAKA_VERSION:-0.2.0}"
BUILD_NUMBER="${CHAKA_BUILD_NUMBER:-2}"
UPDATE_FEED_URL="${CHAKA_UPDATE_FEED_URL:-}"

echo "==> Building chaka-daemon (mihomo v1.19.36 + with_gvisor, $MODE)..."
mkdir -p "$CORE_DIR/bin"
if [[ "$MODE" == "release" ]]; then
  (cd "$CORE_DIR" && CGO_ENABLED=0 go build -tags with_gvisor -trimpath -ldflags "-s -w" -o bin/chaka-daemon ./cmd/chaka-daemon)
else
  (cd "$CORE_DIR" && CGO_ENABLED=0 go build -tags with_gvisor -trimpath -o bin/chaka-daemon ./cmd/chaka-daemon)
fi

echo "==> Building ChakaMacOS ($MODE)..."
if [[ "$MODE" == "release" ]]; then
  (cd "$REPO_DIR" && swift build -c release)
  BIN_DIR="$REPO_DIR/.build/release"
else
  (cd "$REPO_DIR" && swift build)
  BIN_DIR="$REPO_DIR/.build/debug"
fi

echo "==> Assembling $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"

cp "$BIN_DIR/ChakaMacOS" "$CONTENTS/MacOS/ChakaMacOS"
cp "$CORE_DIR/bin/chaka-daemon" "$CONTENTS/MacOS/chaka-daemon"
chmod +x "$CONTENTS/MacOS/ChakaMacOS" "$CONTENTS/MacOS/chaka-daemon"

cp "$REPO_DIR/Assets/Chaka.icns" "$CONTENTS/Resources/Chaka.icns"
if [[ -d "$BIN_DIR/ChakaMacOS_ChakaMacOS.bundle" ]]; then
  cp -R "$BIN_DIR/ChakaMacOS_ChakaMacOS.bundle" "$CONTENTS/Resources/"
fi

UPDATE_FEED_PLIST=""
if [[ -n "$UPDATE_FEED_URL" ]]; then
  UPDATE_FEED_PLIST="    <key>ChakaUpdateFeedURL</key>
    <string>${UPDATE_FEED_URL}</string>"
fi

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
${UPDATE_FEED_PLIST}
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

echo "==> Built $APP_DIR ($VERSION build $BUILD_NUMBER)"
