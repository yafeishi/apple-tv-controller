#!/usr/bin/env bash
set -euo pipefail

# Build a self-contained macOS menu bar app.

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT_DIR"

APP_NAME="Apple TV Controller"
DIST_DIR="$ROOT_DIR/dist"
APP_DIR="$DIST_DIR/${APP_NAME}.app"
BUILD_DIR="$ROOT_DIR/build"
VENV_DIR="${ATV_BUILD_VENV:-$ROOT_DIR/.venv-build}"
PYTHON_BIN="${PYTHON_BIN:-python3}"
MACOSX_DEPLOYMENT_TARGET="${MACOSX_DEPLOYMENT_TARGET:-13.0}"

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "The menu bar app can only be built on macOS." >&2
    exit 1
fi

if ! command -v swiftc >/dev/null 2>&1; then
    echo "swiftc is required. Install Xcode or the Command Line Tools." >&2
    exit 1
fi

if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    "$PYTHON_BIN" -m venv "$VENV_DIR"
fi

"$VENV_DIR/bin/pip" install -q -r requirements.txt "pyinstaller>=6.0"

rm -rf "$BUILD_DIR/pyinstaller" "$BUILD_DIR/swift" "$APP_DIR"
mkdir -p "$BUILD_DIR/pyinstaller" "$BUILD_DIR/swift" "$DIST_DIR"

"$VENV_DIR/bin/pyinstaller" \
    --noconfirm \
    --clean \
    --distpath "$BUILD_DIR/pyinstaller/dist" \
    --workpath "$BUILD_DIR/pyinstaller/work" \
    macos/atv-backend.spec

ARCH="$(uname -m)"
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
swiftc -O -parse-as-library \
    -target "${ARCH}-apple-macosx${MACOSX_DEPLOYMENT_TARGET}" \
    -sdk "$SDK_PATH" \
    -framework AppKit \
    -framework SwiftUI \
    -framework ServiceManagement \
    -o "$BUILD_DIR/swift/ATVController" \
    macos/Sources/*.swift

ICON_PNG="$BUILD_DIR/swift/AppIcon-1024.png"
ICONSET="$BUILD_DIR/swift/AppIcon.iconset"
swiftc -O -sdk "$SDK_PATH" -framework AppKit -o "$BUILD_DIR/swift/generate-icon" macos/generate-icon.swift
"$BUILD_DIR/swift/generate-icon" "$ICON_PNG"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$ICON_PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$ICON_PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD_DIR/swift/AppIcon.icns"

mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/backend"
cp macos/Info.plist "$APP_DIR/Contents/Info.plist"
cp "$BUILD_DIR/swift/ATVController" "$APP_DIR/Contents/MacOS/ATVController"
cp "$BUILD_DIR/swift/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
cp -R "$BUILD_DIR/pyinstaller/dist/atv-backend/." "$APP_DIR/Contents/Resources/backend/"
chmod +x "$APP_DIR/Contents/MacOS/ATVController" "$APP_DIR/Contents/Resources/backend/atv-backend"

# Ad-hoc sign so the bundled Python runtime and menu bar app can launch locally.
codesign --force --deep --sign - "$APP_DIR"

echo "Built: $APP_DIR"
echo "Launch with: open \"$APP_DIR\""
