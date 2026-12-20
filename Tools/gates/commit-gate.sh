#!/usr/bin/env bash
# commit-gate — commit stage. Verifies message shape and hygiene, scans the
# staged diff for secrets and artifacts, stages only in-scope paths, and
# creates the focused commit. No model, no judgement.
#
# Readiness (required stage evidence, review scope, staleness) is checked by
# the orchestrator before invoking this script; the script enforces message
# shape, secret hygiene, and path scope.
#
# Usage: commit-gate.sh --subject "<type(scope): outcome>" [--bullet "<text>"...]
#                      [--no-verify-checks] -- <in-scope paths...>
#   --subject   commit subject, conventional-commit shape
#   --bullet    additional body lines (repeatable, 1-4 recommended)
#   --          everything after is the in-scope path list to stage
#
# Prints one JSON verdict on stdout. Exit 0 = COMMITTED, 1 = FAIL, 2 = usage.

set -u
. "$(dirname "$0")/lib.sh"

SUBJECT=""
BULLETS=()
PATHS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --subject) SUBJECT="$2"; shift 2 ;;
    --bullet) BULLETS+=("$2"); shift 2 ;;
    --) shift; PATHS+=("$@"); break ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ -z "$SUBJECT" ]; then
  echo "usage: commit-gate.sh --subject <subject> [--bullet <text>...] -- <paths...>" >&2
  exit 2
fi

# Message shape: type(scope): outcome — conventional commits, as this repo uses.
if ! printf '%s' "$SUBJECT" | grep -qE '^(feat|fix|refactor|docs|test|chore|build|ci)(\([a-z0-9][a-z0-9/_-]*\))?: .+'; then
  _gate_json_verdict "commit" "FAIL" "subject does not match 'type(scope): outcome' (allowed types: feat, fix, refactor, docs, test, chore, build, ci)" '[]' '{}'
  exit 1
fi
case "$SUBJECT" in
  *.) _gate_json_verdict "commit" "FAIL" "subject must not end with a period" '[]' '{}'; exit 1 ;;
esac

if [ ${#PATHS[@]} -eq 0 ]; then
  _gate_json_verdict "commit" "FAIL" "no in-scope paths given; refusing to stage everything" '[]' '{}'
  exit 1
fi

# Stage only the in-scope paths.
git add -- "${PATHS[@]}" 2>"$GATE_LOG_DIR/commit-gate-add.log" || {
  _gate_json_verdict "commit" "FAIL" "could not stage in-scope paths (see $GATE_LOG_DIR/commit-gate-add.log)" '[]' '{}'
  exit 1
}

# Secret and artifact hygiene over the staged diff.
STAGED_LOG="$GATE_LOG_DIR/commit-gate-staged-$(date +%s).log"
git diff --cached >"$STAGED_LOG" 2>&1
SECRETS=$(grep -nE '(api[_-]?key|secret|password|token|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY)\s*[:=]\s*["'"'"'][A-Za-z0-9+/=_-]{16,}' "$STAGED_LOG" || true)
ARTIFACTS=$(git diff --cached --name-only | grep -E '(\.xcodeproj|\.build/|DerivedData|\.ds_store|\.DS_Store$)' || true)

if [ -n "$SECRETS" ] || [ -n "$ARTIFACTS" ]; then
  git reset -q -- "${PATHS[@]}" 2>/dev/null || true
  _gate_json_verdict "commit" "FAIL" "hygiene scan refused the commit: secret patterns or generated artifacts in staged diff" '[]' "{\"findings\":[{\"id\":\"F1\",\"severity\":\"BLOCKING\",\"location\":\"staged diff\",\"scenario\":\"$(printf '%s' "$SECRETS$ARTIFACTS" | head -c 500)\"}]}"
  exit 1
fi

# Create the commit.
MSG_FILE="$GATE_LOG_DIR/commit-gate-message-$(date +%s).txt"
{
  printf '%s\n' "$SUBJECT"
  printf '\n'
  for b in ${BULLETS[@]+"${BULLETS[@]}"}; do
    printf '%s\n' "$b"
  done
} >"$MSG_FILE"

if git commit -F "$MSG_FILE" >"$GATE_LOG_DIR/commit-gate-commit-$(date +%s).log" 2>&1; then
  HASH=$(git rev-parse HEAD)
  BRANCH=$(git rev-parse --abbrev-ref HEAD)
  _gate_json_verdict "commit" "COMMITTED" "created commit $HASH on $BRANCH" '[]' "{\"commit\": \"$HASH\", \"subject\": \"$SUBJECT\", \"branch\": \"$BRANCH\"}"
  exit 0
else
  _gate_json_verdict "commit" "FAIL" "git commit failed (see $GATE_LOG_DIR/commit-gate-commit-*.log)" '[]' '{}'
  exit 1
fi
