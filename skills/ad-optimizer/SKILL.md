---
name: ad-optimizer
description: >-
  Executes ONLY the Meta (Facebook/Instagram) ad actions a human has explicitly
  approved from an ad-watchdog report. Pauses losers and scales winners by
  duplicate-then-+20% (never edits a live winner). Every write is business-hours
  gated and appended to an audit log. Use when the user says "execute the approved
  actions", "apply the watchdog report", "pause the ones I approved", "scale the
  winner", "run the optimizer", or replies APPROVE to a watchdog email. NOT for
  deciding what to change (use ad-watchdog), building new campaigns
  (use campaign-builder), or activating paused campaigns (activation is a separate
  deliberate human step, not this skill).
---

# Ad Optimizer (human-gated, audit-logged writes)

The only skill in the stack that changes a live account, and it is deliberately
constrained. It does not decide anything. It executes a short, explicit list of
actions a human approved from an `ad-watchdog` report, inside business hours, with
every write recorded to the audit log. If any guard fails, it refuses rather than
improvising.

Read `../ad-watchdog/references/kill-scale-rules.md` section 3 and 4 before
scaling: scale means duplicate-then-+20%, never edit a winner, never exceed +20%
per run.

## Inputs

- **Approved action list** (required): the subset of an `ad-watchdog`
  `out/watchdog/<ts>-actions.json` that a human has ticked for execution. Supply
  it as either (a) a path to a file containing the approved elements, or (b) an
  inline list of `{entity, action, reason}` objects the human selected. Each
  approved element MUST also exist in the original watchdog actions file (see
  Guards).
- **Source watchdog file** (required): the path to the original
  `out/watchdog/<ts>-actions.json` the approvals were drawn from, used to verify
  no approved action was invented or altered.
- `config/accounts.yaml` (required): reads `account.ad_account_id`,
  `account.currency`, and `account.business_hours` (`tz`, `start`, `end`).

If no approved list is supplied, stop. This skill never acts on the full watchdog
output; absence of explicit approval means do nothing.

## Tool-chain (exact ordered calls)

Run the guards first. If any guard fails, refuse the whole run (or the specific
action) and write nothing.

1. **Read config and check business hours.** Parse `business_hours` (`tz`,
   `start`, `end`). Compute the current hour in that timezone. If it is outside
   `[start, end)`, **refuse the entire run** and report "outside business hours
   ({tz} {start}-{end}); no writes performed." No partial execution.

2. **Validate the approved list against the source file.** Load the source
   `out/watchdog/<ts>-actions.json`. For each approved element, confirm an element
   with the same `entity` and `action` exists in the source file. If any approved
   element is not found, **refuse that action** (severity: hard) and report it as
   rejected: "not present in the source watchdog file." This blocks injected or
   hand-edited actions. Only `pause` and `scale` are executable; `hold` and
   `refresh` are reported as no-ops (refresh requires the creative pipeline, not
   this skill).

3. **Execute each approved, validated action in order.** The `ad_account_id` for
   write tools is the numeric id (strip `act_`). Resolve `entity_type`
   (`campaign`, `ad_set`, or `ad`) from the entity token.

   - **pause:** call
     `mcp__claude_ai_Facebook_MCP__ads_update_entity` with the entity id,
     `entity_type`, and `fields: {"status":"PAUSED"}`. Then append to the audit
     log (step 4).

   - **scale (duplicate-then-+20%, never edit the winner):**
     1. Read the budget-holding entity's current budget via
        `mcp__claude_ai_Facebook_MCP__ads_get_ad_entities` (field `daily_budget`
        or `lifetime_budget`; for a CBO winner the budget lives on the campaign,
        for an ABO winner on the ad set).
     2. Duplicate the winner to preserve its learning: clone an ad set with
        `mcp__claude_ai_Facebook_MCP__ads_create_ad_set` using
        `source_adset_id`, or clone an ad with
        `mcp__claude_ai_Facebook_MCP__ads_create_ad` using `source_ad_id`. The
        clone is created PAUSED by the API; leave it paused.
     3. Set the duplicate's budget to exactly `round(current_budget * 1.20)` in
        the account currency minor unit (cents/paise) via
        `mcp__claude_ai_Facebook_MCP__ads_update_entity`. Never compute more than
        +20%. Never edit the original winner's budget, copy, audience, or event.
     4. Append to the audit log (step 4). The new duplicate stays PAUSED;
        **activation is a separate deliberate human step**, not part of this run.

4. **Audit-log every write.** Immediately after each successful write, run the
   shared helper from the repo root:

   ```bash
   scripts/audit_log.sh <action> <entity> <reason>
   ```

   e.g. `scripts/audit_log.sh pause "act_XXXXXXXXXX/adset_123456" "CPL 42% over target"`.
   One append-only JSON line per write. If a write fails, log nothing for it and
   record it as failed in the summary.

This skill never calls `ads_activate_entity`. It pauses and duplicates and raises
budgets on paused duplicates only.

## Guards (refuse rather than improvise)

- **Business hours:** no writes outside `config.business_hours` for the account
  timezone. The whole run is refused, not partially executed.
- **Approval allowlist:** execute only actions present in the supplied approved
  list AND matched in the source watchdog file. Any action not in both is
  refused. The full watchdog file is never auto-executed.
- **+20% ceiling:** no scale write may exceed +20% of the current budget in a
  single run. Larger jumps reset learning and are forbidden.
- **Never edit a winner:** scaling is always duplicate-then-raise on the copy. The
  original winning entity is never edited (no budget bump in place, no copy or
  audience or event change).
- **Executable actions only:** only `pause` and `scale` write. `hold` and
  `refresh` are reported, never executed.

## Output

- An **execution summary**: per action, the entity, the action, executed /
  refused / failed, and for scales the old and new budget and the new duplicate's
  id (still PAUSED).
- The **audit-log lines** appended this run (echo them back so the human sees the
  record), pointing at the audit log path (`AUDIT_LOG_PATH` or the repo default).
- A closing note for any scale: "duplicate created PAUSED; activate it as a
  separate deliberate step when ready."

## Gate

**Runs only against the explicit approved-action list.** Approval is the gate.
This skill does not select actions, does not act on the full watchdog output, and
refuses anything outside the approved-and-source-matched set or outside business
hours.

## Acceptance (concrete dry-run)

Use a sandbox ad account, a source `out/watchdog/<ts>-actions.json`, and an
approved subset. Confirm all three cases:

1. **Approved pause, inside business hours.** Approve one `pause` action and run
   with the local clock inside the account's business-hours window. Confirm: the
   sandbox entity flips to PAUSED via `ads_update_entity`, and exactly one new
   line is appended to the audit log with the matching `action`, `entity`, and
   `reason` (verify with `tail -n1` on the audit log).
2. **Outside business hours.** Set the window so the current time is outside it
   (or run with a clock outside the window) and re-run the same approval. Confirm:
   the skill refuses, performs zero writes, and appends zero audit lines.
3. **Action not in the approved/source list.** Pass an action whose `entity` or
   `action` does not appear in the source watchdog file. Confirm: the skill
   refuses that action with "not present in the source watchdog file" and does not
   write it.

Also confirm a `scale` dry-run duplicates the winner (new entity id returned,
created PAUSED), sets the duplicate's budget to exactly the current budget times
1.20, never edits the original, and never activates the duplicate.
