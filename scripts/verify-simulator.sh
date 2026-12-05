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
UDID="$(/usr/bin/awk '
  /^-- / { w = (tolower($0) ~ /watchos/ && tolower($0) !~ /unavailable/); next }
  !NF { next }
  w && /\(Booted\)/ && match($0, /\([0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\)/) { print substr($0, RSTART + 1, RLENGTH - 2); exit }
' <<< "$SIM_DEVICES")" || fail SETUP "could not parse simctl device list"

if [[ -z "$UDID" ]]; then
  echo "No booted watchOS simulator; picking one (preferring $FALLBACK_DEVICE)" >&2
  UDID="$(/usr/bin/awk -v name="$FALLBACK_DEVICE" '
    /^-- / { w = (tolower($0) ~ /watchos/ && tolower($0) !~ /unavailable/); next }
    !NF { next }
    !w { next }
    {
      u = ""
      if (match($0, /\([0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\)/)) u = substr($0, RSTART + 1, RLENGTH - 2)
      if (u == "") next
      if (index($0, name)) { print u; got = 1; exit }
      if (first == "") first = u
    }
    END { if (!got && first != "") print first }
  ' <<< "$SIM_DEVICES")" || fail SETUP "could not parse simctl device list"
  [[ -n "$UDID" ]] || fail SETUP "no available watchOS simulator found (preferred: '$FALLBACK_DEVICE')"
  xcrun simctl boot "$UDID" || fail SETUP "simctl boot $UDID failed"
  xcrun simctl bootstatus "$UDID" -b || fail SETUP "simctl bootstatus $UDID failed"
fi
echo "Using simulator $UDID"

if ! xcodebuild -project "$ROOT/WristCoach.xcodeproj" -scheme "$SCHEME" \
    -destination "id=$UDID" -derivedDataPath "$DATA_DIR" clean build \
    > "$BUILD_LOG" 2>&1; then
  TAIL_RC=0
  TAIL_OUT="$(tail -20 "$BUILD_LOG" 2>&1)" || TAIL_RC=$?
  if [[ "$TAIL_RC" -ne 0 ]]; then
    echo "verify-simulator: tail of $BUILD_LOG failed (rc=$TAIL_RC): $TAIL_OUT" >&2
  else
    printf '%s\n' "$TAIL_OUT" >&2
  fi
  fail BUILD "xcodebuild clean build failed"
fi
pass BUILD "xcodebuild clean build succeeded"

APP="$(/usr/bin/find "$DATA_DIR/Build/Products" -maxdepth 3 -name '*.app' -type d -print -quit)" \
  || fail SETUP "search for built app bundle under $DATA_DIR/Build/Products failed"
[[ -n "$APP" ]] || fail SETUP "built app bundle not found under $DATA_DIR/Build/Products"

TERM_RC=0
TERM_OUT="$(xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>&1)" || TERM_RC=$?
TERM_BAD="$(printf '%s\n' "$TERM_OUT" | /usr/bin/awk -v bid="$BUNDLE_ID" '
  !NF { next }
  {
    esc = bid; gsub(/[.]/, "[.]", esc)
    if ($0 ~ /^(An error was encountered processing the command|Underlying error) \(domain=(NSPOSIXErrorDomain|com\.apple\.CoreSimulator\.SimError), code=3\):([[:space:]]+found nothing to terminate)?$/) next
    if ($0 ~ "^Simulator device failed to terminate " esc "[.]$") next
    if ($0 ~ "^[[:space:]]+The request to terminate \"" esc "\" failed[.] found nothing to terminate$") next
    if ($0 ~ /^[[:space:]]*found nothing to terminate$/) next
    print; exit
  }')"
TERM_BENIGN=0
if [[ "$TERM_RC" -eq 3 ]] && [[ "$TERM_OUT" == *"found nothing to terminate"* ]] && [[ -z "$TERM_BAD" ]]; then
  TERM_BENIGN=1
fi
if [[ "$TERM_RC" -ne 0 ]] && [[ "$TERM_BENIGN" -ne 1 ]]; then
  fail INSTALL "simctl terminate $BUNDLE_ID failed (rc=$TERM_RC): $TERM_OUT"
fi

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
  || fail LOG-CLEAN "could not read CFBundleExecutable from $(basename "$APP")/Info.plist"
[[ -n "$PROC" ]] || fail LOG-CLEAN "CFBundleExecutable is empty in $(basename "$APP")/Info.plist"

LOG_OUT="$(xcrun simctl spawn "$UDID" log show --style compact \
  --predicate "process == \"$PROC\"" --last 5m)" \
  || fail LOG-CLEAN "log show for process '$PROC' failed"
[[ -n "$LOG_OUT" ]] || fail LOG-CLEAN "log show returned no lines for process '$PROC'; cannot verify log cleanliness"

LOG_BAD_RE='(^|[[:space:]])(error|fault)(:|[[:space:]]|$)|[0-9] (er|fl) |sigabrt|sigsegv|sigbus|sigill|exc_bad_access|exc_crash|watchdog|fatal error'
BAD_COUNT="$(printf '%s\n' "$LOG_OUT" | /usr/bin/awk -v re="$LOG_BAD_RE" \
  'tolower($0) ~ re { n++; if (n <= 10) print > "/dev/stderr" } END { print n + 0 }')" \
  || fail LOG-CLEAN "could not scan app log for process '$PROC'"
if [[ "$BAD_COUNT" -ne 0 ]]; then
  fail LOG-CLEAN "$BAD_COUNT error/fault/crash line(s) in app log"
fi
LOG_TOTAL="$(printf '%s\n' "$LOG_OUT" | /usr/bin/wc -l | /usr/bin/tr -d ' ')" \
  || fail LOG-CLEAN "could not count app log lines for process '$PROC'"
pass LOG-CLEAN "0 error/fault/crash lines in $LOG_TOTAL log lines"
