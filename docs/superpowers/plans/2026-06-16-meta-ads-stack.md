# Meta Ads Stack Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build an open-source Claude Code skill kit that lets a solo operator run a live Meta ad account end to end (audit → creative → current structure → 3-tier build → cron monitor → human-approved optimize), shippable as an @aimarketinglab lead magnet.

**Architecture:** 6 skills + 1 cron template + a connection/setup layer, all living in `~/meta-ads-stack`. Claude Code is the engine; the Meta first-party MCP (pipeboard fallback) is the hands. Writes are human-gated; everything is created PAUSED. Skills are genericized from ZippyScale's private `meta-static-ad-production` and `meta-ads-launch-strategy` with all private IDs stripped.

**Tech Stack:** Claude Code skills (markdown), Meta Ads MCP, Felo CLI + WebSearch (operator intel), Nano Banana / gpt-image-2 (creatives), bash + launchd (cron), YAML config, `AgriciDaniel/claude-ads` (wrapped audit).

**Verification model:** Scripts use real tests (bash assertions with a stubbed `claude`/MCP). Skills use **dry-run acceptance gates**: invoke the skill in a scratch session against a SANDBOX Meta ad account, confirm the artifact (e.g. a PAUSED 3-tier structure) and a read-back match. No live activation anywhere in this plan.

**Out of scope (separate follow-up plan):** Phase 2 content — the demo video and DM-CTA distribution. This plan ends when a fresh clone can run the full flow against a sandbox account with no ZippyScale-private dependencies.

---

## Phase 0 — Foundation

### Task 1: Repo scaffold

**Files:**
- Create: `~/meta-ads-stack/.gitignore`
- Create: `~/meta-ads-stack/README.md` (skeleton)
- Create: `~/meta-ads-stack/config/accounts.example.yaml`
- Create: `~/meta-ads-stack/skills/.gitkeep`, `~/meta-ads-stack/cron/.gitkeep`, `~/meta-ads-stack/scripts/.gitkeep`

- [ ] **Step 1: Create directory tree and placeholders**

```bash
cd ~/meta-ads-stack
mkdir -p skills cron scripts config docs
touch skills/.gitkeep cron/.gitkeep scripts/.gitkeep
```

- [ ] **Step 2: Write `.gitignore`**

```gitignore
# secrets & local config
config/accounts.yaml
.env
*.token
# runtime
audit-log.jsonl
*.log
__pycache__/
.DS_Store
```

- [ ] **Step 3: Write `config/accounts.example.yaml`** (the per-account contract every skill reads)

```yaml
# Copy to config/accounts.yaml and fill in. Never commit accounts.yaml.
account:
  ad_account_id: "act_XXXXXXXXXX"   # Meta ad account
  page_id: "XXXXXXXXXX"             # Facebook Page backing the ads
  pixel_id: "XXXXXXXXXX"
  currency: "INR"
  business_hours: { tz: "Asia/Kolkata", start: 9, end: 21 }  # writes only allowed in-window
targets:
  optimization_event: "Lead"       # what Meta optimizes toward
  target_cpl: 500                   # in account currency units
  test_budget_per_adset: 600       # ABO testing daily budget
  scale_budget_start: 3000         # CBO scale starting daily budget
geo:
  location_types: ["home", "recent"]
  radius_km: 20
  advantage_audience: 0
reporting:
  email: "you@example.com"
intel:
  seed_operators_file: "skills/strategy-intel/references/seed-operators.md"
```

- [ ] **Step 4: Write `README.md` skeleton** (sections only; filled in Task 11)

```markdown
# Meta Ads Stack
Run a live Meta ad account end to end with Claude Code. Audit → creative → current structure → 3-tier build → cron monitor → human-approved optimize.

## Install
## Setup (Meta connection)
## The 6 skills
## The cron
## Safety model
## License
```

- [ ] **Step 5: Commit**

```bash
cd ~/meta-ads-stack && git add -A && git commit -m "scaffold: repo structure, config example, gitignore"
```

---

### Task 2: Connection + setup guide

**Files:**
- Create: `~/meta-ads-stack/docs/setup-guide.md`

