#!/usr/bin/env bash
# Installs a Release build of the committed code to /Applications/HomeLog.app.
# Manual only (not a hook, not CI). Run it yourself, outside Claude Code's
# sandbox:  ! Scripts/install-to-applications.sh
#
# Order, stopping at the first failure — nothing in /Applications is touched
# until the tree is clean, the project regenerates without drift, tests pass,
# and the Release build has the real bundle ID:
#   clean tree → xcodegen (no drift) → swift test → Release build → bundle ID
#   check → quit the real app by bundle ID → copy in, then swap → print commit.
#
# HomeLog Dev shares the process name "HomeLog", so nothing here matches by
# name: the running app is found and quit by exact bundle ID only.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.bravopixels.homelog"
DEST="/Applications/HomeLog.app"
NEW="/Applications/.HomeLog.app.new"
OLD="/Applications/.HomeLog.app.old"
BUILT="$PWD/.build/ReleaseDerivedData/Build/Products/Release/HomeLog.app"

fail() {
    echo "error: $*" >&2
    exit 1
}

bundle_id_of() {
    /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist"
}

app_is_running() {
    [ -n "$(lsappinfo find bundleid="$BUNDLE_ID")" ]
}

# A leftover .old means an earlier swap didn't finish — it may be the only
# good copy, so leave it for a human to sort out.
if [ -e "$OLD" ]; then
    fail "$OLD exists from an earlier install that didn't finish. It may be the only good copy — check it and $DEST by hand, then remove it and rerun."
fi

echo "==> Checking for a clean working tree"
if [ -n "$(git status --porcelain)" ]; then
    git status --short >&2
    fail "working tree isn't clean — commit or stash first, so only committed code gets installed"
fi
COMMIT=$(git rev-parse --short HEAD)
SUBJECT=$(git log -1 --format=%s)

# The .xcodeproj is gitignored, so regenerate it from the committed
# project.yml. If that rewrites a tracked file (Info.plist, entitlements),
# the committed files have drifted from project.yml.
echo "==> xcodegen generate"
(cd App && xcodegen generate --quiet) || fail "xcodegen generate failed"
if [ -n "$(git status --porcelain)" ]; then
    git status --short >&2
    fail "xcodegen changed tracked files — they've drifted from project.yml. Review the changes above; nothing was built or installed."
fi

echo "==> swift test"
swift test || fail "tests failed — nothing built or installed"

echo "==> xcodebuild (Release)"
xcodebuild \
    -project App/HomeLog.xcodeproj \
    -scheme HomeLog \
    -configuration Release \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath .build/ReleaseDerivedData \
    -clonedSourcePackagesDirPath .build/SourcePackages \
    -quiet \
    build || fail "Release build failed — nothing installed"

[ -d "$BUILT" ] || fail "build succeeded but $BUILT is missing"
actual_id=$(bundle_id_of "$BUILT")
[ "$actual_id" = "$BUNDLE_ID" ] || fail "$BUILT has bundle ID $actual_id, expected $BUNDLE_ID — refusing to install"

if app_is_running; then
    echo "==> Quitting HomeLog"
    # `is running` never launches the app; `quit` lets it release its lock.
    osascript -e "if application id \"$BUNDLE_ID\" is running then tell application id \"$BUNDLE_ID\" to quit" || true
    for _ in {1..40}; do
        app_is_running || break
        sleep 0.25
    done
    if app_is_running; then
        fail "HomeLog is still running after 10s (unsaved changes or a dialog?) — quit it manually and rerun. Nothing installed."
    fi
fi

echo "==> Installing to $DEST"
# Only a partial copy from a failed run can be here (a finished run renames
# it into place), so it's safe to clear.
rm -rf "$NEW"
ditto "$BUILT" "$NEW" || { rm -rf "$NEW"; fail "copy into /Applications failed — $DEST left untouched"; }
[ "$(bundle_id_of "$NEW")" = "$BUNDLE_ID" ] || { rm -rf "$NEW"; fail "copied app has the wrong bundle ID — $DEST left untouched"; }

# Both renames stay on the same volume, so each is atomic.
if [ -e "$DEST" ]; then
    mv "$DEST" "$OLD" || { rm -rf "$NEW"; fail "couldn't move the current app aside — $DEST left untouched"; }
fi
if ! mv "$NEW" "$DEST"; then
    if [ -e "$OLD" ]; then
        mv "$OLD" "$DEST" || fail "swap failed AND restoring the old app failed — the previous app is at $OLD, the new build at $NEW"
    fi
    fail "couldn't move the new build into place — previous app restored at $DEST"
fi
rm -rf "$OLD"

echo "==> Installed $COMMIT ($SUBJECT) to $DEST"
echo "    Launch with: open $DEST"
