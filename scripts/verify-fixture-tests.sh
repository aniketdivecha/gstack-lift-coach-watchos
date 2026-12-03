#!/bin/bash
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="${VERIFY_FIXTURE_SCRIPT:-$ROOT/scripts/verify-simulator.sh}"
FIXTURES="$ROOT/scripts/fixtures"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

UUID_OK=AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE
UUID_ALT=99999999-8888-7777-6666-555555555555
BENIGN='An error was encountered processing the command (domain=com.apple.CoreSimulator.SimError, code=3): found nothing to terminate'
BENIGN_MULTILINE='An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=3):
found nothing to terminate'
TAB=$'\t'
BENIGN_LIVE="$(printf '%s\n' \
  'An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=3):' \
  'Simulator device failed to terminate com.gstack.wristcoach.' \
  'found nothing to terminate' \
  'Underlying error (domain=NSPOSIXErrorDomain, code=3):' \
  "${TAB}The request to terminate \"com.gstack.wristcoach\" failed. found nothing to terminate" \
  "${TAB}found nothing to terminate")"

pass=0
fail=0

contains() {
  case "$1" in
    *"$2"*) return 0 ;;
  esac
  return 1
}

check() {
  local name="$1" want_rc="$2"; shift 2
  local env_args=() wants=() seen_sep=0 a
  for a in "$@"; do
    if [ "$a" = "--" ]; then seen_sep=1; continue; fi
    if [ "$seen_sep" -eq 0 ]; then env_args+=("$a"); else wants+=("$a"); fi
  done
  local out rc
  out="$(TMPDIR="$WORK/tmp" env "${env_args[@]}" PATH="$FIXTURES:$PATH" /bin/bash "$SCRIPT" 2>&1)"
  rc=$?
  if [ "$rc" -ne "$want_rc" ]; then
    fail=$((fail + 1))
    echo "FAIL $name: rc=$rc, want $want_rc" >&2
    printf '%s\n' "$out" >&2
    return
  fi
  local want
  for want in "${wants[@]}"; do
    if ! contains "$out" "$want"; then
      fail=$((fail + 1))
      echo "FAIL $name: missing expected output: $want" >&2
      printf '%s\n' "$out" >&2
      return
    fi
  done
  pass=$((pass + 1))
  echo "PASS $name"
}

mkdir -p "$WORK/tmp"

printf '== Devices ==\n-- iOS 18.2 --\n    iPhone 16 (%s) (Shutdown)\n-- watchOS 12.0 --\n    Apple Watch Series 12 (46mm) (%s) (Booted)\n' \
  "$UUID_ALT" "$UUID_OK" > "$WORK/devices-booted.txt"
printf '== Devices ==\n-- watchOS 12.0 --\n    Apple Watch Series 12 (46mm) (%s) (Shutdown)\n' "$UUID_OK" > "$WORK/devices-shutdown.txt"
printf '== Devices ==\n-- iOS 18.2 --\n    iPhone 16 (%s) (Shutdown)\n' "$UUID_ALT" > "$WORK/devices-ios-only.txt"
printf '== Devices ==\n-- Unavailable: watchOS 12.0 --\n    Apple Watch Series 12 (46mm) (%s) (Booted)\n' "$UUID_OK" > "$WORK/devices-unavailable.txt"
printf '== Devices ==\n-- watchOS 12.0 --\n    Apple Watch Series 12 (46mm) (DEADBEEF-CAFEBABE) (Booted)\n    Apple Watch Ultra 3 (49mm) (%s) (Shutdown)\n' "$UUID_OK" > "$WORK/devices-bad-uuid.txt"

printf '%s\n' '2026-12-03 10:00:00.123 D WristCoach[4711]: fine' > "$WORK/log-clean.txt"
printf '%s\n' '2026-12-03 10:00:00.123 D WristCoach[4711]: fine' '' '2026-12-03 10:00:00.456 D WristCoach[4711]: fine too' > "$WORK/log-blank.txt"
printf '%s\n' '2026-12-03 10:00:01.000 WristCoach[4711]: error: something blew up' > "$WORK/log-error.txt"
: > "$WORK/log-empty.txt"

check healthy 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  -- "PASS LOG-CLEAN"

check terminate_rc1_with_phrase_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=1 \
  VERIFY_SIM_TERMINATE_OUT="simctl: $BENIGN (domain mismatch)" \
  -- "FAIL INSTALL"

check terminate_rc3_phrase_plus_second_error_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN
FATAL: unable to terminate: real second error" \
  -- "FAIL INSTALL"

