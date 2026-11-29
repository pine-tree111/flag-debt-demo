---
name: flag-debt-sweeper
description: Audit Flagsmith for stale feature flags, remove dead conditional code from the codebase, open a cleanup PR, and archive retired flags. Use when technical debt from old flags is piling up and the team needs a clean sweep.
license: MIT
compatibility: Requires flagsmith CLI v2+, git, gh, jq, and grep or rg. Network access to Flagsmith API and git remote.
metadata:
  author: shafiul
  version: "1.2.0"
---

# Flag Debt Sweeper

Eliminate feature-flag debt in one pass: inventory active Flagsmith flags across environments, scan the codebase, classify stale flags, remove dead code on a branch, run tests, open a PR, verify CI, and archive retired flags — with human approval before every destructive step.

## Prerequisites

Verify CLI readiness (non-interactive):

```bash
command -v flagsmith >/dev/null || { echo "Install Flagsmith CLI v2+: https://github.com/Flagsmith/flagsmith-cli"; exit 1; }
flagsmith flag list --no-input --json --jq 'length' >/dev/null && echo "ready" || echo "Run: flagsmith login && flagsmith init"
```

Requires `flagsmith` v2+, `git`, `gh`, `jq`, and `rg` or `grep`.

## Safety rules

1. **Never touch protected flags** (`type == "multivariate"`, `segment_overrides > 0`, `identity_overrides > 0`, or `lifecycle_stage == "permanent"`) without explicit approval.
2. **Never auto-archive flags with live usage or remote refs:** `lifecycle_stage == "needs_monitoring"` (receiving active SDK traffic) or `code_references > 0` with `0` local refs must go to **`review`**.
3. **Never commit to the default branch.** Require a clean working tree and non-detached HEAD.
4. **Never archive a flag before its cleanup PR passes CI and is merged.**
5. **Always run tests after code edits.** Stop on failure; never silently delete failing tests.
6. **Wait for explicit human approval** before modifying code, pushing, or archiving/deleting flags.
7. **Never use `git add -A`.** Stage only files you explicitly edited (`git add -- <files...>`).
8. **Stop cleanly on API locks:** If Flagsmith returns `409 change_requests_enabled` or `400` dependency conflict, show the error verbatim instead of forcing edits.

## Workflow

> **Dry-run mode:** If asked for a dry run, complete Phases 1–3 and stop before creating any branch or editing files.

### Phase 1 · Discovery

#### Step 1 — Fetch active flag inventory once

Exclude already-archived features (`feature list` queries `?is_archived=false`, whereas `flag list` omits it) and strip prose `description` to minimize tokens:

```bash
ACTIVE=$(flagsmith feature list --no-input --json --jq '[.[].name]')
FLAG_INVENTORY=$(flagsmith flag list --no-input --json | jq -c --argjson a "$ACTIVE" '[.[] | select(.feature as $f | $a | index($f)) | {feature, enabled, type, value, segment_overrides, identity_overrides, code_references, lifecycle_stage}]')
printf '%s\n' "$FLAG_INVENTORY"
```

**Multi-environment check:** `flag list` reads the active environment only. List all project environments and inspect every other environment using its exact `api_key` (never an ambiguous name) before marking any flag `graduated` or `abandoned`:

```bash
flagsmith env list --no-input --json --jq '[.[] | {name, api_key}]'
flagsmith flag list --no-input -e "<ENV_API_KEY>" --json --jq '[.[] | {feature, enabled, value, segment_overrides, identity_overrides, lifecycle_stage}]'
```

Only classify `graduated` (all `enabled: true`) or `abandoned` (all `enabled: false`) when `enabled`, `value == null`, zero overrides, and non-guarded `lifecycle_stage` hold across **all** environments.

#### Step 2 — Scan codebase in one pass

Pipe `FLAG_INVENTORY` into `<SKILL_DIR>/scripts/batch-scan.sh` — zero duplicate API calls, single repo pre-filter, and automatic `camelCase`/`SCREAMING_SNAKE`/`kebab-case` variant fallback when exact matches are `0`:

```bash
printf '%s\n' "$FLAG_INVENTORY" | "<SKILL_DIR>/scripts/batch-scan.sh" .
```

Fallback if scripts are unavailable:

```bash
rg -FnH --no-heading --type-add 'src:*.{py,js,mjs,cjs,ts,mts,cts,tsx,jsx,astro,go,rb,java,kt,swift,rs,php,cs,vue,svelte,dart,ex,exs,scala,c,cpp,h,html,erb,hbs,tf,hcl}' -t src --glob '!**/flag-debt-sweeper/**' --glob '!**/.claude/**' --glob '!**/.cursor/**' --glob '!**/.gemini/**' --glob '!**/.agents/**' --glob '!**/SKILL.md' -- "FLAG_NAME" . | head -n 20
```

#### Step 3 — Guard experiments, overrides, and lifecycle signals

Using Step 1 data (0 extra CLI calls):
- `type == "multivariate"` → **`active`** (experiment/variant test — skip).
- `segment_overrides > 0` or `identity_overrides > 0` → **`active`** or **`review`**.
- `lifecycle_stage == "permanent"` → **`active`** (kill switch / permanent ops toggle).
- `lifecycle_stage == "needs_monitoring"` → **`review`** (0 local refs, yet active live SDK traffic elsewhere).
- `value != null` on a `standard` flag → **`review`** (Remote Config; inline literal only if approved).
- `refs == 0` locally while `code_references > 0` in Flagsmith → **`review`** (referenced in another repository).
- Note `lifecycle_stage == "new"` simply means no Code References scan or stale tag is present in Flagsmith — annotate `lifecycle: new` on `dead` candidates in Phase 3 so the human confirms they aren't unreleased WIP. Prioritize `to_remove` / `stale` when safe across environments.

