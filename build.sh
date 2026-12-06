#!/bin/bash
# Builds Nabız.
#
#   ./build.sh              build/Nabiz.app (universal: Apple silicon + Intel)
#   ./build.sh install      … and copy it to /Applications (the one place it lives), then open it
#   ./build.sh dmg          … and package build/Nabiz-<version>.dmg
#
# Signing: ad-hoc by default (runs on this Mac). For a release others can open without warnings, set
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   NOTARY_PROFILE="nabiz"   # created once with: xcrun notarytool store-credentials nabiz
# and run ./build.sh dmg — the app and the DMG are signed with the hardened runtime and notarized.
#
# On your own Mac, put that line in build.local (not in git) and every build is signed the same way:
#   SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
# macOS ties Screen Recording and Accessibility permissions to the signature, so a build signed differently
# (or ad-hoc) looks like another app and the permission has to be turned off and on again.
set -euo pipefail
cd "$(dirname "$0")"

if [[ -z "${SIGN_IDENTITY:-}" && -f build.local ]]; then
    # shellcheck source=/dev/null
    source build.local
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
APP="build/Nabiz.app"
IDENTITY="${SIGN_IDENTITY:--}"

# Universal when both slices build; on a toolchain without the Intel SDK, the native slice alone.
if swift build -c release --product Nabiz --arch arm64 --arch x86_64 >/dev/null 2>&1; then
    BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Nabiz"
else
    swift build -c release --product Nabiz
    BIN="$(swift build -c release --show-bin-path)/Nabiz"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Nabiz"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# The Services menu item's name in Turkish (Finder → right-click → Services).
cp -R Resources/tr.lproj "$APP/Contents/Resources/tr.lproj"

if [[ "$IDENTITY" == "-" ]]; then
    # Ad-hoc: required to be just this bundle ID, so the permissions given to one build carry over to the next.
    codesign --force --sign - -r='designated => identifier "app.nabiz.menubar"' "$APP" >/dev/null
else
    codesign --force --options runtime --timestamp --entitlements Nabiz.entitlements --sign "$IDENTITY" "$APP"
fi
echo "Built $APP $VERSION ($(lipo -archs "$APP/Contents/MacOS/Nabiz"))"

case "${1:-}" in
install)
    # One copy only: the updater and Homebrew put Nabız in /Applications, so an older one in ~/Applications goes.
    pkill -x Nabiz 2>/dev/null || true
    sleep 1
    rm -rf "$HOME/Applications/Nabiz.app" /Applications/Nabiz.app
    cp -R "$APP" /Applications/Nabiz.app
    open /Applications/Nabiz.app
    echo "Installed to /Applications/Nabiz.app"
    ;;
dmg)
    DMG="build/Nabiz-$VERSION.dmg"
    STAGE="build/dmg"
    rm -rf "$STAGE" "$DMG"
    mkdir -p "$STAGE"
    cp -R "$APP" "$STAGE/"
    ln -s /Applications "$STAGE/Applications"
    hdiutil create -volname "Nabız $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
    rm -rf "$STAGE"
    if [[ "$IDENTITY" != "-" ]]; then
        codesign --force --timestamp --sign "$IDENTITY" "$DMG"
        if [[ -n "${NOTARY_PROFILE:-}" ]]; then
            xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
            xcrun stapler staple "$DMG"
        fi
    fi
    echo "Packaged $DMG"
    ;;
esac