check terminate_rc3_nsposix_multiline_proceeds 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN_MULTILINE" \
  -- "PASS INSTALL" "PASS LOG-CLEAN"

check terminate_rc1_nsposix_envelope_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=1 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN_MULTILINE" \
  -- "FAIL INSTALL"

check terminate_rc3_nsposix_live_envelope_proceeds 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN_LIVE" \
  -- "PASS INSTALL" "PASS LOG-CLEAN"

check terminate_rc3_live_envelope_wrong_bundle_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="An error was encountered processing the command (domain=NSPOSIXErrorDomain, code=3):
Simulator device failed to terminate other.bundle.
found nothing to terminate" \
  -- "FAIL INSTALL"

check terminate_rc3_live_envelope_plus_extra_error_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN_LIVE
also: permission denied" \
  -- "FAIL INSTALL"

check terminate_rc3_nsposix_plus_extra_error_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN_MULTILINE
also: permission denied" \
  -- "FAIL INSTALL"

check terminate_rc3_benign_alone_proceeds 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="$BENIGN" \
  -- "PASS INSTALL" "PASS LOG-CLEAN"

check terminate_rc3_different_text_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=3 \
  VERIFY_SIM_TERMINATE_OUT="device not found" \
  -- "FAIL INSTALL"

check terminate_rc1_plain_fails 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_TERMINATE_RC=1 \
  VERIFY_SIM_TERMINATE_OUT="unable to look up com.gstack.wristcoach" \
  -- "FAIL INSTALL"

check build_fail_prints_tail 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_BUILD_FAIL=1 \
  VERIFY_SIM_BUILD_LOG="** BUILD FAILED **
The following build commands failed:
	CompileSwift source.swift" \
  -- "FAIL BUILD" "** BUILD FAILED **"

check build_fail_survives_missing_tail 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_BUILD_FAIL=1 \
  VERIFY_SIM_UNLINK_BUILD_LOG=1 \
  -- "FAIL BUILD" "tail of"

check launch_fail 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_LAUNCH_RC=9 \
  -- "FAIL LAUNCH"

check alive_missing_bundle 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_LAUNCHCTL_OUT="0  key  other.bundle" \
  -- "FAIL ALIVE"

check log_clean_error_line 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_LOGSHOW_FILE="$WORK/log-error.txt" \
  -- "FAIL LOG-CLEAN"

check log_clean_blank_lines 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_LOGSHOW_FILE="$WORK/log-blank.txt" \
  -- "PASS LOG-CLEAN" "0 error/fault/crash lines in 3 log lines"

check log_clean_empty 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-booted.txt" \
  VERIFY_SIM_LOGSHOW_FILE="$WORK/log-empty.txt" \
  -- "FAIL LOG-CLEAN" "no lines"

check setup_boots_fallback 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-shutdown.txt" \
  -- "Using simulator $UUID_OK" "PASS LOG-CLEAN"

check setup_no_watch_devices 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-ios-only.txt" \
  -- "no available watchOS simulator found"

check setup_unavailable_runtime_skipped 1 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-unavailable.txt" \
  -- "no available watchOS simulator found"

check setup_skips_malformed_uuid 0 \
  VERIFY_SIM_DEVICES_FILE="$WORK/devices-bad-uuid.txt" \
  -- "Using simulator $UUID_OK" "PASS LOG-CLEAN"

printf '%s\n' 'sentinel' > "$WORK/guard-target"
mkdir "$WORK/guard-dd"
ln -s "$WORK/guard-target" "$WORK/guard-dd/build.log"
stub_out="$(env VERIFY_SIM_BUILD_FAIL=1 VERIFY_SIM_UNLINK_BUILD_LOG=1 \
  /bin/bash "$FIXTURES/xcodebuild" -derivedDataPath "$WORK/guard-dd" 2>&1)"
stub_rc=$?
if [ "$stub_rc" -eq 1 ] && [ -L "$WORK/guard-dd/build.log" ] && [ -f "$WORK/guard-target" ]; then
  pass=$((pass + 1))
  echo "PASS build_log_symlink_refuses_unlink"
else
  link_kept=no
  target_kept=no
  [ -L "$WORK/guard-dd/build.log" ] && link_kept=yes
  [ -f "$WORK/guard-target" ] && target_kept=yes
  fail=$((fail + 1))
  echo "FAIL build_log_symlink_refuses_unlink: rc=$stub_rc, link kept: $link_kept, target kept: $target_kept" >&2
  printf '%s\n' "$stub_out" >&2
fi

echo "fixture results: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
