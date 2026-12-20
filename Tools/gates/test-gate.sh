#!/usr/bin/env bash
# test-gate — test stage. Runs the repository's test suites and reports
# pass/fail plus the changed files no test refers to. No model, no judgement.
#
# Usage: test-gate.sh [--base <sha>] [--baseline-log <file>]
#   --base         changed-file set is computed against this commit (default HEAD)
#   --baseline-log file with previously failing test names (one per line); new
#                  failures are the delta, pre-existing failures are the zero point
#
# Prints one JSON verdict on stdout; the full swift test log is kept under
# .vibe/state/logs/. Exit 0 = PASS, 1 = FAIL, 2 = usage error.

set -u
. "$(dirname "$0")/lib.sh"

BASE="HEAD"
BASELINE_LOG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --baseline-log) BASELINE_LOG="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

LOG="$GATE_LOG_DIR/test-gate-swift-test-$(date +%s).log"
_gate_run "$LOG" swift test
CODE=$?
_gate_add_check "swift test" "$CODE" "$LOG"

# Extract failing test names from the log (XCTest and Swift Testing shapes).
FAILING=$(grep -E "Test Case .* failed|✗ .*: error:|failed \(" "$LOG" 2>/dev/null | sed -E 's/.*(Test Case .*) failed.*/\1/; s/.*(✗ [^:]*): error:.*/\1/' | sort -u || true)

NEW_FAILURES="$FAILING"
PREEXISTING=""
if [ -n "$BASELINE_LOG" ] && [ -f "$BASELINE_LOG" ]; then
  NEW_FAILURES=$(comm -23 <(printf '%s\n' "$FAILING" | sort -u) <(sort -u "$BASELINE_LOG") || true)
  PREEXISTING=$(comm -12 <(printf '%s\n' "$FAILING" | sort -u) <(sort -u "$BASELINE_LOG") || true)
fi

# Coverage-gap heuristic: changed non-test source files whose base name is not
# referenced by any test file.
UNCOVERED="[]"
while IFS= read -r f; do
  case "$f" in
    Tests/*|*.md|*.yml|*.yaml|*.json|*.toml|*.plot) continue ;;
  esac
  NAME=$(basename "$f" .swift)
  if ! grep -rq "$NAME" Tests/ 2>/dev/null; then
    UNCOVERED=$(python3 - "$UNCOVERED" "$f" <<'EOF'
import json, sys
arr = json.loads(sys.argv[1])
arr.append(sys.argv[2])
print(json.dumps(arr))
EOF
)
  fi
done < <(_gate_changed_files "$BASE")

EXTRA=$(python3 - "$NEW_FAILURES" "$PREEXISTING" "$UNCOVERED" <<'EOF'
import json, sys
new = [l for l in sys.argv[1].splitlines() if l.strip()]
pre = [l for l in sys.argv[2].splitlines() if l.strip()]
print(json.dumps({"failedTests": new, "preExistingFailures": pre, "uncovered": json.loads(sys.argv[3])}))
EOF
)

if [ "$CODE" -eq 0 ]; then
  _gate_json_verdict "test-gate" "PASS" "swift test passed; no new failures" "$CHECKS_JSON" "$EXTRA"
  exit 0
fi

if [ -n "$NEW_FAILURES" ]; then
  _gate_json_verdict "test-gate" "FAIL" "swift test failed with new failures (see $LOG)" "$CHECKS_JSON" "$EXTRA"
  exit 1
else
  # Failed but every failure is pre-existing: the delta gate's zero point.
  _gate_json_verdict "test-gate" "PASS" "swift test failed only on pre-existing failures (recorded as the baseline zero point; see $LOG)" "$CHECKS_JSON" "$EXTRA"
  exit 0
fi
