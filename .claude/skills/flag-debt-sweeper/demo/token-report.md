# Token Usage & Footprint Report

This document tracks the measured skill footprint and token-efficiency design of **Flag Debt Sweeper**.

## Measured skill footprint

| Artifact | Lines | Words | Bytes | Est. tokens (~4 B/tok) |
|---|---:|---:|---:|---:|
| [`SKILL.md`](../SKILL.md) | 213 | 1,470 | 10,327 | ~2,582 |

*Measured directly via `wc -l -w -c SKILL.md`.*

## Measured offline Discovery reduction benchmark

Measured against a synthetic 10-flag `flagsmith flag list --json` payload (with descriptions and 2 already-archived flags filtered out via `flagsmith feature list` + compact `jq -c` projection):

| Stage | Payload size | Est. tokens | Notes |
|---|---:|---:|---|
| Raw `flag list --json` | 3,629 B | ~907 | Includes prose `description` + archived flags |
| Filtered `FLAG_INVENTORY` | 1,267 B | ~316 | **65.1% reduction** (`jq -c`, archived flags excluded) |

## Token-efficiency techniques

1. **Active-only single API inventory**: Combines `flagsmith feature list` (which excludes archived flags via `?is_archived=false`) with `flagsmith flag list` in a single compact `jq -c` projection omitting verbose prose `description`.
2. **Free metadata pre-filtering**: `flag list --json` already exposes `type`, `segment_overrides`, `identity_overrides`, `code_references`, and `lifecycle_stage` (`permanent`, `needs_monitoring`, `new`, `stale`, `to_remove`), eliminating per-flag `flag get` calls in the common case.
3. **Single-pass prefilter + compact JSONL**: `batch-scan.sh` scans the repo once to narrow candidate files (`O(files)` instead of `O(flags * files)`), auto-checks naming variants only on 0-hit exact matches, emits `jq -cn` JSONL, and caps locations at 20 lines per flag.
4. **Quiet archival output**: `flagsmith feature update ... --archive --no-input --json --jq '.name'` prints a single name line per archived flag instead of full detail tables.

## Estimated phase budget (10-flag sweep)

*Note: Phase ranges below are projected estimates prior to a live Flagsmith Cloud run.*

| Phase | Est. tokens (in + out) | Notes |
|---|---|---|
| Skill load (`SKILL.md`) | ~2,582 | One-time context load |
| Discovery (inventory + `batch-scan.sh`) | ~900–1,800 | Filtered JSON + compact JSONL |
| Classification + human review table | ~800–1,200 | Single pass |
| Code cleanup (3–5 flags) | ~3,000–6,000 | Scales with diff size |
| Tests + PR + CI + archive | ~1,000–1,500 | `git`, `gh`, `--jq '.name'` |
| **Projected total** | **~8,300–13,100** | |

## How to measure your live demo run

- **Claude Code / Cursor**: Read the session token counter at completion.
- **API-based runners**: Sum `usage.input_tokens + usage.output_tokens`.

### Demo run log *(fill after live recording)*

- Date: ___
- Coding agent: ___
- Flags scanned: ___
- Flags cleaned / archived: ___
- Measured total tokens: ___
- Wall-clock duration: ___