- [ ] **Step 1: Write `docs/setup-guide.md`** covering, in order, with copy-paste commands where applicable:
  1. **Primary path — Meta first-party MCP:** how to confirm it's connected, which tools it exposes (`ads_create_campaign`, `ads_create_ad_set`, `ads_create_creative`, `ads_create_ad`, `ads_create_custom_audience`, `ads_activate_entity`, insights/benchmark tools, `ads_library_search`).
  2. **Fallback path — `pipeboard-co/meta-ads-mcp`:** install, Pipeboard token at `pipeboard.co/api-tokens` OR self-host with own app.
  3. **Meta app + access (for fallback / advanced):** create app at developers.facebook.com, add Marketing API, create a **system user** + token, grant the ad account, scope `ads_management,ads_read`.
  4. **Pixel + CAPI prerequisites:** pixel firing (Test Events shows Lead), server CAPI relaying hashed email+phone, dedup via shared `event_id`, CRM-back qualified-lead event.
  5. **Fill `config/accounts.yaml`** from the example.

- [ ] **Step 2: Verify the guide is self-contained**

Run: `grep -c -E "developers.facebook.com|pipeboard.co|system user|Test Events|accounts.yaml" ~/meta-ads-stack/docs/setup-guide.md`
Expected: count >= 5 (every required setup element is present)

- [ ] **Step 3: Commit**

```bash
cd ~/meta-ads-stack && git add docs/setup-guide.md && git commit -m "docs: Meta connection + setup guide"
```

---

### Task 3: Shared audit-log helper

The audit log is the safety spine: every write (`ad-optimizer`, activation) appends one JSON line. Tested with real assertions.

**Files:**
- Create: `~/meta-ads-stack/scripts/audit_log.sh`
- Test: `~/meta-ads-stack/scripts/test_audit_log.sh`

- [ ] **Step 1: Write the failing test** `scripts/test_audit_log.sh`

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
LOG="$(mktemp)"
AUDIT_LOG_PATH="$LOG" ./audit_log.sh "pause" "act_123/adset_456" "CPL 42% over target"
line="$(tail -n1 "$LOG")"
echo "$line" | grep -q '"action":"pause"'        || { echo "FAIL action"; exit 1; }
echo "$line" | grep -q '"entity":"act_123/adset_456"' || { echo "FAIL entity"; exit 1; }
echo "$line" | grep -q '"reason":"CPL 42% over target"'  || { echo "FAIL reason"; exit 1; }
echo "$line" | grep -q '"ts":'                    || { echo "FAIL ts"; exit 1; }
echo "PASS"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `chmod +x ~/meta-ads-stack/scripts/test_audit_log.sh && ~/meta-ads-stack/scripts/test_audit_log.sh`
Expected: FAIL (audit_log.sh not found / not executable)

- [ ] **Step 3: Write minimal implementation** `scripts/audit_log.sh`

```bash
#!/usr/bin/env bash
# Append one JSON line per write action. Usage: audit_log.sh <action> <entity> <reason>
set -euo pipefail
action="${1:?action required}"; entity="${2:?entity required}"; reason="${3:-}"
log_path="${AUDIT_LOG_PATH:-$(dirname "$0")/../audit-log.jsonl}"
ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
printf '{"ts":"%s","action":"%s","entity":"%s","reason":"%s"}\n' \
  "$ts" "$(esc "$action")" "$(esc "$entity")" "$(esc "$reason")" >> "$log_path"
```

- [ ] **Step 4: Run test to verify it passes**

