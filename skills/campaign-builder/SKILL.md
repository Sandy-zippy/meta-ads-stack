---
name: campaign-builder
description: >-
  Builds the standard 3-tier Meta (Facebook/Instagram) campaign hierarchy (ABO
  testing, CBO scaling, retargeting) from approved creatives plus an approved
  structure proposal, via the Meta MCP, in strict order and entirely PAUSED, then
  read-back verifies every targeting and budget field against the spec. Use when
  someone says "build the campaign", "launch these creatives", "set up the 3-tier
  structure", "deploy the approved structure", "create the ad sets and ads",
  "spin up the testing campaign". Carries the 50-events-per-week learning math and
  the learning-phase reset rules. Activation is a separate human step this skill
  never performs. NOT for deciding the structure (use strategy-intel), NOT for
  making creatives (use ad-creative-engine), NOT for monitoring or optimizing a
  live account (use ad-watchdog / ad-optimizer).
---

# campaign-builder

Take approved creatives, an approved structure proposal, and the account config,
and build the 3-tier campaign hierarchy through the Meta MCP. Everything is
created PAUSED. Nothing spends. The build ends with a read-back verification table
and a hand-off for a deliberate, separate human activation step.

The structure logic here is genericized media-buyer practice. The numbers come
from `config/accounts.yaml`, not from this file. Ship neutral; never hardcode an
account, pixel, or page id.

## Prerequisites (refuse to build if unmet)

- An **approved structure proposal** exists (`out/intel/<ts>-structure-proposal.md`
  from `strategy-intel`, signed off by a human).
- An **approved creative batch** exists (`out/creatives/<batch>/manifest.json`
  from `ad-creative-engine`, with the angle/copy/cta/size/path per creative).
- `config/accounts.yaml` is filled.
- **Pixel + CAPI verified** per `docs/setup-guide.md` section 4 (Test Events shows
  a clean, deduplicated optimization event). If you cannot confirm the pixel and
  CAPI are firing, STOP and say so. Do not build on a dead signal.

If any prerequisite is missing, do not call a single write tool. Report what is
missing and stop.

## Inputs

- Approved creatives: `out/creatives/<batch>/manifest.json` (Task: ad-creative-engine).
- Approved structure: `out/intel/<ts>-structure-proposal.md` (Task: strategy-intel).
- `config/accounts.yaml` - `account.*`, `targets.*`, `geo.*`. Every `${...}` in
  `references/structure-templates.md` is filled from here.
- Optional: `out/audit/*-findings.json` (ad-audit) - build clean around any
  flagged mistake.

## The structure being built

Three campaigns, per `references/structure-templates.md`:

- **Tier 1, ABO testing** - one creative per ad set, equal budget per ad set
  (`targets.test_budget_per_adset`), 3-5 ad sets, kill bottom 2 around day 3.
- **Tier 2, CBO scaling** - graduated winners, 1-3 ad sets, 3-5 creatives per ad
  set, campaign-level budget (`targets.scale_budget_start`), +20% per 3-4 days.
- **Tier 3, retargeting** - engagers 90d, visitors 180d, leads-not-bought 180d;
  custom audiences >= 1,000 users; expansion OFF.

Build only the tiers the approved proposal calls for. A first launch is usually
Tier 1 alone; Tiers 2 and 3 follow once there are winners and warm pools.

## The 50-events-per-week math (gate before you build)

Every ad set needs roughly 50 optimization events per 7 days to exit the learning
phase. Before building, run the check in the account currency:

```
weekly_events = (daily_budget_per_adset x 7) / expected_cost_per_event
```

If `weekly_events < 50`, do not build as specified. Fix it first by one of:

1. raise the ad-set budget until `budget x 7 / cost-per-event >= 50`,
2. move the optimization event up-funnel (e.g. Lead -> Form Start -> Landing Page
   View) so events are cheaper and more frequent, or
3. consolidate ad sets so each gets enough spend.

Reference table (interpret in your account currency; "event" = the optimization
event):

| Cost per event (relative) | Min daily budget per ad set | Target weekly events | Learning duration |
|---|---|---|---|
| low (micro-conversions, cheap leads) | ~7x cost-per-event | 50-100 | 5-7 days |
| medium (qualified leads, low-ticket) | ~7-10x cost-per-event | 25-50 | 7-10 days |
| high (high-ticket, bookings) | ~7-13x cost-per-event | 10-25 | 10-14 days |
| very high (enterprise, luxury) | move the event up-funnel before launch | n/a | will not exit |

State the math in the build report. If it does not clear 50, say which fix you
applied.

## What resets the learning phase (the build must respect this)

