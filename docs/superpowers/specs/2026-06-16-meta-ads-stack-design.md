# Meta Ads Stack — Design Spec

**Date:** 2026-06-16
**Owner:** ZippyScale / @aimarketinglab
**Working name:** Meta Ads Stack (parallels "SEO Stack")

## One-liner

An open-source set of Claude Code skills that lets a solo operator run a live Meta
(Facebook/Instagram) ad account end to end — scrape the Ad Library for winning
angles, generate creatives, build the correct campaign structure using *current*
best-practice from top performance marketers, and monitor + optimize on a cron —
with no agency in the middle. Given away as a lead magnet for @aimarketinglab via a
demo video.

## Why this exists

- Meta shipped a first-party Ads MCP; Claude Code can now drive the create/manage
  interface directly. The missing layer is the **media-buyer judgment**: the 3-tier
  campaign structure, the learning-phase math, the kill/scale rules, and keeping all
  of that *current* as Meta's algorithm changes.
- Existing repos are either audit-only (`AgriciDaniel/claude-ads`, 6k★) or raw
  campaign primitives (`pipeboard-co/meta-ads-mcp`). None ship the judgment layer,
  none ship scheduled monitoring, none keep their structure rules fresh.
- That gap is the product, and the giveaway is the content.

## Decisions (locked)

| Decision | Choice |
|---|---|
| Build order | Working setup FIRST, then wrap content around the real thing |
| Platform (v1) | Meta only (Facebook/Instagram) |
| Cron autonomy | Report + propose; human approves before any write executes |
| Audience / distribution | AIML-branded public repo + demo video + keyword DM CTA |
| Strategy-intel refresh | On-demand at build time (fresh scrape per build, no persisted playbook cron) |
| Operator sources | Curated seed list + auto-rank (Felo impressions + search) |
| claude-ads (6k★ audit repo) | Integrate as a 6th skill (`ad-audit`) that wraps its checks and feeds the build; also the video contrast beat |

## Goals

- A cloneable repo a stranger can install and point at their own Meta ad account.
- Produce a correct, current 3-tier campaign structure from approved creatives.
- Keep structure rules fresh by learning from the top performance operators at build time.
- Monitor a live campaign on a schedule and surface ranked, approve-to-execute actions.
- Safe enough that someone running it on their own account won't get banned or drain budget.

## Non-goals (v1)

- Google Ads (future v2).
- Fully autonomous writes (explicitly rejected for safety).
- A standalone SaaS / dedicated MCP server / dashboard. The thesis is "Claude Code IS
  the media buyer." The product is skills, the engine is Claude Code + the Meta MCP.
- A persisted/versioned playbook artifact (strategy-intel is on-demand per build).

## Architecture — 6 skills + 1 cron template + connection layer

```
                ┌─────────────────────┐
                │      ad-audit        │  (optional, runs first / periodically)
                │  (wraps claude-ads)  │  250+ checks → findings feed the build
                └──────────┬──────────┘
                           ▼ findings
                ┌─────────────────────┐
                │  ad-creative-engine  │  Ad Library scrape → offer angles →
                │  (creatives)         │  copy/CTA → static creatives (you approve)
                └──────────┬──────────┘
                           ▼
                ┌─────────────────────┐
                │   strategy-intel     │  At build time: scrape curated + auto-ranked
                │  (fresh playbook)    │  top operators → synthesize CURRENT structure →
                │                      │  cross-check vs this account's own watchdog data →
                └──────────┬──────────┘  propose structure (you approve)
                           ▼
                ┌─────────────────────┐
                │   campaign-builder   │  Build 3-tier (ABO test / CBO scale / retargeting)
                │  (build, PAUSED)     │  via Meta MCP, read-back verify (you activate)
                └──────────┬──────────┘
                           ▼
                ┌─────────────────────┐     ┌──────────────────────────┐
                │     ad-watchdog      │◄────│  weekly-watchdog (cron)   │
                │  (report + propose)  │     │  headless run on schedule │
                └──────────┬──────────┘     └──────────────────────────┘
                           ▼  ranked proposed actions → emailed report
                ┌─────────────────────┐
                │     ad-optimizer     │  Execute ONLY approved actions
                │  (human-gated write) │  (pause loser / duplicate+scale winner)
                └─────────────────────┘
```

### 0. `ad-audit` (optional, runs first or periodically)
- **Does:** Wrap `AgriciDaniel/claude-ads` (6k★, 250+ checks) to run a deep point-in-time
  audit of an existing account/campaign — structure mistakes, account hygiene, wasted
  spend, pixel/setup gaps. Output its findings as structured input to `strategy-intel`
  (so the proposed structure avoids known mistakes) and `campaign-builder` (so the build
  starts clean). Also runs standalone as a periodic health-check.
- **Depends on:** `AgriciDaniel/claude-ads` (their repo/skill), Meta MCP read or exports.
- **Altitude:** diagnosis only ("what's wrong"); it never writes. Our stack closes the
  loop it leaves open — that contrast is the video's positioning beat.
- **Gate:** none (read-only). Its findings are advisory into the build steps.

### 1. `ad-creative-engine`
- **Does:** Search Meta Ad Library (`ads_library_search`) for the niche/competitors,
  identify offer angles + hooks that are running long (proxy for working), draft
  primary text / headlines / CTAs (no em dashes), generate static creatives in the
  three placement sizes (1080x1350, 1080x1080, 1080x1920).
- **Depends on:** Meta Ad Library MCP, an image generator (Nano Banana / gpt-image-2).
- **Source of truth:** genericized from ZippyScale's `meta-static-ad-production`.
- **Gate:** human approves creatives before they enter a campaign.

