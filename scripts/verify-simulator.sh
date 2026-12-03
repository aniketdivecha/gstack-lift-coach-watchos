#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCHEME="WristCoach"
BUNDLE_ID="com.gstack.wristcoach"
FALLBACK_DEVICE="Apple Watch Series 12 (46mm)"
LAUNCH_WAIT=20

DATA_DIR="$(mktemp -d)"
BUILD_LOG="$DATA_DIR/build.log"
cleanup() {
  rc=$?
  if [[ $rc -eq 0 ]]; then
    rm -rf "$DATA_DIR"
  else
    echo "Diagnostics kept in $DATA_DIR (build log, derived data)" >&2
  fi
}
trap cleanup EXIT

fail() {
  echo "FAIL $1: $2" >&2
  echo "First failing stage: $1" >&2
  exit 1
}

pass() {
  echo "PASS $1: $2"
}

SIM_DEVICES="$(xcrun simctl list devices)" || fail SETUP "simctl list devices failed"

# Sections headed "-- Unavailable: watchOS ... --" hold devices that cannot boot.
UDID="$(awk '
  /^-- / { w = ($0 ~ /watchOS/ && $0 !~ /Unavailable/); next }
  w && /\(Booted\)/ { u = $(NF-1); gsub(/[()]/, "", u); print u; exit }
' <<< "$SIM_DEVICES")"

if [[ -z "$UDID" ]]; then
  echo "No booted watchOS simulator; picking one (preferring $FALLBACK_DEVICE)" >&2
  UDID="$(awk -v name="$FALLBACK_DEVICE" '
    /^-- / { w = ($0 ~ /watchOS/ && $0 !~ /Unavailable/); next }
    !w { next }
    {
      u = $(NF-1); gsub(/[()]/, "", u)
      if (index($0, name)) { print u; got = 1; exit }
      if (first == "") first = u
    }
    END { if (!got && first != "") print first }
  ' <<< "$SIM_DEVICES")"
  [[ -n "$UDID" ]] || fail BUILD "no available watchOS simulator found (preferred: '$FALLBACK_DEVICE')"
  xcrun simctl boot "$UDID" || fail SETUP "simctl boot $UDID failed"
  xcrun simctl bootstatus "$UDID" -b || fail SETUP "simctl bootstatus $UDID failed"
fi
echo "Using simulator $UDID"

if ! xcodebuild -project "$ROOT/WristCoach.xcodeproj" -scheme "$SCHEME" \
    -destination "id=$UDID" -derivedDataPath "$DATA_DIR" clean build \
    > "$BUILD_LOG" 2>&1; then
  tail -20 "$BUILD_LOG" >&2
  fail BUILD "xcodebuild clean build failed"
fi
pass BUILD "xcodebuild clean build succeeded"

APP="$(/usr/bin/find "$DATA_DIR/Build/Products" -maxdepth 3 -name '*.app' -type d -print -quit)" \
  || fail BUILD "search for built app bundle under $DATA_DIR/Build/Products failed"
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
if ! /usr/bin/grep -qF "$BUNDLE_ID" <<< "$LAUNCHCTL_OUT"; then
  fail ALIVE "$BUNDLE_ID not running after ${LAUNCH_WAIT}s"
fi
pass ALIVE "process alive after ${LAUNCH_WAIT}s"

PROC="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")" \
  || fail SETUP "could not read CFBundleExecutable from $(basename "$APP")/Info.plist"
[[ -n "$PROC" ]] || fail SETUP "CFBundleExecutable is empty in $(basename "$APP")/Info.plist"

LOG_OUT="$(xcrun simctl spawn "$UDID" log show --style compact \
  --predicate "process == \"$PROC\"" --last 5m 2>/dev/null)" \
  || fail LOG-CLEAN "log show for process '$PROC' failed"
[[ -n "$LOG_OUT" ]] || fail LOG-CLEAN "log show returned no lines for process '$PROC'; cannot verify log cleanliness"

# Level words (Error:/fault) or compact-style Er/Fl level codes, plus crash
# signatures; identifiers like ErrorCode, errorHandler, Error.swift do not match.
LOG_BAD_RE='(^|[[:space:]])([Ee]rror|[Ff]ault)(:|[[:space:]]|$)|[0-9] (Er|Fl) |SIGABRT|SIGSEGV|EXC_BAD_ACCESS|[Ww]atchdog|[Ff]atal [Ee]rror'
BAD_COUNT="$(printf '%s\n' "$LOG_OUT" | /usr/bin/awk -v re="$LOG_BAD_RE" '$0 ~ re { n++ } END { print n + 0 }')"
if [[ "$BAD_COUNT" -ne 0 ]]; then
  printf '%s\n' "$LOG_OUT" | /usr/bin/awk -v re="$LOG_BAD_RE" '$0 ~ re { print; if (++n >= 10) exit }' >&2
  fail LOG-CLEAN "$BAD_COUNT error/fault/crash line(s) in app log"
fi
LOG_TOTAL="$(printf '%s\n' "$LOG_OUT" | wc -l | tr -d ' ')"
pass LOG-CLEAN "0 error/fault/crash lines in $LOG_TOTAL log lines"
