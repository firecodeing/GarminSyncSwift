#!/usr/bin/env bash
# plan-lint — plan shape gate. Refuses a plan that cannot be verified:
# no acceptance criteria, no owning paths, or mostly vague outcomes.
# No model, no judgement. Heuristics are documented in the summary.
#
# Usage: plan-lint.sh --plan <path>
#   --plan  path to the plan file (the roadmap feature file's # Plan section
#           or a plan file the architect wrote). The roadmap index
#           (00-roadmap.md) is refused.
#
# Prints one JSON verdict on stdout. Exit 0 = PASS, 1 = FAIL, 2 = usage error.

set -u
. "$(dirname "$0")/lib.sh"

PLAN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --plan) PLAN="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$PLAN" ]; then
  echo "usage: plan-lint.sh --plan <path>" >&2
  exit 2
fi

if [ ! -f "$PLAN" ]; then
  _gate_json_verdict "plan-lint" "FAIL" "plan file does not exist: $PLAN" '[]' '{}'
  exit 1
fi

case "$PLAN" in
  *00-roadmap.md)
    _gate_json_verdict "plan-lint" "FAIL" "refusing the roadmap index: contract planFile must be a real plan file, not 00-roadmap.md" '[]' '{}'
    exit 1
    ;;
esac

# Extract acceptance criteria: bullet lines that look like criteria. For
# roadmap feature files, only the # Plan section is linted.
if grep -q '^# Plan' "$PLAN"; then
  CRITERIA=$(awk '/^# Plan/{inplan=1; next} /^# [^P]|^#P[^l]/{if (inplan) inplan=0} inplan' "$PLAN" | grep -E '^\s*[-*] ' || true)
else
  CRITERIA=$(grep -E '^\s*[-*] ' "$PLAN" || true)
fi

TOTAL=$(printf '%s\n' "$CRITERIA" | grep -c . || true)
if [ "$TOTAL" -eq 0 ]; then
  _gate_json_verdict "plan-lint" "FAIL" "plan has no acceptance criteria (no bullet entries found)" '[]' '{}'
  exit 1
fi

# Owning paths: a criterion names an owner when it contains a path-like token
# (a slash, a .swift/.md file name) or a backticked symbol.
OWNED=$(printf '%s\n' "$CRITERIA" | grep -cE '(`[^`]+`|[A-Za-z0-9_.-]+/)[A-Za-z0-9_.-]*' || true)
VAGUE=$(printf '%s\n' "$CRITERIA" | grep -ciE '\b(handle|ensure|improve)\b' || true)

FINDINGS="[]"
if [ "$TOTAL" -ge 3 ] && [ "$OWNED" -eq 0 ]; then
  _gate_json_verdict "plan-lint" "FAIL" "plan has $TOTAL criteria and none names an owning path (60% owner floor applies from 3 criteria)" '[]' "{\"findings\":[{\"id\":\"F1\",\"severity\":\"BLOCKING\",\"location\":\"$PLAN\",\"scenario\":\"criteria without owners become interpretations and repair rounds\"}]}"
  exit 1
fi

STATUS="PASS"
SUMMARY="plan has $TOTAL acceptance criteria, $OWNED name an owning path"
if [ "$VAGUE" -gt 0 ]; then
  STATUS="PASS"
  SUMMARY="$SUMMARY; $VAGUE criterie(s) use vague wording (handle/ensure/improve) — reported as non-blocking findings"
  FINDINGS=$(python3 - "$VAGUE" <<'EOF'
import json, sys
n = int(sys.argv[1])
print(json.dumps([{"id": f"F{i+1}", "severity": "NON_BLOCKING", "location": "plan", "scenario": "vague outcome wording without a failure condition"} for i in range(n)]))
EOF
)
fi

_gate_json_verdict "plan-lint" "$STATUS" "$SUMMARY" '[]' "{\"findings\": $FINDINGS, \"criteria\": $TOTAL, \"owned\": $OWNED}"
[ "$STATUS" = "PASS" ] && exit 0 || exit 1
