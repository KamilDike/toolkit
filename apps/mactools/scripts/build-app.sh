#!/bin/zsh
set -euo pipefail

ROOT_DIR="${0:A:h:h}"
export CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.build/clang-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$ROOT_DIR/.build/swiftpm-cache"
PRODUCT_NAME="$(swift package --package-path "$ROOT_DIR" --disable-sandbox describe --type json | plutil -extract name raw -o - -)"
MINIMUM_SYSTEM_VERSION="$(swift package --package-path "$ROOT_DIR" --disable-sandbox describe --type json | plutil -extract platforms.0.version raw -o - -)"
APP_DIR="$ROOT_DIR/.build/$PRODUCT_NAME.app"
INFO_PLIST="$APP_DIR/Contents/Info.plist"
BUNDLE_IDENTIFIER="com.local.$PRODUCT_NAME"
MARKETING_VERSION="0.1.0"
BUILD_VERSION="1"

MACTOOLS_SIGN_IDENTITY="${MACTOOLS_SIGN_IDENTITY:-}"
if [[ -z "$MACTOOLS_SIGN_IDENTITY" ]]; then
    MACTOOLS_SIGN_IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ { print $2; exit }')"
fi
MACTOOLS_SIGN_IDENTITY="${MACTOOLS_SIGN_IDENTITY:--}"

swift build -c release --disable-sandbox --package-path "$ROOT_DIR"

rm -rf -- "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
cp "$ROOT_DIR/.build/release/$PRODUCT_NAME" "$APP_DIR/Contents/MacOS/$PRODUCT_NAME"
mkdir -p "$APP_DIR/Contents/Resources"
cp "$ROOT_DIR/Sources/$PRODUCT_NAME/Resources/restart-audio.applescript" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Sources/$PRODUCT_NAME/Resources/MenuBarIcon.pdf" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/"
cp "$ROOT_DIR/Resources/Info.template.plist" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string $PRODUCT_NAME" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $PRODUCT_NAME" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $BUNDLE_IDENTIFIER" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string $PRODUCT_NAME" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $MARKETING_VERSION" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $BUILD_VERSION" "$INFO_PLIST"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string $MINIMUM_SYSTEM_VERSION" "$INFO_PLIST"
xattr -cr "$APP_DIR"
codesign --force --deep --sign "$MACTOOLS_SIGN_IDENTITY" "$APP_DIR"

print "$APP_DIR"
