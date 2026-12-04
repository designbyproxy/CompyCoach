#!/bin/bash
# Builds a Release copy of CompyCoach and packages it as a drag-to-install disk image.
#
#   scripts/package.sh        (run from anywhere)
#
# Output: build/CompyCoach.dmg. The name never changes, so the GitHub link
# releases/latest/download/CompyCoach.dmg always serves the newest release.
#
# With a "Developer ID Application" certificate in the keychain, the app and
# disk image are signed with it, notarized and stapled, so they open without a
# Gatekeeper warning. Notarization reads its login from a keychain profile,
# saved once with:
#
#   xcrun notarytool store-credentials CompyCoach-notary
#
# (NOTARY_PROFILE=name picks a different profile.)
#
# Without that certificate the app is ad-hoc signed and not notarized: on first
# launch people go to System Settings → Privacy & Security → Open Anyway.

set -euo pipefail
cd "$(dirname "$0")/.."

BUILD=build/package
ARCHIVE=$BUILD/CompyCoach.xcarchive
EXPORT=$BUILD/export
DMG=build/CompyCoach.dmg

# Kept outside $BUILD so it survives the clean below.
DMGBUILD_VENV=build/dmgbuild-venv
DMGBUILD_VERSION=1.6.5  # dmg/build.py's workaround is tested against this

NOTARY_PROFILE=${NOTARY_PROFILE:-CompyCoach-notary}

# First Developer ID identity in the keychain, e.g.
#   Developer ID Application: Some Name (ABCDE12345)
IDENTITY=$(security find-identity -v -p codesigning |
    sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p' | head -1)

# With an older CompyCoach image still open, the new one mounts as
# "CompyCoach 1" while it's built and its background link points there.
if [ -d /Volumes/CompyCoach ]; then
    echo "Eject the CompyCoach disk image in Finder first, then run this again." >&2
    exit 1
fi

rm -rf "$BUILD" "$DMG"
mkdir -p "$BUILD"

if [ -n "$IDENTITY" ]; then
    TEAM=$(sed -n 's/.*(\([A-Z0-9]*\))$/\1/p' <<<"$IDENTITY")
    echo "Archiving Release build, signed as $IDENTITY…"
    xcodebuild -scheme CompyCoach -configuration Release \
        -archivePath "$ARCHIVE" -derivedDataPath "$BUILD/derived" archive -quiet \
        CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM" \
        ENABLE_HARDENED_RUNTIME=YES CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
        OTHER_CODE_SIGN_FLAGS=--timestamp
    APP=$ARCHIVE/Products/Applications/CompyCoach.app
else
    echo "No Developer ID certificate found: making an ad-hoc signed build."
    echo "Archiving Release build…"
    xcodebuild -scheme CompyCoach -configuration Release \
        -archivePath "$ARCHIVE" -derivedDataPath "$BUILD/derived" archive -quiet

    echo "Exporting app…"
    xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
        -exportOptionsPlist ExportOptions.plist -quiet
    APP=$EXPORT/CompyCoach.app
fi

codesign --verify --deep --strict "$APP"

echo "Making disk image…"
# dmgbuild writes the window layout in dmg/settings.py (background, icon spots)
# straight into the image, without scripting Finder; dmg/build.py runs it.
# It lives in its own virtualenv under build/, set up on first run.
if ! "$DMGBUILD_VENV/bin/python" -c "import dmgbuild" 2>/dev/null; then
    echo "Installing dmgbuild into $DMGBUILD_VENV…"
    python3 -m venv "$DMGBUILD_VENV"
    "$DMGBUILD_VENV/bin/pip" install -q "dmgbuild==$DMGBUILD_VERSION"
fi
"$DMGBUILD_VENV/bin/python" dmg/build.py -s dmg/settings.py -D app="$APP" CompyCoach "$DMG" >/dev/null

if [ -n "$IDENTITY" ]; then
    codesign --sign "$IDENTITY" --timestamp "$DMG"

    echo "Notarizing (usually a few minutes)…"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"

    # Gatekeeper's own verdict, as a downloader's Mac would give it.
    spctl --assess --type open --context context:primary-signature -v "$DMG"
fi

PLIST=$APP/Contents/Info.plist
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$PLIST")
MIN_OS=$(/usr/libexec/PlistBuddy -c "Print LSMinimumSystemVersion" "$PLIST")
ARCHS=$(lipo -archs "$APP/Contents/MacOS/CompyCoach")
echo
echo "Packaged CompyCoach $VERSION → $DMG ($(du -h "$DMG" | cut -f1 | xargs))"
echo "  Runs on macOS $MIN_OS or later · $ARCHS"
[ -n "$IDENTITY" ] && echo "  Signed by $IDENTITY, notarized and stapled" ||
    echo "  Ad-hoc signed, not notarized"
