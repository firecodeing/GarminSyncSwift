#!/usr/bin/env bash
# mechanical-gate — formatter stage. Runs the repository's own format, lint,
# and build checks over the changed set. No model, no judgement.
#
# Usage: mechanical-gate.sh [--base <sha>]
#   --base  compare against this commit to find changed files (default: HEAD,
#           i.e. the working tree's uncommitted changes)
#
# Prints one JSON verdict on stdout; full logs under .vibe/state/logs/.
# Exit 0 = PASS, 1 = FAIL, 2 = usage error.

set -u
. "$(dirname "$0")/lib.sh"

BASE="HEAD"
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

CHECKS_JSON=""
FAILURES=0
SUMMARY=""

SWIFT_CHANGED=()
while IFS= read -r f; do
  case "$f" in
    *.swift) SWIFT_CHANGED+=("$f") ;;
  esac
done < <(_gate_changed_files "$BASE")

# Format check over the changed Swift files (or the whole tree when none
# changed but the route still owes a format pass).
if [ ${#SWIFT_CHANGED[@]} -gt 0 ]; then
  LOG="$GATE_LOG_DIR/mechanical-gate-swiftformat-$(date +%s).log"
  _gate_run "$LOG" swiftformat --lint "${SWIFT_CHANGED[@]}"
  CODE=$?
  _gate_add_check "swiftformat --lint ${SWIFT_CHANGED[*]}" "$CODE" "$LOG"
  [ "$CODE" -eq 0 ] || { FAILURES=$((FAILURES + 1)); SUMMARY="swiftformat reported issues in changed files (see $LOG)"; }
else
  LOG="$GATE_LOG_DIR/mechanical-gate-swiftformat-$(date +%s).log"
  _gate_run "$LOG" swiftformat --lint .
  CODE=$?
  _gate_add_check "swiftformat --lint ." "$CODE" "$LOG"
  [ "$CODE" -eq 0 ] || { FAILURES=$((FAILURES + 1)); SUMMARY="swiftformat reported issues (see $LOG)"; }
fi

# Lint check over the changed Swift files.
if [ ${#SWIFT_CHANGED[@]} -gt 0 ]; then
  LOG="$GATE_LOG_DIR/mechanical-gate-swiftlint-$(date +%s).log"
  _gate_run "$LOG" swiftlint lint "${SWIFT_CHANGED[@]}"
  CODE=$?
  _gate_add_check "swiftlint lint ${SWIFT_CHANGED[*]}" "$CODE" "$LOG"
  [ "$CODE" -eq 0 ] || { FAILURES=$((FAILURES + 1)); SUMMARY="swiftlint reported issues in changed files (see $LOG)"; }
fi

# Type-check / build over the whole package.
LOG="$GATE_LOG_DIR/mechanical-gate-build-$(date +%s).log"
_gate_run "$LOG" swift build
CODE=$?
_gate_add_check "swift build" "$CODE" "$LOG"
if [ "$CODE" -ne 0 ]; then
  FAILURES=$((FAILURES + 1))
  if [ "$CODE" -eq 124 ] && [ "$GATE_HAS_TIMEOUT" = "0" ]; then
    SUMMARY="build timed out (no timeout command available)"
  else
    SUMMARY="swift build failed (see $LOG)"
  fi
fi

if [ "$FAILURES" -eq 0 ]; then
  _gate_json_verdict "formatter" "PASS" "format, lint, and build checks passed over the changed set" "$CHECKS_JSON" '{}'
  exit 0
else
  _gate_json_verdict "formatter" "FAIL" "$SUMMARY" "$CHECKS_JSON" '{}'
  exit 1
fi
