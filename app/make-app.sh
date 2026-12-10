#!/bin/bash
# Build MacroPad Studio and assemble a double-clickable .app bundle.
set -euo pipefail

cd "$(dirname "$0")"
APP_NAME="MacroPad Studio"
# One place for the version: `APP_VERSION=1.2.3 ./make-app.sh` overrides it.
VERSION="${APP_VERSION:-0.1.0}"
BUNDLE="dist/${APP_NAME}.app"

swift build -c release

# Icon: regenerate only when missing, so ordinary builds stay fast.
ICON="tools/AppIcon.icns"
if [ ! -f "$ICON" ]; then
    echo "generating app icon…"
    swift tools/make-icon.swift tools/AppIcon.iconset
    iconutil -c icns tools/AppIcon.iconset -o "$ICON"
fi

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources" "$BUNDLE/Contents/Frameworks"
cp "$ICON" "$BUNDLE/Contents/Resources/AppIcon.icns"
cp ".build/release/MacroPadStudio" "$BUNDLE/Contents/MacOS/MacroPadStudio"

# Embed libusb so the app does not depend on a Homebrew install at runtime.
LIBUSB_SRC="$(otool -L "$BUNDLE/Contents/MacOS/MacroPadStudio" | awk '/libusb/{print $1; exit}')"
if [ -n "${LIBUSB_SRC}" ] && [ -f "${LIBUSB_SRC}" ]; then
    LIBUSB_NAME="$(basename "$LIBUSB_SRC")"
    cp "$LIBUSB_SRC" "$BUNDLE/Contents/Frameworks/$LIBUSB_NAME"
    install_name_tool -change "$LIBUSB_SRC" \
        "@executable_path/../Frameworks/$LIBUSB_NAME" \
        "$BUNDLE/Contents/MacOS/MacroPadStudio"
else
    echo "warning: libusb dylib not found, app will rely on the Homebrew path"
fi

cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>MacroPad Studio</string>
    <key>CFBundleDisplayName</key>     <string>MacroPad Studio</string>
    <key>CFBundleIdentifier</key>      <string>local.macropad.studio</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>CFBundleExecutable</key>      <string>MacroPadStudio</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleShortVersionString</key> <string>0.1.0</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>LSMinimumSystemVersion</key>  <string>15.0</string>
    <key>NSHighResolutionCapable</key> <true/>
    <key>NSPrincipalClass</key>        <string>NSApplication</string>
    <key>LSApplicationCategoryType</key> <string>public.app-category.utilities</string>
</dict>
</plist>
PLIST

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" \
    "$BUNDLE/Contents/Info.plist" >/dev/null

# Signature. TCC binds Input Monitoring to the designated requirement: an ad-hoc
# signature is keyed on the cdhash, which changes every build, so grants die on every
# rebuild. A stable local identity ("MacroPad Local", see README.md) makes the
# requirement identifier + certificate instead, and grants survive.
IDENTITY="${MACROPAD_SIGN_IDENTITY:-MacroPad Local}"
sign() {
    codesign --force --timestamp=none --sign "$1" "$2" >/dev/null 2>&1
}

# Nested code first, the bundle last: --deep is deprecated and sloppy.
for nested in "$BUNDLE"/Contents/Frameworks/*.dylib; do
    [ -e "$nested" ] || continue
    sign "$IDENTITY" "$nested" || echo "warning: could not sign $nested"
done

if security find-identity -v -p codesigning 2>/dev/null | grep -qF "\"$IDENTITY\""; then
    sign "$IDENTITY" "$BUNDLE" || echo "warning: signing with $IDENTITY failed"
    echo "signed with: $IDENTITY"
else
    # Ad-hoc at least keeps macOS from treating the binary as damaged, but grants will
    # not survive the next build.
    codesign --force --sign - "$BUNDLE" >/dev/null 2>&1 || echo "warning: ad-hoc signing failed"
    echo "signed with: ad-hoc (create \"$IDENTITY\" to keep TCC grants)"
fi

echo "built: $(pwd)/$BUNDLE"

# ./make-app.sh --install also puts the bundle in /Applications, where the file dialog
# behind the "+" button already points, and where macOS expects an app to live.
if [ "${1:-}" = "--install" ]; then
    DEST="/Applications/${APP_NAME}.app"
    rm -rf "$DEST"
    ditto "$BUNDLE" "$DEST"
    echo "installed: $DEST"
fi
