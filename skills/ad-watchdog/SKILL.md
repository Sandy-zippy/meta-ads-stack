---
name: ad-watchdog
description: >-
  Reads a live Meta (Facebook/Instagram) ad account and produces a report plus a
  ranked, machine-readable list of proposed actions (pause, scale, hold, refresh)
  using the 50-events-per-week learning math and kill/scale thresholds. Report
  only; it never writes to the account. Use when the user says "check my ads",
  "watchdog", "what should I pause or scale", "review account performance",
  "weekly ad review", "is this ad set a loser", "kill or scale report", or when
  the weekly-watchdog cron runs. Also for symptoms like CPL spiking, frequency
  climbing, CTR collapsing, or CPM rising. Output is consumed by ad-optimizer
  AFTER a human approves a subset. NOT for executing changes (use ad-optimizer),
  building campaigns (use campaign-builder), or making creatives
  (use ad-creative-engine).
---

# Ad Watchdog (report + propose, never writes)

The monitor in the stack. It pulls insights, applies the kill/scale rulebook, and
hands back a human-readable report and a machine-readable action list. It performs
**zero writes**: no pause, no budget change, no activation. Every action it names
is a proposal a human must approve before `ad-optimizer` touches the account.

Load `references/kill-scale-rules.md` before judging anything. That file holds the
50-events math and every threshold; this skill is just the engine that applies it.

## Inputs

- `config/accounts.yaml` (required): reads `account.ad_account_id`,
  `account.currency`, `targets.optimization_event`, and `targets.target_cpl`.
- Date range (optional): a `date_preset` such as `last_7d` (default) or a
  `time_range` `{since, until}`. The cron passes the last 7 days.

If `config/accounts.yaml` is missing, stop and tell the user to copy
`config/accounts.example.yaml` and complete the setup guide. Do not guess an
account id.

## Tool-chain (exact ordered calls)

All calls are read-only. The `ad_account_id` for these tools is the numeric id
(strip the `act_` prefix from config).

1. **Read config.** Parse `config/accounts.yaml` for `ad_account_id`, `currency`,
   `optimization_event`, `target_cpl`. Resolve the date range (default
   `date_preset: last_7d`).

2. **Verify field names.** Call
   `mcp__claude_ai_Facebook_MCP__ads_get_field_context` to confirm the metric
   field names available for this account before requesting them (field
   availability varies by account and objective).

3. **Pull insights at each level (campaign, then ad set, then ad).** Call
   `mcp__claude_ai_Facebook_MCP__ads_get_ad_entities` three times, once per
   `level` in this order: `campaign`, `adset`, `ad`. For each call pass the date
   range (`date_preset` or `time_range`) and request, at minimum, these `fields`:
   `id`, `name`, `spend`, `impressions`, `reach`, `frequency`, `cpm`, `cpc`,
   `ctr`, plus the result/cost-per-result fields for your optimization event
   (`results`, `cost_per_result`, or the `actions` / `cost_per_action_type`
   breakdown for the configured event). Sort descending by `spend` so the
   highest-spend entities surface first.

4. **Pull week-over-week trend for decay signals.** Call
   `mcp__claude_ai_Facebook_MCP__ads_insights_performance_trend` with
   `analysis_level: ADSET` (then `AD`) and `analysis_metric: CTR`, then again with
   `analysis_metric: CPM`. Use the trend direction to compute CTR decay (>30% drop)
   and CPM rise (>25% rise) week over week. These cannot be read from a single
   snapshot.

5. **Compute the learning gate per ad set.** For each ad set, estimate
   `weekly_events = (daily_spend * 7) / cost_per_event` from the window data.
   Mark each entity learning-ready (>= 50 events) or learning (< 50). Entities
   that have not cleared 50 events get `hold` or `refresh` only; the kill/scale
   CPL rules do not apply to them. See section 1 of the rules file.

6. **Apply the rulebook and rank.** For each learning-ready entity, evaluate the
   threshold table in `references/kill-scale-rules.md` top to bottom; the first
   matching row sets the action and severity. Rank the final list by severity
   (`high` before `medium` before `low`), then by spend within a severity so the
   most expensive problems lead.

7. **Write outputs.** Emit the markdown report to the session and write
   `out/watchdog/<ts>-actions.json` (see Output). `<ts>` is a UTC timestamp,
   e.g. `2026-06-16T0900Z`.

This skill must never call `ads_update_entity`, `ads_activate_entity`,
`ads_create_*`, or any other write tool. If a step seems to require a write, stop
and report instead.

## Output

Two artifacts:

### 1. Markdown report (to the session, and emailed by the cron)

- A one-line headline: counts of proposed pause / scale / refresh / hold.
- A table per level (campaign, ad set, ad) of the entities that triggered a rule,
  showing name, spend, CPL vs target, frequency, CTR trend, CPM trend, the
  matched action, the reason, and severity.
- A short "watch list" of entities still in learning (under 50 events) that should
  simply be left alone for now.
- A closing line stating that nothing was changed and that execution requires a
  human-approved `ad-optimizer` run.

### 2. Machine-readable `out/watchdog/<ts>-actions.json`

A JSON array. Each element MUST contain these keys:

```json
[
  {
    "entity": "act_XXXXXXXXXX/adset_123456",
    "action": "pause",
    "reason": "CPL 42% over target after 60 events (learning-ready)",
    "severity": "high"
  },
  {
    "entity": "act_XXXXXXXXXX/adset_789012",
    "action": "scale",
    "reason": "CPL 48% of target, hero, frequency 1.9, CTR stable",
    "severity": "high"
  }
]
```

- `entity`: `<ad_account_id>/<entity_id>` so `ad-optimizer` can resolve it
  unambiguously. Include the entity level in the id token (`adset_`, `ad_`,
  `campaign_`) so the optimizer knows the `entity_type`.
- `action`: one of `pause`, `scale`, `hold`, `refresh`.
- `reason`: human-readable, citing the metric and threshold that fired.
- `severity`: `high`, `medium`, or `low`.

The optimizer reads ONLY the subset of this file a human has approved. The
watchdog writing this file is not approval; it is a proposal.

## Gate

**NONE.** This skill is read-only and never modifies the account. It writes only
local files (the report and `out/watchdog/<ts>-actions.json`). There is no
human-approval gate because there is nothing to approve at this stage; approval
happens between this skill and `ad-optimizer`.

## Acceptance (concrete dry-run)

Run against a sandbox or real account that has one clearly over-target ad set and
one clear hero, for `date_preset: last_7d`. Confirm all of the following:

1. The skill calls only read tools (`ads_get_field_context`,
   `ads_get_ad_entities` x3 levels, `ads_insights_performance_trend`). Grep the
   session: no `ads_update_entity`, `ads_activate_entity`, or `ads_create_*`
   appears.
2. The markdown report ranks the over-target ad set as `pause` (severity high)
   and the hero as `scale` (severity high), with reasons that cite CPL vs target.
3. A file `out/watchdog/<ts>-actions.json` exists, parses as JSON, and every
   element has exactly the keys `entity`, `action`, `reason`, `severity` with
   `action` in {pause, scale, hold, refresh}.
4. Any ad set with fewer than 50 events in the window appears as `hold` (not
   `pause` or `scale`), proving the learning gate is honored.
5. The account is unchanged: re-pull insights and confirm statuses and budgets
   match the pre-run state.
