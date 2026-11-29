# flag-debt-demo

Minimal Python demo app used to record **Flag Debt Sweeper** (Track 04 — Toggle Wars 2026) end-to-end against Flagsmith Cloud.

## Flags used
- `signup_v2` (`graduated`) — enabled everywhere; unwrapped cleanly
- `cancelled_feature` (`abandoned`) — disabled everywhere; dead branch removed
- `old_pricing_test` (`dead`) — 0 code refs; archived post-merge
- `checkout_ab_test` (`multivariate`) — active experiment; untouched

## Local tests
```bash
uv run pytest
```