Drill into one ambiguous flag only when needed:

```bash
flagsmith flag get FLAG_NAME --no-input --json --jq '{feature, enabled, value, segment_overrides, identity_overrides, code_references, lifecycle_stage, variants: (.variants // [] | length)}'
```

### Phase 2 · Classification

| Category | Condition | Action |
|---|---|---|
| **graduated** | `enabled: true` everywhere, `value == null`, 0 overrides, `refs > 0` | Unwrap conditional; keep enabled path |
| **dead** | `refs == 0` (exact + variants), `code_references == 0`, not `needs_monitoring` | Archive in Flagsmith (post-approval) |
| **abandoned** | `enabled: false` everywhere, 0 overrides, `refs > 0` | Remove dead conditional block |
| **active** | `multivariate`, overrides `> 0`, or `permanent` | **Skip — do not touch** |
| **review** | Mixed envs, Remote Config, `needs_monitoring`, or cross-repo refs | Flag for human decision |

### Phase 3 · Human review gate

Present the classification table and stop for explicit approval:

```text
Flag Debt Report
================
Graduated (unwrap conditional, keep enabled path):
  - signup_v2           -> 2 files, 4 refs
Dead (0 local/remote refs -> archive in Flagsmith):
  - old_pricing_test    -> 0 refs (lifecycle: to_remove)
Abandoned (remove dead feature code):
  - cancelled_feature   -> 1 file, 2 refs
Skipped / Needs Review:
  - checkout_ab_test    -> active: multivariate (experiment)
  - beta_api            -> active: 2 segment overrides
  - mobile_promo_v1     -> review: 0 local refs, lifecycle needs_monitoring

Proceed? Reply with approvals or adjustments.
```

*(Dry-run stops here.)*

### Phase 4 · Code cleanup

*(If only `dead` flags are approved with 0 code edits, skip Phase 4 and Step 7 and go directly to Step 8 confirmation.)*

#### Step 4 — Guard tree & create branch

```bash
[ -z "$(git status --porcelain)" ] || { echo "ERROR: Dirty tree — commit or stash first."; exit 1; }
BASE_BRANCH=$(git branch --show-current)
[ -n "$BASE_BRANCH" ] || { echo "ERROR: Detached HEAD — checkout a base branch first."; exit 1; }
git checkout -b "chore/sweep-stale-flags-$(date +%Y%m%d-%H%M%S)"
```

#### Step 5 — Surgical code edits

Track every edited path in `modified_files`. For each approved flag:
- **Graduated:** Unwrap the check and keep the enabled branch. Watch for negated conditions (`!flag` / `if not`) — keep the `else` path there. For `variant_match: true`, match the detected naming variant (`camelCase` / `SCREAMING_SNAKE`).
- **Abandoned:** Remove the disabled feature path (preserve fallback/negated branches that should run).
- **Cleanup:** Remove stale flag keys from `useFlags([...])`, unreferenced imports/helpers, stale test mocks for retired flags (with approval), and unused Flagsmith client setup if no flags remain.

#### Step 6 — Run tests

```bash
if command -v pnpm &>/dev/null && [ -f pnpm-lock.yaml ]; then pnpm test
elif command -v yarn &>/dev/null && [ -f yarn.lock ]; then yarn test
elif command -v npm &>/dev/null && [ -f package.json ]; then npm test
elif command -v uv &>/dev/null && [ -f pyproject.toml ]; then uv run pytest
elif [ -x .venv/bin/pytest ]; then .venv/bin/pytest
elif command -v pytest &>/dev/null; then pytest
elif command -v go &>/dev/null && [ -f go.mod ]; then go test ./...
elif command -v cargo &>/dev/null && [ -f Cargo.toml ]; then cargo test
elif command -v bundle &>/dev/null && [ -f Gemfile ]; then bundle exec rspec
else echo "No test runner detected — ask the human how to run tests."
fi
```

If tests fail: **stop**, report the failure, and offer `git checkout -- <files...>`.

### Phase 5 · Ship it

#### Step 7 — Commit, push, open PR, and verify CI

```bash
git add -- <modified_files...>
git commit -m "chore: sweep <COUNT> stale feature flags" -m "Graduated: <list> | Abandoned: <list> | Dead (to archive): <list>"
git push -u origin HEAD
gh pr create --base "$BASE_BRANCH" \
  --title "chore: sweep <COUNT> stale feature flags" \
  --body "## Flag Debt Cleanup
- **Graduated:** <list>
- **Abandoned:** <list>
- **Dead (archive post-merge):** <list>

### Verification
- Local test suite passes
- Archive listed flags in Flagsmith after CI passes and PR merges"
gh pr checks || true
```

#### Step 8 — Archive flags (post-merge only)

**Wait for CI checks and human confirmation that the PR is merged** (or explicit approval on `dead`-only sweeps):

```bash
flagsmith feature update FLAG_NAME --archive --no-input --json --jq '.name'
flagsmith feature list --no-input --json --jq '[.[].name]'
```

Last resort only (irreversible — explicit confirmation required):

```bash
flagsmith feature delete FLAG_NAME --yes --no-input
```

Report final summary:

```json
{"swept": N, "lines_removed": M, "pr": "<NUMBER_OR_NONE>", "archived": K, "remaining": R}
```

## Rollback

```bash
git log --oneline --merges -5
git revert --no-edit <merge_commit_sha>
gh pr create --title "revert: flag debt sweep" --body "Reverting due to: <reason>"
flagsmith feature update FLAG_NAME --unarchive --no-input --json --jq '.name'
```