### 2. `strategy-intel`
- **Does:** At build time, pull current campaign-structure guidance from top
  performance operators. Curated seed list of trusted media buyers + auto-rank newly
  trending operators via Felo (ranks X by impressions) + WebSearch + YouTube
  transcripts. Synthesize across multiple sources (never one guru), then cross-check
  the synthesized rules against THIS account's own `ad-watchdog` history where it
  exists. Output: a proposed current structure + the timeline/rules behind it, with
  citations and a confidence note. Each synthesis is logged to the build record.
- **Depends on:** Felo CLI, WebSearch, optional YouTube transcript fetch; reads
  `ad-watchdog` output if present.
- **Guardrail:** "3 top buyers say X and live CPL agrees" beats "one viral tweet."
  Conflicting advice is surfaced, not silently resolved.

### 3. `campaign-builder`
- **Does:** Take approved creatives + offer + budget + the proposed structure, build
  the standard 3-tier hierarchy via the Meta MCP:
  - **ABO testing campaign** — one creative per ad set, equal budget, kill bottom 2 ~day 3.
  - **CBO scale campaign** — graduated winners, 3-5 creatives/ad set, +20% / 3-4 days.
  - **Retargeting campaign** — engagers / visitors / leads-not-bought.
  Everything created **PAUSED**. Read-back verify geo, `location_types`,
  `advantage_audience`, budgets, optimization event, UTMs against the spec.
- **Depends on:** Meta MCP write tools (`ads_create_campaign/_ad_set/_creative/_ad`).
- **Source of truth:** genericized from ZippyScale's `meta-ads-launch-strategy`.
- **Gate:** activation (`ads_activate_entity`) is a separate, deliberate human step.

### 4. `ad-watchdog`
- **Does:** Pull insights (CPM, CPC, CTR, CPL/CPA, ROAS, spend, frequency). Apply the
  50-events/week learning math and kill/scale thresholds (CPL vs target, frequency
  >3, CTR decay >30%, hook rate). Output a **report + ranked proposed actions** —
  e.g. "pause Ad X (CPL 42% over target after sufficient spend)", "scale Ad Set Y
  +20% (hero)". Report-only; it never writes.
- **Depends on:** Meta MCP insight/benchmark tools.

### 5. `ad-optimizer`
- **Does:** Execute ONLY the actions a human approved from the watchdog report —
  pause a loser, duplicate-and-scale a winner (never edit a winning ad; duplicate to
  preserve learning). Respects the learning-phase reset table.
- **Depends on:** Meta MCP write tools.
- **Gate:** runs only against an explicit approved-action list.

### Cron template: `weekly-watchdog`
- launchd (macOS) / cron template that runs `ad-watchdog` headless on a schedule
  (`claude -p ...`), delivers the report by email with an approve-to-act CTA. Mirrors
  the SEO Stack weekly-watchdog pattern. Report + propose only; execution is the
  separate human-approved `ad-optimizer` run.

### Connection layer
- **Primary:** Meta first-party Ads MCP (already connected in this environment).
- **Fallback (documented):** `pipeboard-co/meta-ads-mcp` for users without first-party access.
- **Setup guide:** developers.facebook.com app, system-user token, ad-account access,
  pixel/CAPI prerequisites.

### Safety rails (the credibility layer)
- PAUSED on create; activation is a separate human step.
- All writes confirmed; `ad-optimizer` acts only on an approved list.
- Business-hours-only writes; append-only audit log; `appsecret_proof`.
- Patterns borrowed from `thaleslaray/meta-ads-claude-starter`. Doubles as on-camera
  teaching material.

## Control flow (happy path)
1. Operator: "build a campaign for <offer> at <budget>."
1a. (optional) `ad-audit` → if an account exists, run the 250+ checks → findings feed steps 3-4.
2. `ad-creative-engine` → creatives → **human approves**.
3. `strategy-intel` → fresh current structure proposal → **human approves**.
4. `campaign-builder` → 3-tier built PAUSED → read-back verify → **human activates**.
5. `weekly-watchdog` cron → `ad-watchdog` → emailed report + ranked actions.
6. Operator approves actions → `ad-optimizer` executes.

## Phase 2 — Content (after the setup works)
- Demo video built on the REAL stack. Spine: (optional cold-open audit via the famous
  claude-ads) → Ad Library scrape → creative → current structure pulled from top
  operators → 3-tier build → cron watchdog flags a loser → you approve the kill → it acts.
- Positioning beat: "claude-ads (6k★) audits brilliantly and hands you a to-do list you
  still execute by hand. My stack wraps that audit AND closes the loop." Credits it, rides
  its popularity, lands the "no agency in the middle" point.
- Keyword DM CTA delivers the repo + setup guide (same mechanic as the SEO Stack DM guide).
- AIML branding and follow CTA.

## Risks / open questions
- Influencer advice is noisy and contradictory → mitigated by multi-source synthesis +
  cross-check against the account's own data; conflicts surfaced not hidden.
- Meta account-ban risk from automation → mitigated by human-gated writes, business-hours
  window, audit log, appsecret_proof, PAUSED-by-default.
- Genericizing ZippyScale-private skills (IDs, India-education templates) → strip all
  private IDs; ship neutral templates.
- Ad Library "running long = working" is a proxy, not truth → label it as a heuristic.
- `ad-audit` adds an external dependency on `AgriciDaniel/claude-ads` → keep it optional;
  the stack must build and run with `ad-audit` absent. Pin/vendor their checks if their
  repo changes.

## Success criteria
- A fresh clone, on a clean Meta account, can go scrape → creative → 3-tier build →
  cron report → approved optimize, with no ZippyScale-private dependencies.
- The demo video can be recorded against the live stack with nothing faked.
