#!/usr/bin/env bash
# test-scripts.sh — Automated verification suite for flag-debt-sweeper.
# Runs offline without requiring Flagsmith credentials.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
COMMON="$ROOT_DIR/scripts/_scan-common.sh"
SCAN="$ROOT_DIR/scripts/scan-flag-usage.sh"
BATCH="$ROOT_DIR/scripts/batch-scan.sh"

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "PASS: $label"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label (expected '$expected', got '$actual')" >&2
    FAIL=$((FAIL + 1))
  fi
}

# 1. Syntax & Agent Skills spec compliance checks
bash -n "$COMMON" && PASS=$((PASS + 1)) && echo "PASS: _scan-common.sh syntax"
bash -n "$SCAN" && PASS=$((PASS + 1)) && echo "PASS: scan-flag-usage.sh syntax"
bash -n "$BATCH" && PASS=$((PASS + 1)) && echo "PASS: batch-scan.sh syntax"

SKILL_LINES=$(wc -l < "$ROOT_DIR/SKILL.md" | tr -d ' ')
if [ "$SKILL_LINES" -le 250 ]; then
  echo "PASS: SKILL.md line count ($SKILL_LINES <= 250)"
  PASS=$((PASS + 1))
else
  echo "FAIL: SKILL.md line count ($SKILL_LINES > 250)" >&2
  FAIL=$((FAIL + 1))
fi

python3 - "$ROOT_DIR" <<'PY' && PASS=$((PASS + 1)) && echo "PASS: SKILL.md frontmatter satisfies agentskills.io spec" || { FAIL=$((FAIL + 1)); echo "FAIL: SKILL.md frontmatter spec check" >&2; }
import re, sys, pathlib

root = pathlib.Path(sys.argv[1])
text = (root / "SKILL.md").read_text(encoding="utf-8")
assert text.startswith("---\n"), "Must start with ---"
parts = text.split("---", 2)
assert len(parts) >= 3, "Missing closing ---"
fm = {}
cur = None
for line in parts[1].strip().splitlines():
    if not line.strip():
        continue
    if line.startswith("  ") and cur == "metadata":
        k, v = line.strip().split(":", 1)
        fm["metadata"][k.strip()] = v.strip().strip('"\'')
    else:
        k, v = line.split(":", 1)
        k = k.strip()
        v = v.strip().strip('"\'')
        if k == "metadata" and not v:
            fm[k] = {}
            cur = "metadata"
        else:
            fm[k] = v
            cur = None

allowed = {"name", "description", "license", "allowed-tools", "metadata", "compatibility"}
extra = set(fm) - allowed
assert not extra, f"Unexpected keys: {extra}"
name = fm.get("name", "")
assert 1 <= len(name) <= 64 and re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", name), f"Invalid name: {name}"
assert name == root.name, f"Name {name} != dir {root.name}"
desc = fm.get("description", "")
assert 1 <= len(desc) <= 1024, "Invalid description length"
compat = fm.get("compatibility", "")
assert not compat or len(compat) <= 500, "Compatibility exceeds 500 chars"
PY

# Build isolated fixture workspace
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

mkdir -p \
  "$TMP/src/skills" \
  "$TMP/src/sub dir" \
  "$TMP/infra" \
  "$TMP/skills/flag-debt-sweeper/examples" \
  "$TMP/.claude/skills/flag-debt-sweeper" \
  "$TMP/.agents/skills/flag-debt-sweeper" \
  "$TMP/node_modules/pkg"

cat > "$TMP/src/app.py" <<'EOF'
if flags.is_feature_enabled("signup_v2"):
    pass
if flags.is_feature_enabled("v1.2+beta"):
    pass
if flags.is_feature_enabled("colon_url_flag"):
    url = "http://localhost:8080:9090"
EOF
cat > "$TMP/src/widget.dart" <<'EOF'
final active = flagsmith.hasFeature('signup_v2');
EOF
cat > "$TMP/src/skills/matcher.py" <<'EOF'
# Real business logic inside src/skills/ must NOT be excluded!
if flags.is_feature_enabled("skill_matcher_v2"):
    pass
