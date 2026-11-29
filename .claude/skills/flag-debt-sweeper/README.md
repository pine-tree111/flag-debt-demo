# Flag Debt Sweeper

> An [Agent Skill](https://agentskills.io) that audits Flagsmith for stale feature flags, removes dead conditional code from your codebase, opens a cleanup PR, verifies CI, and archives retired flags — a complete flag-debt elimination workflow.

**Track 04 — Flagsmith Agent Skills** · [Toggle Wars Hackathon 2026](https://www.wemakedevs.org/hackathons/flagsmith)

---

## Quickstart

```bash
# 1. Copy into your project's skills directory
mkdir -p your-project/skills
cp -r flag-debt-sweeper your-project/skills/

# 2. Ask your coding agent:
#    "Sweep the stale feature flags in this project"
#    (or: "Do a dry run of flag debt cleanup — just show me the report")
```

One prompt takes you from Flagsmith inventory to a tested PR and archived flags — with human approval before every destructive change.

## Why this skill

Teams stop shipping behind feature flags when old conditionals pile up and nobody wants to manually audit Flagsmith, grep every service, untangle dead `if/else` branches, run tests, open PRs, watch CI, and archive flags. **Flag Debt Sweeper** turns a multi-tool chore into one guided, safe conversation.

## How it works

```mermaid
flowchart LR
  A["1. Discovery\nfeature + flag list + batch-scan.sh"] --> B["2. Classify\ngraduated | dead\nabandoned | active | review"]
  B --> C["3. Human Gate\napprove / adjust\n(dry-run stops)"]
  C --> D["4. Cleanup\nbranch + edit + test"]
  D --> E["5. Ship\npush + PR + CI + archive"]
```

### Flag classifications

| Category | Condition | Agent action |
|---|---|---|
| **graduated** | `enabled: true` across checked envs, `value: null`, no overrides, has code refs | Unwrap conditional; keep enabled branch |
| **dead** | 0 local/remote refs (exact + case variants), not `needs_monitoring`/`new` | Archive in Flagsmith (post-approval) |
| **abandoned** | `enabled: false` across checked envs, no overrides, has code refs | Remove dead conditional block |
| **active** | `type: "multivariate"`, overrides `> 0`, or `lifecycle_stage: "permanent"` | **Skip — never touch** |
| **review** | Mixed env states, `value != null`, `needs_monitoring`, `new`, or `code_references > 0` elsewhere | Flag for human decision |

## Installation

Copy `flag-debt-sweeper/` into your agent's skill directory:

| Agent | Install path |
|---|---|
| [Agent Skills standard](https://agentskills.io) | `skills/flag-debt-sweeper/` |
| Claude Code | `.claude/skills/flag-debt-sweeper/` |
| Cursor | `.cursor/skills/flag-debt-sweeper/` |
| Antigravity | `.gemini/antigravity/skills/flag-debt-sweeper/` |

## Usage

```text
> "Sweep the stale feature flags in this project."
> "Find and clean up old feature flags we're not using anymore."
> "Do a dry run of flag debt cleanup — just show me the report."
```

Workflow:
1. Fetch active features (`flagsmith feature list`) + environment flag state (`flagsmith flag list --no-input --json`), stripping `description` and already-archived flags
2. Pipe `FLAG_INVENTORY` into `scripts/batch-scan.sh` (single repo pre-filter + auto `camelCase`/`SCREAMING_SNAKE`/`kebab-case` variant check + compact JSONL)
3. Check other project environments by exact `api_key` (`flagsmith env list` + `flagsmith flag list -e <ENV_API_KEY>`)
4. Guard `multivariate` experiments, overrides, `permanent`, `needs_monitoring` (active SDK traffic elsewhere), `new`, and cross-repo `code_references > 0`
5. Present the report and wait for human approval *(dry-run stops here; `dead`-only sweeps skip Phase 4/PR and confirm archival)*
6. Verify a clean git tree, create `chore/sweep-stale-flags-*` branch, remove dead branches, and run tests
7. Stage only edited files (`git add -- ...`), push, open a PR with `gh pr create`, and check CI (`gh pr checks`)
8. After merge, archive flags via `flagsmith feature update <flag> --archive`

## Safety

| Guard | Detail |
|---|---|
| 🛡️ Experiment & override guard | `multivariate` flags, segment/identity overrides, and `permanent` lifecycle flags are skipped |
| 📡 Live-traffic & cross-repo guard | Flags marked `needs_monitoring`, `new`, or `code_references > 0` in Flagsmith go to `review` instead of `dead` |
| 🗄️ Active-feature filter | Excludes already-archived flags via `feature list` before scanning |
| 🌍 Multi-environment aware | Checks all project environments by `api_key` (`enabled`, `value`, overrides, `lifecycle_stage`) |
| 🚫 Dirty-tree & detached-HEAD guard | Refuses to start with uncommitted changes or detached HEAD; skips branch/PR for `dead`-only sweeps |
| 🔀 Branch-only & surgical staging | Creates feature branch; stages only modified files (`git add -- <files...>`, never `git add -A`) |
| ✅ Test & CI gated | Runs `pnpm`/`yarn`/`npm`/`uv run pytest`/`pytest`/`go test`/`cargo test`/`rspec`; checks `gh pr checks` |
| 👤 Human-in-the-loop | Waits for explicit confirmation before code edits, PR creation, and flag archival |
| ↩️ Archive-first & reversible | Uses `feature update --archive` (`--unarchive` to restore); stops cleanly on `409` change requests or `400` dependencies |

## Token efficiency

- `SKILL.md` is **213 lines** (10,327 bytes / ~2,582 tokens), compliant with the [agentskills.io specification](https://agentskills.io/specification)
- Measured Discovery reduction: **65.1% smaller** on a 10-flag fixture (3,629 B raw → 1,267 B filtered `jq -c`, archived flags removed)
- `flag list` already supplies `type`, `segment_overrides`, `identity_overrides`, `code_references`, and `lifecycle_stage` — avoiding per-flag `flag get` calls
- `batch-scan.sh` walks the tree once to pre-filter candidate files, checks case variants automatically on 0-hit exact searches, emits compact `jq -cn` JSONL, and caps file locations at 20 per flag

See [`demo/token-report.md`](demo/token-report.md) for measured footprint details.

## Examples & verification

| File | Purpose |
|---|---|
| [`examples/before-and-after.jsx`](examples/before-and-after.jsx) | React cleanup example (graduated + abandoned + active multivariate) |
| [`examples/before-and-after.py`](examples/before-and-after.py) | Python/Flask cleanup example |
| [`examples/sample-run.md`](examples/sample-run.md) | Sample `flagsmith` CLI v2 inventory, variant-matched scan, and `needs_monitoring` guard |
| [`tests/test-scripts.sh`](tests/test-scripts.sh) | Offline regression test suite (32 assertions) |

Run the offline verification suite:

```bash
./tests/test-scripts.sh
```

## Project structure

```text
flag-debt-sweeper/
├── SKILL.md                        # Agent instructions (213 lines)
├── scripts/
│   ├── _scan-common.sh             # Shared exclusions, extensions, variant & search helper
│   ├── scan-flag-usage.sh          # Fixed-string + variant scanner -> compact JSON
│   └── batch-scan.sh               # Single-pass prefiltered batch scanner -> JSONL
├── tests/
│   └── test-scripts.sh             # Offline regression suite (32 checks)
├── examples/
│   ├── before-and-after.jsx        # React example
│   ├── before-and-after.py         # Python example
│   └── sample-run.md               # Sample CLI v2 run
├── demo/
│   └── token-report.md             # Measured footprint & offline benchmark
├── .gitignore
├── README.md
└── LICENSE                         # MIT
```

## Tools chained

| Tool | Used for |
|---|---|
| `flagsmith` CLI v2+ | `feature list`, `flag list`, `flag get`, `env list`, `feature update --archive/--unarchive`, `feature delete --yes` |
| `rg` / `grep` + `jq` | Single-pass codebase scan (`batch-scan.sh`) & JSON filtering |
| `git` | Clean-tree/HEAD guard, branch creation, surgical staging, commit, push, revert |
| `gh` | PR creation (`gh pr create`) & CI status check (`gh pr checks`) |

## Contributing

Designed for the [official Flagsmith skills ecosystem](https://github.com/Flagsmith):
1. Fork and branch from `main`
2. Run `./tests/test-scripts.sh` after any script or `SKILL.md` edit
3. Keep `SKILL.md` under 250 lines to preserve token efficiency
4. Add language patterns under `examples/`

## License

MIT — see [LICENSE](LICENSE).

---

Built for [Toggle Wars: The Flagsmith Experimentation Hackathon](https://www.wemakedevs.org/hackathons/flagsmith) · Track 04: Flagsmith Agent Skills
