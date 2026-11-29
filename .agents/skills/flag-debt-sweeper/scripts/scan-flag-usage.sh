#!/usr/bin/env bash
# scan-flag-usage.sh — Scan a codebase for feature flag references.
# Usage: ./scan-flag-usage.sh <flag_name> [path...]
#
# Outputs compact JSON: {"flag": "name", "refs": N, "files": ["path:line", ...]}
# When exact search finds 0 refs for an alphanumeric identifier, automatically
# checks camelCase, snake_case, SCREAMING_SNAKE, and kebab-case variants once.

set -euo pipefail

FLAG_NAME="${1:?Usage: scan-flag-usage.sh <flag_name> [path...]}"
shift || true
if [ "$#" -gt 0 ]; then
  TARGETS=("$@")
else
  TARGETS=(".")
fi

for target in "${TARGETS[@]}"; do
  if [ ! -e "$target" ]; then
    echo "ERROR: Search path does not exist: $target" >&2
    exit 1
  fi
done

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=_scan-common.sh
source "$SCRIPT_DIR/_scan-common.sh"

PAT_FILE=$(mktemp)
trap 'rm -f "$PAT_FILE"' EXIT
printf '%s\n' "$FLAG_NAME" > "$PAT_FILE"

VARIANT_MATCH=false
MATCHES=$(scan_search_file matches "$PAT_FILE" "${TARGETS[@]}")

if [ -z "$MATCHES" ]; then
  VARIANTS=$(scan_emit_variants "$FLAG_NAME")
  if [ -n "$VARIANTS" ]; then
    printf '%s\n' "$VARIANTS" | awk 'NF && !seen[$0]++' > "$PAT_FILE"
    MATCHES=$(scan_search_file matches "$PAT_FILE" "${TARGETS[@]}")
    [ -n "$MATCHES" ] && VARIANT_MATCH=true
  fi
fi

if [ -z "$MATCHES" ]; then
  scan_emit_zero_json "$FLAG_NAME"
  exit 0
fi

REF_COUNT=$(printf '%s\n' "$MATCHES" | wc -l | tr -d ' ')
# Cap at 20 matches; find first numeric field >= 2 so colons in code or filenames don't corrupt path:line
LOCS=$(printf '%s\n' "$MATCHES" | head -n 20 | tr -d '\r' | awk -F: '{
  out = $1
  for (i = 2; i <= NF; i++) {
    out = out ":" $i
    if ($i ~ /^[0-9]+$/) {
      print out
      break
    }
  }
}')

if command -v jq &>/dev/null; then
  FILES_ARRAY=$(printf '%s\n' "$LOCS" | jq -R . | jq -s .)
  if [ "$VARIANT_MATCH" = true ]; then
    jq -cn --arg f "$FLAG_NAME" --argjson r "$REF_COUNT" --argjson files "$FILES_ARRAY" \
      '{flag: $f, refs: $r, files: $files, variant_match: true}'
  else
    jq -cn --arg f "$FLAG_NAME" --argjson r "$REF_COUNT" --argjson files "$FILES_ARRAY" \
      '{flag: $f, refs: $r, files: $files}'
  fi
else
  FILES_JSON=$(printf '%s\n' "$LOCS" | awk '{
    gsub(/\\/, "\\\\"); gsub(/"/, "\\\"");
    print "\"" $0 "\""
  }' | paste -sd, -)
  SAFE_NAME=$(printf '%s' "$FLAG_NAME" | sed 's/\\/\\\\/g; s/"/\\"/g')
  if [ "$VARIANT_MATCH" = true ]; then
    echo "{\"flag\":\"$SAFE_NAME\",\"refs\":$REF_COUNT,\"files\":[$FILES_JSON],\"variant_match\":true}"
  else
    echo "{\"flag\":\"$SAFE_NAME\",\"refs\":$REF_COUNT,\"files\":[$FILES_JSON]}"
  fi
fi