Run: `chmod +x ~/meta-ads-stack/scripts/audit_log.sh && ~/meta-ads-stack/scripts/test_audit_log.sh`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
cd ~/meta-ads-stack && git add scripts/audit_log.sh scripts/test_audit_log.sh && git commit -m "feat: audit-log helper with test"
```

---

## Phase 1 — Skills

Each skill task produces `skills/<name>/SKILL.md` (plus any `references/`). Every SKILL.md MUST contain these sections: **frontmatter** (`name`, `description` with trigger phrases), **Inputs** (reads `config/accounts.yaml`), **Tool-chain** (exact ordered MCP/CLI tool calls), **Output / artifact**, **Gate** (human approval point, if any), **Acceptance** (the dry-run check). Copy rule: no em dashes in any ad copy the skill emits.

### Task 4: `ad-creative-engine` (genericized from `meta-static-ad-production`)

**Files:**
- Create: `~/meta-ads-stack/skills/ad-creative-engine/SKILL.md`
- Source to genericize: `~/.claude/skills/meta-static-ad-production/` (read, strip private IDs/clients)

- [ ] **Step 1: Read the source skill** to lift the 8-layer composition standard and one-at-a-time gate.

Run: `cat ~/.claude/skills/meta-static-ad-production/SKILL.md`

- [ ] **Step 2: Write `SKILL.md`** with this exact tool-chain and contract:
  - **Inputs:** niche/competitors, offer, `config/accounts.yaml`.
  - **Tool-chain:** `ads_library_search` (find ads running long in the niche = working-angle proxy; label as heuristic) → derive 3-5 offer angles + hooks → draft primary text / headline / CTA (no em dashes) → generate statics via Nano Banana or gpt-image-2 in **all three sizes** 1080x1350, 1080x1080, 1080x1920.
  - **Output:** `out/creatives/<batch>/` with images + `manifest.json` (angle, copy, cta, size, path).
  - **Gate:** human approves the batch before it can enter a campaign. ONE batch at a time.

- [ ] **Step 3: Genericization gate** (no ZippyScale-private leakage)

Run: `grep -RniE "zippyscale|iyra|ethames|pit-|act_DSK|aimarketinglab|sandy" ~/meta-ads-stack/skills/ad-creative-engine/ || echo CLEAN`
Expected: `CLEAN`

- [ ] **Step 4: Dry-run acceptance**

Action: In a scratch Claude session, invoke the skill for a sample niche. Confirm it returns 3-5 angles, copy with no em dashes, and a `manifest.json` listing all three sizes per creative. No campaign is created.

- [ ] **Step 5: Commit**

```bash
cd ~/meta-ads-stack && git add skills/ad-creative-engine && git commit -m "feat: ad-creative-engine skill (genericized)"
```

---

### Task 5: `strategy-intel` (new)

**Files:**
- Create: `~/meta-ads-stack/skills/strategy-intel/SKILL.md`
- Create: `~/meta-ads-stack/skills/strategy-intel/references/seed-operators.md`

- [ ] **Step 1: Write `references/seed-operators.md`** — a curated seed list of trusted performance-marketing operators (name, platform, handle/URL, why-trusted). Minimum 8 entries spanning X, YouTube, newsletters. Mark each `seed:true`.

- [ ] **Step 2: Write `SKILL.md`** with contract:
  - **Inputs:** offer, vertical, `config/accounts.yaml`, optional `ad-watchdog` history, optional `ad-audit` findings.
  - **Tool-chain (on-demand at build time):** load seed operators → `felo x "<vertical> meta ads structure 2026"` (auto-rank by impressions) + `WebSearch` + YouTube transcript fetch for fresh teardowns → synthesize CURRENT structure across >=3 sources (never one guru) → cross-check synthesized rules against this account's watchdog data if present → emit proposal.
  - **Output:** `out/intel/<ts>-structure-proposal.md` — proposed ABO/CBO/retargeting structure + budgets/timelines + **citations** + a **confidence note** + any surfaced conflicts (not silently resolved). Logged per build.
  - **Gate:** human approves the proposed structure before `campaign-builder` runs.

- [ ] **Step 3: Acceptance**

Action: Invoke for a sample vertical. Confirm output cites >=3 distinct operators, includes a confidence note, and surfaces at least one conflict-or-agreement statement. Confirm it reads the seed file.

- [ ] **Step 4: Commit**

```bash
cd ~/meta-ads-stack && git add skills/strategy-intel && git commit -m "feat: strategy-intel skill + seed operators"
```

---

### Task 6: `campaign-builder` (genericized from `meta-ads-launch-strategy`)

**Files:**
- Create: `~/meta-ads-stack/skills/campaign-builder/SKILL.md`
- Create: `~/meta-ads-stack/skills/campaign-builder/references/structure-templates.md`
- Source to genericize: `~/.claude/skills/meta-ads-launch-strategy/` (strip Iyra/Ethames IDs, India-only specifics → neutral defaults)

- [ ] **Step 1: Read source skill** for the 3-tier structure, 50-event math, learning-phase reset table, launch checklist.

Run: `cat ~/.claude/skills/meta-ads-launch-strategy/SKILL.md`

- [ ] **Step 2: Write `references/structure-templates.md`** — neutral YAML templates for the three campaigns (ABO testing, CBO scale, retargeting), parameterized by `config/accounts.yaml` values. No real account/pixel/page IDs; use `${ad_account_id}` style placeholders.

- [ ] **Step 3: Write `SKILL.md`** with contract:
  - **Inputs:** approved creatives (Task 4 manifest), approved structure proposal (Task 5), `config/accounts.yaml`, optional `ad-audit` findings.
  - **Tool-chain (exact order, all status PAUSED):** `ads_create_campaign` → `ads_create_ad_set` (copy targeting verbatim: `location_types`, `advantage_audience` from config) → `ads_create_creative` → `ads_create_ad` → **read-back verify** via insights/get-by-id tools (geo, location_types, advantage_audience, budgets, optimization_event, UTMs) → report diffs.
  - **Output:** created entity IDs + a verification table.
  - **Gate:** activation (`ads_activate_entity`) is a SEPARATE, explicit human step — NOT performed by this skill. UTM template on every link.
  - **Safety:** PAUSED on create; refuse to build if pixel/CAPI prerequisites unmet (per setup guide).

- [ ] **Step 4: Genericization gate**

Run: `grep -RniE "iyra|ethames|zippyscale|pit-|act_DSK3|woRHKX|kC98GTN" ~/meta-ads-stack/skills/campaign-builder/ || echo CLEAN`
Expected: `CLEAN`

- [ ] **Step 5: Dry-run acceptance (SANDBOX account)**

Action: Against a sandbox ad account, run the skill with a fake approved batch. Confirm it creates a 3-tier structure ALL PAUSED, and the read-back table matches the templates. Confirm it does NOT activate.

- [ ] **Step 6: Commit**

```bash
cd ~/meta-ads-stack && git add skills/campaign-builder && git commit -m "feat: campaign-builder skill + structure templates (genericized)"
```

---

### Task 7: `ad-watchdog` (new, report-only)

**Files:**
- Create: `~/meta-ads-stack/skills/ad-watchdog/SKILL.md`
- Create: `~/meta-ads-stack/skills/ad-watchdog/references/kill-scale-rules.md`

- [ ] **Step 1: Write `references/kill-scale-rules.md`** — the 50-events/week learning math table + the kill/scale threshold table (CPL vs target tiers, frequency >3, CTR decay >30%, hook rate <15%, CPM rising >25%). Lifted/genericized from `meta-ads-launch-strategy`.

- [ ] **Step 2: Write `SKILL.md`** with contract:
  - **Inputs:** `config/accounts.yaml`, date range.
  - **Tool-chain:** pull insights (CPM, CPC, CTR, CPL/CPA, ROAS, spend, frequency) at ad/adset/campaign level → apply the rules from references → rank.
  - **Output:** a report (markdown + a machine-readable `out/watchdog/<ts>-actions.json` list: `[{entity, action: pause|scale|hold|refresh, reason, severity}]`).
  - **Gate:** NONE — it never writes. Output is consumed by `ad-optimizer` after human approval.

- [ ] **Step 3: Acceptance**

Action: Feed sample insights for an account with one over-target ad set and one hero. Confirm the report ranks "pause" for the loser and "scale" for the hero, writes `actions.json`, and performs zero writes.

- [ ] **Step 4: Commit**

```bash
cd ~/meta-ads-stack && git add skills/ad-watchdog && git commit -m "feat: ad-watchdog skill + kill/scale rules (report-only)"
```

---

### Task 8: `ad-optimizer` (new, human-gated writes)

**Files:**
- Create: `~/meta-ads-stack/skills/ad-optimizer/SKILL.md`

- [ ] **Step 1: Write `SKILL.md`** with contract:
  - **Inputs:** an **approved** subset of `out/watchdog/<ts>-actions.json` (human ticks which to execute), `config/accounts.yaml`.
  - **Tool-chain:** for each approved action — `pause` via `ads_update_entity` (status PAUSED); `scale` via DUPLICATE-then-+20% (never edit a winning ad — preserves learning, per the reset table); each write calls `scripts/audit_log.sh <action> <entity> <reason>`.
  - **Guards:** refuse to run outside `business_hours` (check tz/start/end from config); refuse any action not present in the approved list; never exceed +20% per run.
  - **Output:** execution summary + appended audit-log lines.
  - **Gate:** runs ONLY against the explicitly approved action list.

- [ ] **Step 2: Dry-run acceptance (SANDBOX)**

Action: Approve one "pause" action and run inside business hours → confirm the sandbox entity is paused and one audit-log line is appended. Run the same outside business hours → confirm it refuses. Pass an action NOT in the approved list → confirm it refuses.

- [ ] **Step 3: Commit**

```bash
cd ~/meta-ads-stack && git add skills/ad-optimizer && git commit -m "feat: ad-optimizer skill (human-gated, audit-logged)"
```

---

### Task 9: `ad-audit` (wraps `AgriciDaniel/claude-ads`, optional)

**Files:**
- Create: `~/meta-ads-stack/skills/ad-audit/SKILL.md`

- [ ] **Step 1: Write `SKILL.md`** with contract:
  - **Inputs:** `config/accounts.yaml` OR pasted exports/screenshots (claude-ads is data-agnostic).
  - **Setup note in-skill:** how to obtain `AgriciDaniel/claude-ads` (link + clone/install); the stack MUST work with this skill absent.
  - **Tool-chain:** run claude-ads' 250+ checks against the account/exports → normalize findings into `out/audit/<ts>-findings.json` (`[{check, severity, area, finding, fix}]`).
  - **Output:** findings file + summary; consumed by `strategy-intel` (avoid known mistakes) and `campaign-builder` (start clean).
  - **Gate:** NONE — read-only diagnosis.
  - **Positioning note (for the video):** claude-ads audits and stops; this stack closes the loop.

- [ ] **Step 2: Acceptance (optionality)**

Action: Confirm `campaign-builder` and `strategy-intel` acceptance steps still pass with NO `out/audit/*` present (findings are optional inputs). Then run `ad-audit` once and confirm a `findings.json` is produced and is readable by `strategy-intel`.

- [ ] **Step 3: Commit**

```bash
cd ~/meta-ads-stack && git add skills/ad-audit && git commit -m "feat: ad-audit skill wrapping claude-ads (optional)"
```

---

## Phase 2 — Cron + ship

### Task 10: `weekly-watchdog` cron

**Files:**
- Create: `~/meta-ads-stack/cron/weekly-watchdog.sh`
- Create: `~/meta-ads-stack/cron/com.metaads.watchdog.plist`
- Create: `~/meta-ads-stack/cron/README.md`
- Test: `~/meta-ads-stack/cron/test_weekly_watchdog.sh`

- [ ] **Step 1: Write the failing test** `cron/test_weekly_watchdog.sh` (stub `claude`, assert report capture + email path in dry-run)

```bash
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
STUB="$(mktemp -d)"
cat > "$STUB/claude" <<'EOF'
#!/usr/bin/env bash
echo "WATCHDOG REPORT: 1 pause, 1 scale proposed"
EOF
chmod +x "$STUB/claude"
out="$(PATH="$STUB:$PATH" DRY_RUN=1 ./weekly-watchdog.sh 2>&1)"
echo "$out" | grep -q "WATCHDOG REPORT"           || { echo "FAIL no report"; exit 1; }
echo "$out" | grep -qi "DRY_RUN: would email"     || { echo "FAIL no email path"; exit 1; }
echo "PASS"
```

- [ ] **Step 2: Run test to verify it fails**

Run: `chmod +x ~/meta-ads-stack/cron/test_weekly_watchdog.sh && ~/meta-ads-stack/cron/test_weekly_watchdog.sh`
Expected: FAIL (weekly-watchdog.sh missing)

- [ ] **Step 3: Write `cron/weekly-watchdog.sh`**

```bash
#!/usr/bin/env bash
# Headless watchdog: run ad-watchdog via Claude Code, email the report + approve CTA.
set -euo pipefail
cd "$(dirname "$0")/.."
PROMPT="Run the ad-watchdog skill against config/accounts.yaml for the last 7 days. Output the report and the ranked actions list."
REPORT="$(claude -p "$PROMPT")"
echo "$REPORT"
EMAIL="$(grep -A1 'reporting:' config/accounts.yaml | grep email | sed 's/.*email: *//; s/"//g' || true)"
if [ "${DRY_RUN:-0}" = "1" ]; then
  echo "DRY_RUN: would email report to ${EMAIL:-unset} with approve-to-act CTA"
  exit 0
