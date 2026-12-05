#!/usr/bin/env bash
# Per-build flow gate (issue #7): run scripts/verify-simulator.sh, then every
# active flow in the manifest on the booted watchOS simulator.
#
# Usage:
#   scripts/flow-harness.sh               # artifacts in build/flow-results
#   scripts/flow-harness.sh --flows FILE  # alternate flow manifest
#   scripts/flow-harness.sh --out DIR     # alternate artifact directory
#
# Manifest format (scripts/flows.list), one flow per line:
#   name|screen|status|reason
# screen is the WRISTCOACH_V5_SCREEN value (empty = plain app launch),
# status is active or pending, reason is required for pending.
# Any active flow failure exits non-zero; pending flows are skipped.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE_ID="com.gstack.wristcoach"
FLOWS_FILE="$ROOT/scripts/flows.list"
OUT_DIR="$ROOT/build/flow-results"
FLOW_WAIT=10

while [[ $# -gt 0 ]]; do
  case "$1" in
    --flows) [[ $# -ge 2 ]] || { echo "usage: $0 [--flows FILE] [--out DIR]" >&2; exit 2; }; FLOWS_FILE="$2"; shift 2 ;;
    --out) [[ $# -ge 2 ]] || { echo "usage: $0 [--flows FILE] [--out DIR]" >&2; exit 2; }; OUT_DIR="$2"; shift 2 ;;
    *) echo "usage: $0 [--flows FILE] [--out DIR]" >&2; exit 2 ;;
  esac
done

fail_config() {
  echo "CONFIG ERROR: $1" >&2
  exit 1
}

[[ -r "$FLOWS_FILE" ]] || fail_config "flow manifest not readable: $FLOWS_FILE"

FLOW_NAMES=()
FLOW_SCREENS=()
FLOW_STATUSES=()
FLOW_REASONS=()

lineno=0
while IFS= read -r line || [[ -n "$line" ]]; do
  lineno=$((lineno + 1))
  [[ -z "$line" || "$line" == \#* ]] && continue
  if [[ ! "$line" =~ ^([a-z0-9][a-z0-9-]*)\|([A-Za-z0-9_-]*)\|(active|pending)\|(.*)$ ]]; then
    fail_config "$FLOWS_FILE:$lineno: expected name|screen|status|reason, got: $line"
  fi
  name="${BASH_REMATCH[1]}"
  screen="${BASH_REMATCH[2]}"
  status="${BASH_REMATCH[3]}"
  reason="${BASH_REMATCH[4]}"
  for existing in ${FLOW_NAMES[@]+"${FLOW_NAMES[@]}"}; do
    [[ "$existing" == "$name" ]] && fail_config "$FLOWS_FILE:$lineno: duplicate flow '$name'"
  done
  if [[ "$status" == pending && -z "$reason" ]]; then
    fail_config "$FLOWS_FILE:$lineno: pending flow '$name' needs a reason"
  fi
  FLOW_NAMES+=("$name")
  FLOW_SCREENS+=("$screen")
  FLOW_STATUSES+=("$status")
  FLOW_REASONS+=("$reason")
done < "$FLOWS_FILE"

[[ ${#FLOW_NAMES[@]} -gt 0 ]] || fail_config "no flows in $FLOWS_FILE"

ACTIVE_COUNT=0
for status in "${FLOW_STATUSES[@]}"; do
  [[ "$status" == active ]] && ACTIVE_COUNT=$((ACTIVE_COUNT + 1))
done
[[ $ACTIVE_COUNT -gt 0 ]] || fail_config "no active flows in $FLOWS_FILE"

mkdir -p "$OUT_DIR"
BASE_LOG="$OUT_DIR/verify-simulator.log"

echo "== base verification: scripts/verify-simulator.sh =="
if ! bash "$ROOT/scripts/verify-simulator.sh" > "$BASE_LOG" 2>&1; then
  tail -30 "$BASE_LOG" >&2
  echo "FAIL BASE: verify-simulator.sh failed (full log: $BASE_LOG)" >&2
  exit 1
fi
cat "$BASE_LOG"

UDID="$(/usr/bin/awk '/^Using simulator / { print $3; exit }' "$BASE_LOG")"
if [[ ! "$UDID" =~ ^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}$ ]]; then
  echo "FAIL BASE: could not read a simulator UDID from $BASE_LOG" >&2
  exit 1
fi

app_running() {
  local out
  out="$(xcrun simctl spawn "$UDID" launchctl list)" || return 2
  /usr/bin/grep -qF "$BUNDLE_ID" <<< "$out"
}

run_flow() {
  local name="$1" screen="$2"
  local term_rc=0 rc=0
  # A terminate failure is tolerated because the app_running check below fails
  # the flow if the old instance survived, and launch fails if install broke.
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || term_rc=$?
  rc=0; app_running || rc=$?
  case $rc in
    2) echo "FAIL $name: launchctl list failed before launch" >&2; return 1 ;;
    0) echo "FAIL $name: app still running after terminate (terminate rc=$term_rc)" >&2; return 1 ;;
  esac
  if [[ -n "$screen" ]]; then
    SIMCTL_CHILD_WRISTCOACH_V5_SCREEN="$screen" \
      xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 \
      || { echo "FAIL $name: launch with WRISTCOACH_V5_SCREEN=$screen failed" >&2; return 1; }
  else
    xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 \
      || { echo "FAIL $name: plain simctl launch failed" >&2; return 1; }
  fi
  sleep "$FLOW_WAIT"
  rc=0; app_running || rc=$?
  case $rc in
    2) echo "FAIL $name: launchctl list failed after launch" >&2; return 1 ;;
    1) echo "FAIL $name: app not running ${FLOW_WAIT}s after launch (screen '${screen:-none}')" >&2; return 1 ;;
  esac
  local shot="$OUT_DIR/$name.png" shot_out
  shot_out="$(xcrun simctl io "$UDID" screenshot "$shot" 2>&1)" \
    || { echo "FAIL $name: screenshot failed: $shot_out" >&2; return 1; }
  [[ -s "$shot" ]] || { echo "FAIL $name: empty screenshot file $shot" >&2; return 1; }
}

PASSED=0
FAILED=0
PENDING=0
for i in "${!FLOW_NAMES[@]}"; do
  name="${FLOW_NAMES[$i]}"
  if [[ "${FLOW_STATUSES[$i]}" == pending ]]; then
    echo "PENDING $name: ${FLOW_REASONS[$i]}"
    PENDING=$((PENDING + 1))
    continue
  fi
  if run_flow "$name" "${FLOW_SCREENS[$i]}"; then
    echo "PASS $name"
    PASSED=$((PASSED + 1))
  else
    FAILED=$((FAILED + 1))
  fi
done

echo "flow harness: $PASSED passed, $PENDING pending, $FAILED failed (artifacts: $OUT_DIR)"
[[ $FAILED -eq 0 ]]
