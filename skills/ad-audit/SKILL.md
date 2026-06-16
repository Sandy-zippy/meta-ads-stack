---
name: ad-audit
description: >-
  Runs a deep, read-only health audit of an existing Meta (Facebook/Instagram)
  ad account by wrapping AgriciDaniel/claude-ads (250+ checks), then normalizes
  the findings into a machine-readable file the rest of the stack can build on.
  Use when the operator says "audit my ad account", "what is wrong with this
  account", "health check the campaigns", "find wasted spend", "check my pixel
  setup", or before building a new campaign on top of a messy account. Optional:
  the stack builds and runs without it. It never writes to the account. NOT for
  creating campaigns (use campaign-builder), monitoring a live campaign (use
  ad-watchdog), or executing fixes (use ad-optimizer).
---

# Ad Audit

A read-only diagnosis layer. It points the famous `AgriciDaniel/claude-ads`
audit (250+ checks, 6k+ stars) at your account, then translates its findings into
a structured file the rest of this stack consumes so the build starts clean and
avoids known mistakes.

This skill is optional. The Meta Ads Stack builds and runs end to end with
`ad-audit` absent. When present, its findings make `strategy-intel` and
`campaign-builder` smarter.

## Positioning (the loop this stack closes)

`claude-ads` audits brilliantly and hands you a to-do list you still execute by
hand. It diagnoses and stops. This stack wraps that audit AND closes the loop:
the findings flow into `strategy-intel` (so the proposed structure avoids the
mistakes it found) and `campaign-builder` (so the new build starts clean), and
real fixes are executed later through the human-gated `ad-optimizer`. Credit goes
to `claude-ads` for the diagnosis. The difference is what happens next.

## Inputs

| Input | Where it comes from | Required |
|---|---|---|
| Account reference | `config/accounts.yaml` (`account.ad_account_id`, `page_id`, `pixel_id`) | One of these |
| Pasted exports / screenshots | Operator paste (claude-ads is data-agnostic and can audit exports) | One of these |
| `claude-ads` install | Cloned/installed per the setup note below | Yes, to run |

Provide either a live account reference (read via the connected Meta MCP) or
pasted exports and screenshots. `claude-ads` works from either.

## Setup note: obtaining claude-ads

`ad-audit` is a thin wrapper. The actual 250+ checks live in the external
`claude-ads` project. Install it once:

```bash
# Public repo: https://github.com/AgriciDaniel/claude-ads
git clone https://github.com/AgriciDaniel/claude-ads.git ~/claude-ads
# Follow that repo's README for its own setup (its skill/prompt + any deps).
```

If `~/claude-ads` is not present, this skill stops with a clear message and the
clone command above. The rest of the Meta Ads Stack continues to function: its
findings are an optional input, never a hard dependency. Pin a known-good commit
if their repo changes in a way that breaks the wrapper.

## Tool-chain (exact order)

### 1. Confirm the dependency

Check that `claude-ads` is installed. If not, print the clone command from the
setup note and stop (read-only, nothing is created).

### 2. Gather the account data (read-only)

Either pull read-only account data via the connected Meta MCP (account structure,
campaigns/ad sets/ads, insights, pixel/dataset status) using `ads_get_*` and
`ads_insights_*` tools, or accept the operator's pasted exports and screenshots.
No write tool is ever called.

### 3. Run the claude-ads checks

Run `claude-ads`' 250+ checks against the gathered data. Its checks span account
hygiene, structure mistakes, wasted spend, audience overlap, creative fatigue,
and pixel/CAPI setup gaps.

### 4. Normalize the findings

Translate the raw output into the stack's canonical findings file. One object per
finding, with a stable shape so downstream skills can read it:

```json
{
  "audited": "2026-06-16T10:00:00Z",
  "account": "act_XXXXXXXXXX",
  "source": "meta-mcp",
  "findings": [
    {
      "check": "audience-overlap-high",
      "severity": "high",
      "area": "targeting",
      "finding": "Two active ad sets overlap 38% in audience, bidding against each other.",
      "fix": "Consolidate into one ad set or exclude the overlap."
    }
  ]
}
```

Field rules:

- `severity`: one of `high` | `medium` | `low`.
- `area`: short tag, for example `structure`, `targeting`, `creative`,
  `pixel`, `spend`, `hygiene`.
- `finding`: what is wrong, in plain language.
- `fix`: the recommended correction (advisory only, this skill does not apply it).

## Output / artifact

```
out/audit/<ts>-findings.json     normalized findings (schema above)
```

Plus a short human-readable summary (counts by severity, the top issues, and the
single highest-impact fix). The findings file is consumed by:

- `strategy-intel`: reads it to avoid proposing a structure that repeats the
  mistakes found here.
- `campaign-builder`: reads it so the new build starts clean.

## Gate

None. This skill is read-only diagnosis. It calls no write tool and changes
nothing in the account. The fixes it recommends are executed later, deliberately,
through the human-gated `ad-optimizer`.

## Acceptance (dry-run check)

1. Optionality: confirm `strategy-intel` and `campaign-builder` still complete
   their own acceptance checks with NO `out/audit/*` file present. The stack must
   not depend on this skill.
2. With `claude-ads` installed, run `ad-audit` once against a sample account or a
   pasted export. Confirm:
   - `out/audit/<ts>-findings.json` is produced and is valid JSON
     (`cat out/audit/*-findings.json | python3 -m json.tool` succeeds).
   - Every finding has `check`, `severity`, `area`, `finding`, and `fix`.
   - `strategy-intel` can read the file (point it at the findings and confirm it
     loads them without error).
   - No `ads_create_*`, `ads_update_*`, or `ads_activate_entity` call was made.
3. With `claude-ads` NOT installed, run `ad-audit` and confirm it stops with the
   clone command and writes nothing.

## Prerequisites

- `AgriciDaniel/claude-ads` cloned/installed (see setup note).
- Read access to the account via the connected Meta MCP, or pasted exports. See
  `docs/setup-guide.md`.
