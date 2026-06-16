---
name: strategy-intel
description: >-
  Learns the CURRENT Meta (Facebook/Instagram) campaign structure at build time by
  synthesizing across multiple top performance marketers, then cross-checks the
  synthesized rules against this account's own performance data, and proposes a
  structure for human approval. Use when you are about to build or rebuild a Meta
  campaign and want today's best-practice structure rather than a stale playbook,
  or when someone says "what campaign structure should I use", "is ABO or CBO
  current", "pull the latest Meta ads structure", "what are the top media buyers
  doing now", "refresh the strategy before we build". Runs fresh every time (no
  persisted playbook). NOT for building the campaign (use campaign-builder), NOT
  for producing creatives (use ad-creative-engine), NOT for monitoring a live
  account (use ad-watchdog).
---

# strategy-intel

Pull current Meta campaign-structure guidance from the top performance operators
at build time, synthesize it across multiple independent sources, cross-check it
against this account's own history, and propose a structure a human approves
before `campaign-builder` runs.

This skill is on-demand and disposable. There is no saved playbook to drift out
of date. Each build runs a fresh scrape and logs that synthesis to the build
record. The point is to never ship last quarter's structure into this quarter's
auction.

## Core principle

Three top buyers saying X, with this account's live CPL agreeing, beats one viral
tweet. Never build a structure on a single guru. When sources disagree, surface
the conflict in the proposal, do not silently average it or pick a favorite. The
human decides; this skill informs.

## Inputs

- `offer` - what is being advertised (the offer/product/service).
- `vertical` - the niche (e.g. lead-gen education, e-comm DTC, B2B SaaS, local
  services). Drives the search queries and how source advice is weighted.
- `config/accounts.yaml` - read `targets` (optimization_event, target_cpl,
  budgets), `geo`, and `account.currency` so the proposal is in the account's
  real numbers, not generic ones.
- Optional: `out/watchdog/*.json` - this account's own `ad-watchdog` history, if
  it exists. Used to reality-check the synthesized rules against live results.
- Optional: `out/audit/*-findings.json` - `ad-audit` findings, if present. Used
  so the proposed structure avoids mistakes already flagged on the account.

## Tool-chain (exact order)

Run on-demand at build time. Do not skip the multi-source requirement.

1. **Load the seed list.** Read `references/seed-operators.md` (path also in
   `config/accounts.yaml` under `intel.seed_operators_file`). These are the
   vetted anchor operators.

2. **Auto-rank trending operators (Felo, by impressions).** Via Bash, run the
   Felo CLI to search X and rank by reach:

   ```bash
   felo x "<vertical> meta ads campaign structure 2026" --query-type Top --limit 20 -j
   felo x "facebook ads ABO CBO testing structure 2026" --query-type Top --limit 20 -j
   ```

   Parse `data.tweets[]` and rank by `metrics.view_count` (impressions). Keep the
   highest-reach posts that make a concrete structural claim (budget gate, tier
   layout, testing cadence). Note any high-reach operator not already in the seed
   list as a candidate to consider this run.

3. **Broaden with WebSearch.** Run `WebSearch` for recent teardowns and guides,
   e.g. `meta ads campaign structure best practice 2026 <vertical>`,
   `facebook ads learning phase 50 events 2026`, `CBO vs ABO 2026 media buyer`.
   Prefer results dated within the last few months. Pull from the seed operators'
   own sites/newsletters where they rank.

4. **Pull fresh teardowns from YouTube.** For the strongest walkthrough videos
   (seed operators or top WebSearch hits), fetch transcripts via Bash:

   ```bash
   felo youtube-subtitling "<youtube_url>"
   ```

   Extract the concrete structure (campaign objective, ABO vs CBO, ad sets per
   campaign, creatives per ad set, budget per ad set, kill/scale gates,
   learning-phase handling).

5. **Synthesize across >= 3 independent sources.** Reconcile the claims into one
   proposed current structure for the three tiers (ABO testing, CBO scale,
   retargeting). A claim only enters the proposal as a recommendation if at least
   3 distinct sources agree, or if 1-2 sources back it AND this account's own
   watchdog data supports it. Tag every load-bearing claim with its sources.

6. **Cross-check against this account's own data.** If `out/watchdog/*.json`
   exists, compare the synthesized rules to live results (actual CPL vs target,
   what budget actually exited learning, which structure performed). Where the
   account's data contradicts the influencer consensus, the account's data wins
   and the conflict is recorded. If `out/audit/*-findings.json` exists, ensure
   the proposed structure does not repeat any flagged mistake.

7. **Emit the proposal** (see Output). Log the synthesis to the build record.

### Notes on the tools

- Felo CLI: `felo x "<query>"` searches X/Twitter; rank by `metrics.view_count`.
  `felo youtube-subtitling "<url>"` fetches transcripts. `felo search "<query>"`
  is a web search fallback. If Felo is not installed or not authed, fall back to
  WebSearch alone and lower the confidence note accordingly (say so explicitly).
- "Running long = working" and "high impressions = correct" are heuristics, not
  truth. High reach means an idea is loud, not that it is right. The account's own
  data is the tiebreaker.

## Output

Write `out/intel/<ts>-structure-proposal.md` (where `<ts>` is a UTC timestamp).
It MUST contain:

- **Proposed structure**, the three tiers, each as concrete numbers tied to
  `config/accounts.yaml`:
  - ABO testing campaign - objective, ad sets, single creative per ad set, equal
    budget per ad set, kill rule and day.
  - CBO scale campaign - objective, ad sets (audience splits), creatives per ad
    set, starting daily budget, scaling step and cadence.
  - Retargeting campaign - audiences (engagers / visitors / leads-not-bought),
    windows, budget.
- **Budgets and timelines** in the account currency, with the 50-events-per-week
  check shown for the test budget (does `budget x 7 / expected cost-per-event`
  clear 50?).
- **Citations** - every load-bearing claim links/attributes to its sources
  (operator name + platform + what they said). At least 3 distinct sources.
- **Confidence note** - high/medium/low, with why (source agreement strength,
  whether account data was available to cross-check, whether Felo ran).
- **Surfaced conflicts** - an explicit list of where sources disagreed (e.g.
  "Tichenor argues consolidate to broad CBO from day one; Foxwell/Faris argue
  ABO-test first") and how the proposal resolved it and why. Do not hide
  disagreement.

## Gate

Human approves the proposed structure before `campaign-builder` runs. This skill
proposes; it never builds and never writes to the ad account. Hand the approved
proposal to `campaign-builder` as its structure input.

## Acceptance (dry-run check)

Invoke for a sample vertical (e.g. "lead-gen education, target CPL from config").
Confirm the output file:

- cites at least 3 distinct operators/sources,
- includes a confidence note (high/medium/low with reasoning),
- surfaces at least one explicit conflict-or-agreement statement,
- shows the 50-events-per-week math in the account's currency,
- and confirms it read `references/seed-operators.md`.

No campaign is created and no ad-account write occurs.
