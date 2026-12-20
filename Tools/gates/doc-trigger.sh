#!/usr/bin/env bash
# doc-trigger — documentation stage trigger. Decides mechanically whether
# documentation is owed for this change, and names the paths and identifiers.
# No model, no judgement. Heuristic, documented in the summary.
#
# Usage: doc-trigger.sh [--base <sha>]
#   --base  changed-file set is computed against this commit (default HEAD)
#
# Prints one JSON verdict on stdout with applicable, docPaths[], identifiers[].
# Exit 0 always (the stage always ran and produced an answer); read `applicable`.

set -u
. "$(dirname "$0")/lib.sh"

BASE="HEAD"
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

APPLICABLE=false
REASONS=()
DOC_PATHS='[]'
IDENTIFIERS='[]'

_add_doc_path() {
  DOC_PATHS=$(python3 - "$DOC_PATHS" "$1" <<'EOF'
import json, sys
arr = json.loads(sys.argv[1])
if sys.argv[2] not in arr:
    arr.append(sys.argv[2])
print(json.dumps(arr))
EOF
)
}

_add_identifier() {
  IDENTIFIERS=$(python3 - "$IDENTIFIERS" "$1" <<'EOF'
import json, sys
arr = json.loads(sys.argv[1])
if sys.argv[2] not in arr:
    arr.append(sys.argv[2])
print(json.dumps(arr))
EOF
)
}

while IFS= read -r f; do
  case "$f" in
    Tests/*)
      # Test-only changes do not trigger documentation.
      ;;
    docs/*|README.md|CHANGELOG.md)
      # Documentation edits are the documentation itself, not a trigger.
      ;;
    App/*)
      APPLICABLE=true
      REASONS+=("user-facing app code changed: $f")
      _add_doc_path "README.md"
      ;;
    Package.swift|Protos/*)
      APPLICABLE=true
      REASONS+=("package or protobuf contract changed: $f")
      _add_doc_path "README.md"
      _add_identifier "$f"
      ;;
    Sources/*)
      # Public API surface change: added public declarations in the diff.
      if git diff "$BASE" -- "$f" 2>/dev/null | grep -qE '^\+\s*public\s'; then
        APPLICABLE=true
        REASONS+=("public API added or changed: $f")
        _add_doc_path "README.md"
        _add_identifier "$f"
      fi
      ;;
    *)
      ;;
  esac
done < <(_gate_changed_files "$BASE")

REASONS_JOINED=""
if [ ${#REASONS[@]} -gt 0 ]; then
  REASONS_JOINED=$(printf '%s||' "${REASONS[@]}")
  REASONS_JOINED=${REASONS_JOINED%||}
fi

SUMMARY="documentation not owed: no user-facing, public API, package, or contract change detected"
if [ "$APPLICABLE" = "true" ]; then
  SUMMARY="documentation owed: ${REASONS_JOINED//||/; }"
fi

EXTRA=$(python3 - "$APPLICABLE" "$DOC_PATHS" "$IDENTIFIERS" "$REASONS_JOINED" <<'EOF'
import json, sys
reasons = [r for r in sys.argv[4].split("||") if r]
print(json.dumps({
    "applicable": sys.argv[1] == "true",
    "docPaths": json.loads(sys.argv[2]),
    "identifiers": json.loads(sys.argv[3]),
    "reasons": reasons,
}))
EOF
)

_gate_json_verdict "doc-trigger" "PASS" "$SUMMARY" '[]' "$EXTRA"
exit 0