fi
printf '%s\n\nReply APPROVE <entity> to execute via ad-optimizer.\n' "$REPORT" \
  | mail -s "Meta Ads Stack — weekly watchdog" "$EMAIL"
```

- [ ] **Step 4: Run test to verify it passes**

Run: `chmod +x ~/meta-ads-stack/cron/weekly-watchdog.sh && ~/meta-ads-stack/cron/test_weekly_watchdog.sh`
Expected: PASS

- [ ] **Step 5: Write `cron/com.metaads.watchdog.plist`** (launchd template, weekly Mon 09:00) and `cron/README.md` (how to edit the path, `launchctl load`, and the cron-equivalent line for Linux users).

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.metaads.watchdog</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>REPLACE_WITH_ABS_PATH/cron/weekly-watchdog.sh</string></array>
  <key>StartCalendarInterval</key>
  <dict><key>Weekday</key><integer>1</integer><key>Hour</key><integer>9</integer><key>Minute</key><integer>0</integer></dict>
  <key>StandardOutPath</key><string>REPLACE_WITH_ABS_PATH/watchdog.log</string>
  <key>StandardErrorPath</key><string>REPLACE_WITH_ABS_PATH/watchdog.log</string>
</dict></plist>
```

- [ ] **Step 6: Commit**

```bash
cd ~/meta-ads-stack && git add cron && git commit -m "feat: weekly-watchdog cron (report+propose) with test"
```

