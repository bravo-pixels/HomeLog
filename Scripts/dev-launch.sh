#!/usr/bin/env bash
# Runs the HomeLogCore tests, then — only if they all pass — regenerates the
# Xcode project, runs the app tests, and builds the Debug app ("HomeLog Dev")
# into .build/DerivedData, then — only if all of that succeeds — quits any
# running HomeLog Dev and opens the new build.
# Any failure stops here and leaves the running app alone.
#
# Must run outside Claude Code's sandbox: the sandbox blocks `open`, Apple
# Events, xcodebuild's package resolution, and SwiftPM's writes to the
# per-user temp folder.
#
# The real /Applications/HomeLog.app has the same process name ("HomeLog"),
# so nothing here matches by name: quitting targets the Dev bundle ID, and
# the fallback matches this build's full executable path only.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID="com.bravopixels.homelog.debug"
APP="$PWD/.build/DerivedData/Build/Products/Debug/HomeLog.app"
EXE="$APP/Contents/MacOS/HomeLog"
# pgrep/pkill -f take a regex: escape the path so its dots (and anything
# else special) match literally, anchored to the start of the command line.
EXE_PATTERN="^$(printf '%s' "$EXE" | sed 's/[][\.*^$+?(){}|]/\\&/g')"

echo "==> swift test"
if ! swift test; then
    echo "error: tests failed — not building; running HomeLog Dev (if any) left untouched" >&2
    exit 1
fi

# The .xcodeproj is gitignored and generated from App/project.yml, so
# regenerate it every time rather than build from a stale one.
echo "==> xcodegen generate"
if ! (cd App && xcodegen generate --quiet); then
    echo "error: xcodegen generate failed — running HomeLog Dev (if any) left untouched" >&2
    exit 1
fi

# App tests (HomeLogTests). The test host is this Debug app, but under
# XCTest it doesn't open the bookmarked database, so the dev copy is safe.
echo "==> xcodebuild test (Debug)"
if ! xcodebuild \
    -project App/HomeLog.xcodeproj \
    -scheme HomeLog \
    -configuration Debug \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath .build/DerivedData \
    -clonedSourcePackagesDirPath .build/SourcePackages \
    -quiet \
    test; then
    echo "error: app tests failed — running HomeLog Dev (if any) left untouched" >&2
    exit 1
fi

echo "==> xcodebuild (Debug)"
if ! xcodebuild \
    -project App/HomeLog.xcodeproj \
    -scheme HomeLog \
    -configuration Debug \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath .build/DerivedData \
    -clonedSourcePackagesDirPath .build/SourcePackages \
    -quiet \
    build; then
    echo "error: build failed — running HomeLog Dev (if any) left untouched" >&2
    exit 1
fi

actual_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
if [ "$actual_id" != "$BUNDLE_ID" ]; then
    echo "error: $APP has bundle ID $actual_id, expected $BUNDLE_ID — refusing to launch" >&2
    exit 1
fi

dev_is_running() {
    [ -n "$(lsappinfo find bundleid="$BUNDLE_ID")" ] || pgrep -f "$EXE_PATTERN" >/dev/null
}

if dev_is_running; then
    echo "==> Quitting HomeLog Dev"
    # `is running` never launches the app; `quit` lets it release its lock.
    osascript -e "if application id \"$BUNDLE_ID\" is running then tell application id \"$BUNDLE_ID\" to quit" || true
    for _ in {1..20}; do
        dev_is_running || break
        sleep 0.25
    done
    if pgrep -f "$EXE_PATTERN" >/dev/null; then
        echo "    still running after 5s; sending SIGTERM to this build's path only"
        pkill -TERM -f "$EXE_PATTERN" || true
        sleep 1
    fi
    if dev_is_running; then
        echo "error: HomeLog Dev is still running — quit it manually" >&2
        exit 1
    fi
fi

echo "==> Opening $APP"
open "$APP"
