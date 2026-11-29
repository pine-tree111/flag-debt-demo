#!/usr/bin/env bash
# _scan-common.sh — Shared constants and search helpers for flag-debt-sweeper scripts.

SCAN_EXCLUDES=(
  --exclude-dir=node_modules
  --exclude-dir=.git
  --exclude-dir=vendor
  --exclude-dir=dist
  --exclude-dir=build
  --exclude-dir=__pycache__
  --exclude-dir=.venv
  --exclude-dir=.tox
  --exclude-dir=coverage
  --exclude-dir=.next
  --exclude-dir=.nuxt
  --exclude-dir=target
  --exclude-dir=flag-debt-sweeper
  --exclude-dir=.claude
  --exclude-dir=.cursor
  --exclude-dir=.gemini
  --exclude-dir=.agents
  --exclude=SKILL.md
)

SCAN_SOURCE_PATTERNS=(
  --include='*.py'
  --include='*.js'
  --include='*.mjs'
  --include='*.cjs'
  --include='*.ts'
  --include='*.mts'
  --include='*.cts'
  --include='*.tsx'
  --include='*.jsx'
  --include='*.astro'
  --include='*.go'
  --include='*.rb'
  --include='*.java'
  --include='*.kt'
  --include='*.swift'
  --include='*.rs'
  --include='*.php'
  --include='*.cs'
  --include='*.vue'
  --include='*.svelte'
  --include='*.dart'
  --include='*.ex'
  --include='*.exs'
  --include='*.scala'
  --include='*.c'
  --include='*.cpp'
  --include='*.h'
  --include='*.html'
  --include='*.erb'
  --include='*.hbs'
  --include='*.tf'
  --include='*.hcl'
)

SCAN_RG_TYPE_GLOB='*.{py,js,mjs,cjs,ts,mts,cts,tsx,jsx,astro,go,rb,java,kt,swift,rs,php,cs,vue,svelte,dart,ex,exs,scala,c,cpp,h,html,erb,hbs,tf,hcl}'

# Emit deterministic naming variants (camelCase, snake_case, SCREAMING_SNAKE, kebab-case)
# differing from FLAG_NAME, only for clean alphanumeric/separator identifiers >= 3 chars.
scan_emit_variants() {
  local name="$1"
  printf '%s' "$name" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9_-]{2,}$' || return 0
  printf '%s' "$name" | awk -v orig="$name" '
  {
    raw = $0
    out = ""
    for (i = 1; i <= length(raw); i++) {
      ch = substr(raw, i, 1)
      prev = (i > 1 ? substr(raw, i - 1, 1) : "")
      if (prev ~ /[a-z0-9]/ && ch ~ /[A-Z]/) {
        out = out " " ch
      } else {
        out = out ch
      }
    }
    gsub(/[_-]+/, " ", out)
    n = split(tolower(out), words, " ")
    camel = ""; snake = ""; upper = ""; kebab = ""
    for (i = 1; i <= n; i++) {
      w = words[i]
      if (w == "") continue
      if (camel == "") {
        camel = w
      } else {
        camel = camel toupper(substr(w, 1, 1)) substr(w, 2)
      }
      sep = (snake == "" ? "" : "_")
      ksep = (kebab == "" ? "" : "-")
      snake = snake sep w
      upper = upper sep toupper(w)
      kebab = kebab ksep w
    }
    cands[1] = camel
    cands[2] = snake
    cands[3] = upper
    cands[4] = kebab
    for (i = 1; i <= 4; i++) {
      c = cands[i]
      if (c != "" && c != orig && !seen[c]++) print c
    }
  }'
}

# Run fixed-string search for patterns in pat_file across target paths.
# Mode: "matches" (path:line:text) or "files" (unique matching file paths).
scan_search_file() {
  local mode="$1"
  local pat_file="$2"
  shift 2

  [ -s "$pat_file" ] || return 0

  local rg_flags=(-FnH --no-heading)
  local grep_flags=(-FrHnI -F)
  if [ "$mode" = "files" ]; then
    rg_flags=(-Fl)
    grep_flags=(-FrlI -F)
  fi

  if command -v rg &>/dev/null; then
    rg "${rg_flags[@]}" \
      --type-add "src:$SCAN_RG_TYPE_GLOB" \
      -t src \
      --glob '!**/flag-debt-sweeper/**' \
      --glob '!**/.claude/**' --glob '!**/.cursor/**' \
      --glob '!**/.gemini/**' --glob '!**/.agents/**' \
      --glob '!**/SKILL.md' \
      -f "$pat_file" -- "$@" 2>/dev/null || true
  else
    grep "${grep_flags[@]}" "${SCAN_SOURCE_PATTERNS[@]}" "${SCAN_EXCLUDES[@]}" \
      -f "$pat_file" -- "$@" 2>/dev/null || true
  fi
}

scan_emit_zero_json() {
  local name="$1"
  if command -v jq &>/dev/null; then
    jq -cn --arg f "$name" '{flag: $f, refs: 0, files: []}'
  else
    local safe_name
    safe_name=$(printf '%s' "$name" | sed 's/\\/\\\\/g; s/"/\\"/g')
    echo "{\"flag\":\"$safe_name\",\"refs\":0,\"files\":[]}"
  fi
}