---

### Task 11: Ship — README, license, final genericization sweep

**Files:**
- Modify: `~/meta-ads-stack/README.md`
- Create: `~/meta-ads-stack/LICENSE` (MIT)

- [ ] **Step 1: Fill `README.md`** — what it is, the 6-skill flow diagram, install (clone, copy config, connect MCP), the safety model (PAUSED-by-default, human-gated writes, audit log, business-hours), a 60-second quickstart, and credit to `AgriciDaniel/claude-ads` + `pipeboard-co/meta-ads-mcp`. AIML-branded.

- [ ] **Step 2: Add MIT `LICENSE`.**

- [ ] **Step 3: Final whole-repo genericization sweep**

Run: `grep -RniE "iyra|ethames|pit-[0-9a-f]|act_DSK3|woRHKX|kC98GTN|/Users/sandy" ~/meta-ads-stack --include=*.md --include=*.sh --include=*.yaml | grep -v docs/superpowers || echo CLEAN`
Expected: `CLEAN`

- [ ] **Step 4: Em-dash sweep on shipped copy**

Run: `grep -RnP "\x{2014}" ~/meta-ads-stack/skills ~/meta-ads-stack/README.md || echo CLEAN`
Expected: `CLEAN`

- [ ] **Step 5: Fresh-clone smoke test**

```bash
tmp="$(mktemp -d)"; git clone ~/meta-ads-stack "$tmp/clone" && ls "$tmp/clone/skills" | wc -l
```
Expected: 6 skill directories present; `config/accounts.yaml` absent (gitignored).

- [ ] **Step 6: Commit**

```bash
cd ~/meta-ads-stack && git add -A && git commit -m "docs: README, LICENSE, final genericization sweep"
```

---

## Self-review notes (spec coverage)

- ad-audit → Task 9 · ad-creative-engine → Task 4 · strategy-intel → Task 5 · campaign-builder → Task 6 · ad-watchdog → Task 7 · ad-optimizer → Task 8 · weekly-watchdog cron → Task 10.
- Connection layer (first-party + pipeboard fallback) → Task 2. Safety rails (PAUSED, human-gated, audit log, business-hours) → Tasks 3, 6, 8. Genericization → Tasks 4, 6, 11. Distribution/lead-magnet + demo video → deliberately deferred to a separate Phase 2 content plan.
- On-demand strategy-intel (no playbook cron) honored in Task 5. Curated seed + auto-rank honored via `seed-operators.md` + Felo in Task 5.
