# Shared helpers for the gate scripts in Tools/gates/.
# Sourced by each gate; not meant to be executed directly.

# Root of the repository (the gate may run inside a route worktree).
GATE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$GATE_ROOT" || exit 2

# Gitignored state directory for logs and route state.
GATE_STATE_DIR="$GATE_ROOT/.vibe/state"
GATE_LOG_DIR="$GATE_STATE_DIR/logs"
mkdir -p "$GATE_LOG_DIR"

# GATE_TIMEOUT_SECONDS caps every gate command (default 900 = 15 minutes).
# Uses `timeout` when available (Linux, or macOS with coreutils); otherwise the
# command runs uncapped and the limitation is reported in the verdict.
GATE_TIMEOUT_SECONDS="${GATE_TIMEOUT_SECONDS:-900}"
if command -v timeout >/dev/null 2>&1; then
  GATE_HAS_TIMEOUT=1
else
  GATE_HAS_TIMEOUT=0
fi

_gate_run() {
  # _gate_run <logfile> <command...> — runs a command, captures combined output
  # into the log file, and returns the command's exit code (124 on timeout).
  local logfile="$1"; shift
  if [ "$GATE_HAS_TIMEOUT" = "1" ]; then
    timeout "$GATE_TIMEOUT_SECONDS" "$@" >"$logfile" 2>&1
  else
    "$@" >"$logfile" 2>&1
  fi
  return $?
}

_gate_changed_files() {
  # _gate_changed_files [base] — changed + untracked files, default base HEAD.
  local base="${1:-HEAD}"
  { git diff --name-only "$base" 2>/dev/null; git ls-files --others --exclude-standard; } | sort -u
}

_gate_json_verdict() {
  # _gate_json_verdict <stage> <status> <summary> <checks-json> <extra-json>
  # Emits one JSON object on stdout. checks-json and extra-json are JSON arrays/
  # objects built by the caller (or '[]' / '{}').
  python3 - "$1" "$2" "$3" "$4" "$5" <<'EOF'
import json, sys
stage, status, summary, checks, extra = sys.argv[1:6]
verdict = {
    "stage": stage,
    "status": status,
    "summary": summary,
    "checks": json.loads(checks),
    "files": [],
    "findings": [],
    "deviations": [],
    "unresolved": [],
}
verdict.update(json.loads(extra))
print(json.dumps(verdict, indent=2))
EOF
}

_gate_check_json() {
  # _gate_check_json <command...> — not used directly; see each gate's accumulation.
  # Gates accumulate checks as JSON array fragments in $CHECKS_JSON.
  :
}

# Append a check result to the CHECKS_JSON array variable.
# _gate_add_check <command> <exitCode> <logfile>
_gate_add_check() {
  local cmd="$1" code="$2" log="$3"
  local entry
  entry=$(python3 - "$cmd" "$code" "$log" <<'EOF'
import json, sys
print(json.dumps({"command": sys.argv[1], "exitCode": int(sys.argv[2]), "log": sys.argv[3]}))
EOF
)
  if [ -z "$CHECKS_JSON" ]; then
    CHECKS_JSON="[$entry]"
  else
    CHECKS_JSON="${CHECKS_JSON%\]},$entry]"
  fi
}