| Action | Resets learning? | Build implication |
|---|---|---|
| Budget increase > 20% | YES | Scale step is +20% per 3-4 days, never more |
| Budget increase <= 20% | NO | The allowed scale dial |
| Adding a creative to an existing ad set | YES | Duplicate the ad set instead |
| Editing copy/headline on an existing ad | YES | Even one character. Duplicate. |
| Changing audience/targeting | YES | Duplicate, do not tweak |
| Changing bid strategy | YES | Avoid post-launch |
| Changing the optimization event | YES (catastrophic) | Relaunch instead of editing |
| Brief pause/unpause | minimal | Tolerated |

This is why the build creates everything correctly the first time and PAUSED:
post-launch edits are expensive, so get it right at create.

## Tool-chain (exact order, every entity PAUSED)

Each step consumes IDs returned by the previous. Use the Meta MCP write tools
(first-party `ads_*` tools, or the pipeboard equivalents per `docs/setup-guide.md`).
Do not reorder.

1. **`ads_create_campaign`** - objective, `buying_type: AUCTION`, bid strategy,
   and (for CBO tiers) campaign budget, from the spec. `status: PAUSED`, always.
   Capture the returned campaign id.

2. **`ads_create_custom_audience`** (retargeting tier only) - create
   engagers/visitors/leads-not-bought audiences first, so the ad set can reference
   them. Each must be >= 1,000 users.

3. **`ads_create_ad_set`** - once per ad set in the spec. Copy targeting VERBATIM
   from `references/structure-templates.md` as filled from config, especially:
   - `location_types` = `${geo.location_types}` (never `travel_in` alone),
   - `advantage_audience` = `${geo.advantage_audience}` (0 for geo-locked),
   - geo radius/center, age range, `promoted_object.pixel_id` +
     `custom_event_type` = `${targets.optimization_event}`,
   - budget in the currency's MINOR unit (config value x 100). ABO: budget on the
     ad set. CBO: no ad-set budget (it lives on the campaign).
   `status: PAUSED`. Capture each ad-set id.

4. **`ads_create_creative`** - once per ad, from the manifest's `object_story_spec`
   (`page_id`, `link_data` with the UTM-tagged link, image, headline, description,
   CTA). No em dashes in any copy. Capture each creative id.

5. **`ads_create_ad`** - link each creative to its ad set. `status: PAUSED`.
   Capture each ad id.

6. **Read-back verify** - pull every created entity back (via the MCP's
   get/insights-by-id tools, e.g. `ads_get_ad_entities` / `ads_insights_*`) and
   confirm against the spec using the table in
   `references/structure-templates.md`:
   - all statuses PAUSED,
   - geo radius + `custom_locations` center,
   - `location_types`,
   - `advantage_audience`,
   - budgets (minor-unit, ABO on ad set / CBO on campaign),
   - `optimization_event` (`promoted_object.custom_event_type`) + pixel id,
   - attribution window,
   - full UTM template on both the `link` and the CTA `value.link`.
   Report any diff. Do not paper over a mismatch.

## Output

- The created entity IDs (campaign, ad sets, creatives, ads), grouped by tier.
- A **verification table** (field, expected, actual, match?) covering geo,
  location_types, advantage_audience, budgets, optimization_event, UTMs, and
  PAUSED status for every entity.
- The 50-events-per-week math, with any fix applied.
- A clear statement that everything is PAUSED and not yet active.

## Gate

Activation is a SEPARATE, deliberate human step. This skill never calls
`ads_activate_entity`. After read-back passes and a human has reviewed every ad
preview across placements (open Ads Manager in a browser), the human activates,
in business hours, as its own action. Until then, the campaign spends nothing.

Launch checklist before any human activation:

- [ ] Objective matches funnel stage.
- [ ] Pixel + CAPI verified end-to-end, deduplicated (Test Events shows both sources).
- [ ] Audience 1-5M for cold prospecting, or correctly geo-locked.
- [ ] `daily_budget x 7 / expected cost-per-event >= 50` per ad set.
- [ ] Single-creative ads in the testing campaign.
- [ ] UTMs on every link.
- [ ] `location_types` = config for local; never `travel_in` alone.
- [ ] `advantage_audience` set intentionally (OFF for geo-locked).
- [ ] All three sizes if cross-placement: 1080x1350, 1080x1080, 1080x1920.
- [ ] Status PAUSED on every entity at create.
- [ ] No-touch window planned: ~7 days post-activation unless an emergency (pixel
      broken, ads disapproved).
- [ ] No em dashes in any primary text, headline, or description.

## Acceptance (dry-run, sandbox account)

Against a SANDBOX ad account, with a fake approved batch + approved proposal:

- The skill builds a 3-tier (or proposal-specified) structure with every entity
  PAUSED.
- The read-back table matches the templates field-for-field (geo, location_types,
  advantage_audience, budgets, optimization_event, UTMs).
- The 50-events-per-week math is shown.
- The skill does NOT call `ads_activate_entity` and reports activation as a
  separate human step.
- Genericization holds: no real account/pixel/page IDs anywhere in the output.
