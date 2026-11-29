#!/usr/bin/env bash
# batch-scan.sh — Scan for all flag references in one pass.
# Usage:
#   flagsmith flag list --json | ./batch-scan.sh [directory]
#   echo '["flag1","flag2"]' | ./batch-scan.sh [directory]
#   printf 'flag1\nflag2\n' | ./batch-scan.sh [directory]
#
# Accepts raw `flagsmith flag list --json` objects, a JSON string array,
# or newline-delimited flag names from stdin. Outputs compact JSONL.

set -euo pipefail

SEARCH_DIR="${1:-.}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -e "$SEARCH_DIR" ]; then
  echo "ERROR: Search path does not exist: $SEARCH_DIR" >&2
  exit 1
fi

# shellcheck source=_scan-common.sh
source "$SCRIPT_DIR/_scan-common.sh"

INPUT=$(cat)
[ -z "${INPUT//[[:space:]]/}" ] && exit 0

if command -v jq &>/dev/null && printf '%s' "$INPUT" | jq -e 'type == "array"' &>/dev/null; then
  FLAGS_TEXT=$(printf '%s' "$INPUT" | jq -r '.[] | if type == "object" then (.feature // .name // empty) else (select(. != null) | tostring) end')
elif printf '%s' "$INPUT" | grep -Eq '^[[:space:]]*\{' || { printf '%s' "$INPUT" | grep -Eq '^[[:space:]]*\[' && printf '%s' "$INPUT" | grep -q '{'; }; then
  echo "ERROR: Invalid JSON object array or missing jq" >&2
  exit 1
else
  FLAGS_TEXT=$(printf '%s' "$INPUT" | tr -d '[]"' | tr ',' '\n' | sed 's/^ *//;s/ *$//')
fi

FLAGS=()
while IFS= read -r flag; do
  [ -z "$flag" ] && continue
  FLAGS+=("$flag")
done <<< "$FLAGS_TEXT"

[ "${#FLAGS[@]}" -eq 0 ] && exit 0

TARGETS=("$SEARCH_DIR")
if [ -d "$SEARCH_DIR" ] && [ "${#FLAGS[@]}" -ge 2 ]; then
  ALL_PATS=$(mktemp)
  trap 'rm -f "$ALL_PATS"' EXIT

  {
    for flag in "${FLAGS[@]}"; do
      printf '%s\n' "$flag"
      scan_emit_variants "$flag"
    done
  } | awk 'NF && !seen[$0]++' > "$ALL_PATS"

  if [ -s "$ALL_PATS" ]; then
    CANDIDATES=$(scan_search_file files "$ALL_PATS" "$SEARCH_DIR")
    if [ -z "$CANDIDATES" ]; then
      for flag in "${FLAGS[@]}"; do
        scan_emit_zero_json "$flag"
      done
      exit 0
    fi
    MATCH_FILES=()
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      MATCH_FILES+=("$f")
    done <<< "$CANDIDATES"
    if [ "${#MATCH_FILES[@]}" -le 200 ]; then
      TARGETS=("${MATCH_FILES[@]}")
    fi
  fi
fi

for flag in "${FLAGS[@]}"; do
  "$SCRIPT_DIR/scan-flag-usage.sh" "$flag" "${TARGETS[@]}"
done
