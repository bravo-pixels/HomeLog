#!/usr/bin/env bash
# Builds a Release archive signed with a Developer ID and the hardened
# runtime, has Apple notarize it, staples the ticket, and leaves a zip ready
# to hand out in .build/notarize/.
#
# Needs a Developer ID Application certificate in your keychain, and a
# notarytool keychain profile, saved once with:
#   xcrun notarytool store-credentials homelog-notary
#
# Usage:  HOMELOG_TEAM_ID=<your team ID> Scripts/notarize.sh
# Optional: HOMELOG_NOTARY_PROFILE (default: homelog-notary)
#
# The team ID comes from the environment so it never has to be committed.
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM_ID="${HOMELOG_TEAM_ID:?set HOMELOG_TEAM_ID to your Apple Developer Team ID}"
PROFILE="${HOMELOG_NOTARY_PROFILE:-homelog-notary}"
OUT=".build/notarize"
ARCHIVE="$OUT/HomeLog.xcarchive"
APP="$ARCHIVE/Products/Applications/HomeLog.app"

fail() {
    echo "error: $*" >&2
    exit 1
}

# Only committed code gets signed and shipped.
if [ -n "$(git status --porcelain)" ]; then
    git status --short >&2
    fail "working tree isn't clean — commit or stash first"
fi

rm -rf "$OUT"
mkdir -p "$OUT"

echo "==> xcodegen generate"
(cd App && xcodegen generate --quiet) || fail "xcodegen generate failed"

echo "==> swift test"
swift test || fail "tests failed — nothing built"

echo "==> xcodebuild archive (Release, Developer ID, hardened runtime)"
xcodebuild \
    -project App/HomeLog.xcodeproj \
    -scheme HomeLog \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -derivedDataPath .build/NotarizeDerivedData \
    -clonedSourcePackagesDirPath .build/SourcePackages \
    -archivePath "$ARCHIVE" \
    -quiet \
    archive \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY="Developer ID Application" \
    DEVELOPMENT_TEAM="$TEAM_ID" \
    ENABLE_HARDENED_RUNTIME=YES \
    OTHER_CODE_SIGN_FLAGS="--timestamp" \
    || fail "archive failed"

[ -d "$APP" ] || fail "archive succeeded but $APP is missing"

echo "==> Checking the signature"
codesign --verify --deep --strict --verbose=2 "$APP" || fail "signature doesn't verify"
# Captured first: piping straight into `grep -q` lets it exit early, which
# fails the pipeline under pipefail even when the flag is there.
signature=$(codesign -dv "$APP" 2>&1)
[[ "$signature" == *"flags="*"(runtime)"* ]] || fail "hardened runtime isn't on"

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
ZIP="$OUT/HomeLog-$VERSION.zip"

echo "==> Submitting to Apple (this can take a few minutes)"
ditto -c -k --keepParent "$APP" "$OUT/submit.zip"
xcrun notarytool submit "$OUT/submit.zip" --keychain-profile "$PROFILE" --wait \
    | tee "$OUT/notarytool.log"
grep -q 'status: Accepted' "$OUT/notarytool.log" \
    || fail "notarization wasn't accepted — run: xcrun notarytool log <submission id> --keychain-profile $PROFILE"

echo "==> Stapling and zipping"
xcrun stapler staple "$APP" || fail "stapling failed"
spctl -a -vv -t exec "$APP" || fail "Gatekeeper rejects the stapled app"
ditto -c -k --keepParent "$APP" "$ZIP"
rm -f "$OUT/submit.zip"

echo "==> Done: $ZIP"