EOF
cat > "$TMP/src/sub dir/ui flag.mjs" <<'EOF'
if (flags.signupV2.enabled && process.env.PORT === "http://host:3000:1") {}
if (flags.camelOnlyFlag.enabled) {}
if (FEATURE_FLAGS.SNAKE_CONST_FLAG) {}
EOF
cat > "$TMP/infra/flags.tf" <<'EOF'
resource "flagsmith_feature" "tf_toggle" {
  feature_name = "tf_rollout_v1"
}
EOF
cat > "$TMP/src/decoy.py" <<'EOF'
# Decoy with X instead of dot
val = "v1X2+beta"
EOF
cat > "$TMP/src/dash.ex" <<'EOF'
# Flag starting with hyphen edge case
flag = "-legacy-flag"
EOF
cat > "$TMP/node_modules/pkg/index.js" <<'EOF'
const ignoreMe = "signup_v2";
EOF
python3 -c "open('$TMP/src/blob.js', 'wb').write(b'signup_v2\x00\x01\x02')"
cat > "$TMP/skills/flag-debt-sweeper/examples/demo.jsx" <<'EOF'
if (flags.signup_v2.enabled) {}
EOF
cat > "$TMP/.claude/skills/flag-debt-sweeper/SKILL.md" <<'EOF'
signup_v2
EOF
cat > "$TMP/.agents/skills/flag-debt-sweeper/SKILL.md" <<'EOF'
signup_v2
EOF

# 2. Multi-language scan + excludes node_modules & skill copies (NOT src/skills/)
OUT=$("$SCAN" signup_v2 "$TMP")
echo "$OUT" | jq -e . >/dev/null
assert_eq "signup_v2 ref count ignores node_modules, binary files & skill dirs" "2" "$(echo "$OUT" | jq -r '.refs')"

OUT_SKILLS_APP=$("$SCAN" skill_matcher_v2 "$TMP")
assert_eq "src/skills/ app code IS scanned" "1" "$(echo "$OUT_SKILLS_APP" | jq -r '.refs')"

# 3. Single file target preserves path:line
OUT_FILE=$("$SCAN" signup_v2 "$TMP/src/app.py")
assert_eq "single-file scan preserves path:line" "$TMP/src/app.py:1" "$(echo "$OUT_FILE" | jq -r '.files[0]')"

# 4. Colons inside matched code lines do not corrupt path:line
OUT_COLON=$("$SCAN" colon_url_flag "$TMP")
assert_eq "colon inside code line stops at line number" "$TMP/src/app.py:5" "$(echo "$OUT_COLON" | jq -r '.files[0]')"

# 5. Modern extensions (.mjs + spaces in filename, .tf Terraform)
OUT_TF=$("$SCAN" tf_rollout_v1 "$TMP")
assert_eq "Terraform .tf file scanned" "1" "$(echo "$OUT_TF" | jq -r '.refs')"

OUT_VARIANT_CAMEL=$("$SCAN" camel_only_flag "$TMP")
assert_eq "0 exact refs auto-detects camelCase variant" "1" "$(echo "$OUT_VARIANT_CAMEL" | jq -r '.refs')"
assert_eq "variant_match true set on variant hit" "true" "$(echo "$OUT_VARIANT_CAMEL" | jq -r '.variant_match')"
assert_eq "filename with space preserved on variant hit" "$TMP/src/sub dir/ui flag.mjs:2" "$(echo "$OUT_VARIANT_CAMEL" | jq -r '.files[0]')"

OUT_VARIANT_UPPER=$("$SCAN" snake-const-flag "$TMP")
assert_eq "0 exact refs auto-detects SCREAMING_SNAKE from kebab" "1" "$(echo "$OUT_VARIANT_UPPER" | jq -r '.refs')"

# Exact hits should NOT add noisy variant_match when exact matches already exist
assert_eq "exact match omits variant_match" "false" "$(echo "$OUT" | jq -r 'has("variant_match")')"

# 6. Fixed-string regex metacharacters do not false-match
OUT_META=$("$SCAN" "v1.2+beta" "$TMP")
assert_eq "fixed-string ignores regex wildcard decoy" "1" "$(echo "$OUT_META" | jq -r '.refs')"

# 7. Leading hyphen flag name handled safely (--)
OUT_HYPHEN=$("$SCAN" "-legacy-flag" "$TMP")
assert_eq "leading hyphen flag handled safely" "1" "$(echo "$OUT_HYPHEN" | jq -r '.refs')"

