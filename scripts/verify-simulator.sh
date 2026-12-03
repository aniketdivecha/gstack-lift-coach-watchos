#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="WristCoach"
BUNDLE_ID="com.gstack.wristcoach"
FALLBACK_DEVICE="Apple Watch Series 12 (46mm)"
LAUNCH_WAIT=20

DATA_DIR="$(mktemp -d)"
BUILD_LOG="$DATA_DIR/build.log"
trap 'rm -rf "$DATA_DIR"' EXIT

fail() {
  echo "FAIL $1: $2" >&2
  echo "First failing stage: $1" >&2
  exit 1
}

pass() {
  echo "PASS $1: $2"
}

UDID="$(xcrun simctl list devices | awk '
  /^-- / { w = ($0 ~ /watchOS/) }
  w && /\(Booted\)/ { u = $(NF-1); gsub(/[()]/, "", u); print u; exit }
')"

if [[ -z "$UDID" ]]; then
  echo "No booted watchOS simulator; booting $FALLBACK_DEVICE"
  UDID="$(xcrun simctl list devices | awk -v name="$FALLBACK_DEVICE" '
    index($0, name) { u = $(NF-1); gsub(/[()]/, "", u); print u; exit }
  ')"
  [[ -n "$UDID" ]] || fail BUILD "watchOS simulator '$FALLBACK_DEVICE' not found"
  xcrun simctl boot "$UDID"
  xcrun simctl bootstatus "$UDID" -b
fi
echo "Using simulator $UDID"

if ! xcodebuild -project "$ROOT/WristCoach.xcodeproj" -scheme "$SCHEME" \
    -destination "id=$UDID" -derivedDataPath "$DATA_DIR" clean build \
    > "$BUILD_LOG" 2>&1; then
  tail -20 "$BUILD_LOG" >&2
  fail BUILD "xcodebuild clean build failed"
fi
pass BUILD "xcodebuild clean build succeeded"

APP="$(/usr/bin/find "$DATA_DIR/Build/Products" -maxdepth 3 -name '*.app' -type d | head -n 1)"
[[ -n "$APP" ]] || fail BUILD "built app bundle not found under $DATA_DIR/Build/Products"

# terminate fails only when the app is not running; install below catches real breakage.
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true

if ! xcrun simctl install "$UDID" "$APP"; then
  fail INSTALL "simctl install $(basename "$APP") failed"
fi
pass INSTALL "installed $(basename "$APP")"

if ! xcrun simctl launch "$UDID" "$BUNDLE_ID"; then
  fail LAUNCH "simctl launch $BUNDLE_ID failed"
fi
pass LAUNCH "$BUNDLE_ID launched"

sleep "$LAUNCH_WAIT"

LAUNCHCTL_OUT="$(xcrun simctl spawn "$UDID" launchctl list)" \
  || fail ALIVE "launchctl list failed"
if ! /usr/bin/grep -q "$BUNDLE_ID" <<< "$LAUNCHCTL_OUT"; then
  fail ALIVE "$BUNDLE_ID not running after ${LAUNCH_WAIT}s"
fi
pass ALIVE "process alive after ${LAUNCH_WAIT}s"

PROC="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"
LOG_OUT="$(xcrun simctl spawn "$UDID" log show --style compact \
  --predicate "process == \"$PROC\"" --last 5m 2>/dev/null)" \
  || fail LOG-CLEAN "log show for process '$PROC' failed"
BAD="$(printf '%s\n' "$LOG_OUT" | /usr/bin/grep -icE 'error|exception|crash' || true)"
if [[ "$BAD" -ne 0 ]]; then
  printf '%s\n' "$LOG_OUT" | /usr/bin/grep -iE 'error|exception|crash' | head -10 >&2
  fail LOG-CLEAN "$BAD error/exception/crash line(s) in app log"
fi
LOG_TOTAL="$(printf '%s\n' "$LOG_OUT" | wc -l | tr -d ' ')"
pass LOG-CLEAN "0 error/exception/crash lines in $LOG_TOTAL log lines"

exit 0
