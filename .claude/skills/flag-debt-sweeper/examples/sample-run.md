# Example: Flag inventory and classification output

This shows the complete agent workflow using the exact `flagsmith` CLI v2 JSON schema.

## Step 1 — Active flag inventory (`feature list` filter + `flag list --json`)

After filtering out already-archived features via `flagsmith feature list` and stripping prose `description`:

```json
[
  {"feature":"signup_v2","enabled":true,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":3,"lifecycle_stage":"stale"},
  {"feature":"dark_mode","enabled":true,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":2,"lifecycle_stage":"live"},
  {"feature":"old_pricing_test","enabled":false,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":0,"lifecycle_stage":"to_remove"},
  {"feature":"legacy_mobile_banner","enabled":true,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":0,"lifecycle_stage":"needs_monitoring"},
  {"feature":"cancelled_feature","enabled":false,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":4,"lifecycle_stage":"stale"},
  {"feature":"checkout_ab_test","enabled":true,"type":"multivariate","value":"control","segment_overrides":0,"identity_overrides":0,"code_references":3,"lifecycle_stage":"live"},
  {"feature":"beta_api","enabled":true,"type":"standard","value":null,"segment_overrides":2,"identity_overrides":0,"code_references":1,"lifecycle_stage":"live"},
  {"feature":"kill_switch_pay","enabled":false,"type":"standard","value":null,"segment_overrides":0,"identity_overrides":0,"code_references":2,"lifecycle_stage":"permanent"}
]
```

## Step 2 — Codebase scan (`batch-scan.sh` compact JSONL output)

```jsonl
{"flag":"signup_v2","refs":7,"files":["src/pages/Pricing.jsx:14","src/pages/Pricing.jsx:28","src/hooks/useSignup.ts:5"]}
{"flag":"dark_mode","refs":2,"files":["src/theme/ThemeProvider.tsx:22","src/theme/ThemeProvider.tsx:35"],"variant_match":true}
{"flag":"old_pricing_test","refs":0,"files":[]}
{"flag":"legacy_mobile_banner","refs":0,"files":[]}
{"flag":"cancelled_feature","refs":4,"files":["src/pages/Pricing.jsx:42","src/pages/Pricing.jsx:50","src/components/BetaBanner.tsx:8","src/components/BetaBanner.tsx:15"]}
{"flag":"checkout_ab_test","refs":3,"files":["src/pages/Pricing.jsx:58","src/checkout/CheckoutRouter.tsx:12","src/checkout/CheckoutRouter.tsx:18"]}
{"flag":"beta_api","refs":1,"files":["src/api/client.ts:44"]}
{"flag":"kill_switch_pay","refs":2,"files":["src/payments/gateway.ts:19","src/payments/gateway.ts:41"]}
```

## Classification result

| Flag | Category | Reason |
|---|---|---|
| `signup_v2` | **graduated** | Enabled in all checked envs, 7 code refs, 0 overrides, `stale` |
| `dark_mode` | **graduated** | Enabled in all checked envs, 2 refs via `darkMode` (`variant_match: true`), 0 overrides |
| `old_pricing_test` | **dead** | 0 local/remote refs, `lifecycle_stage: "to_remove"` — safe to archive |
| `legacy_mobile_banner` | **review** | 0 local refs, **but `needs_monitoring`** (active SDK traffic elsewhere — do not auto-archive) |
| `cancelled_feature` | **abandoned** | Disabled in all checked envs, 4 code refs, 0 overrides |
| `checkout_ab_test` | **active** | `multivariate` type (experiment) — skipped |
| `beta_api` | **active** | `segment_overrides: 2` — skipped |
| `kill_switch_pay` | **active** | `lifecycle_stage: "permanent"` — skipped |

## Final JSON summary

```json
{"swept": 4, "lines_removed": 42, "pr": "187", "archived": 4, "remaining": 4}
```