# 8. Zero refs + JSON special chars
OUT_QUOTE=$("$SCAN" 'quote"flag' "$TMP")
echo "$OUT_QUOTE" | jq -e . >/dev/null
assert_eq "quote in flag name produces valid JSON" "0" "$(echo "$OUT_QUOTE" | jq -r '.refs')"

# 9. Cap at 20 files while reporting exact total refs
for i in $(seq 1 25); do
  echo 'flags.is_feature_enabled("noisy_flag")' >> "$TMP/src/noisy.py"
done
OUT_CAP=$("$SCAN" noisy_flag "$TMP")
assert_eq "noisy_flag reports full 25 refs" "25" "$(echo "$OUT_CAP" | jq -r '.refs')"
assert_eq "noisy_flag caps files array at 20" "20" "$(echo "$OUT_CAP" | jq -r '.files | length')"

# 10. Nonexistent directory fails loudly (never silently returns refs: 0)
if "$SCAN" signup_v2 "$TMP/does-not-exist" 2>/dev/null; then
  echo "FAIL: nonexistent dir should exit non-zero" >&2
  FAIL=$((FAIL + 1))
else
  echo "PASS: nonexistent dir fails loudly"
  PASS=$((PASS + 1))
fi

# 11. batch-scan accepts raw `flagsmith flag list --json` objects (including spaces & variants via prefilter!)
RAW_JSON='[{"feature":"signup_v2","enabled":true},{"feature":"unused_flag","enabled":false},{"feature":"camel_only_flag","enabled":true}]'
BATCH_OUT=$(printf '%s\n' "$RAW_JSON" | "$BATCH" "$TMP")
assert_eq "batch-scan raw objects line count" "3" "$(printf '%s\n' "$BATCH_OUT" | wc -l | tr -d ' ')"
assert_eq "batch-scan object 1 refs" "2" "$(printf '%s\n' "$BATCH_OUT" | sed -n '1p' | jq -r '.refs')"
assert_eq "batch-scan object 2 refs" "0" "$(printf '%s\n' "$BATCH_OUT" | sed -n '2p' | jq -r '.refs')"
assert_eq "batch-scan object 3 variant via prefilter" "1" "$(printf '%s\n' "$BATCH_OUT" | sed -n '3p' | jq -r '.refs')"

# 12. batch-scan fast path when zero files match any flag
ZERO_OUT=$(echo '["no_such_flag_alpha","no_such_flag_beta"]' | "$BATCH" "$TMP")
assert_eq "batch-scan all-zero fast path emits 2 lines" "2" "$(printf '%s\n' "$ZERO_OUT" | wc -l | tr -d ' ')"
assert_eq "batch-scan all-zero fast path item 2 refs=0" "0" "$(printf '%s\n' "$ZERO_OUT" | sed -n '2p' | jq -r '.refs')"

# 13. batch-scan accepts JSON string array, newline input, empty array, & rejects invalid object JSON
ARR_OUT=$(echo '["signup_v2","unused_flag"]' | "$BATCH" "$TMP")
assert_eq "batch-scan string array line count" "2" "$(printf '%s\n' "$ARR_OUT" | wc -l | tr -d ' ')"

NL_OUT=$(printf 'signup_v2\nunused_flag\n' | "$BATCH" "$TMP")
assert_eq "batch-scan newline input line count" "2" "$(printf '%s\n' "$NL_OUT" | wc -l | tr -d ' ')"

EMPTY_OUT=$(echo '[]' | "$BATCH" "$TMP")
assert_eq "batch-scan empty array produces no output" "" "$EMPTY_OUT"

if echo '[{"broken":' | "$BATCH" "$TMP" 2>/dev/null; then
  echo "FAIL: malformed JSON object input should exit non-zero" >&2
  FAIL=$((FAIL + 1))
else
  echo "PASS: malformed JSON object input fails loudly"
  PASS=$((PASS + 1))
fi

if echo '["signup_v2"]' | "$BATCH" "$TMP/does-not-exist" 2>/dev/null; then
  echo "FAIL: batch-scan nonexistent dir should exit non-zero" >&2
  FAIL=$((FAIL + 1))
else
  echo "PASS: batch-scan nonexistent dir fails loudly"
  PASS=$((PASS + 1))
fi

echo "---"
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
