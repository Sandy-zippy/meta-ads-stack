# Meta Ads Stack — Connection + Setup Guide

This guide gets you from zero to a Claude Code session that can read and write a
live Meta ad account. Work through it in order. Nothing here touches your ad
account until the final `accounts.yaml` step, and even then no campaign is
created until you run a skill.

There are two ways to connect Claude Code to Meta:

- **Primary path** — Meta's first-party MCP server (recommended, least setup).
- **Fallback path** — the open-source `pipeboard-co/meta-ads-mcp` server, for
  when the first-party MCP is unavailable or you want full control over the app
  and token.

---

## 1. Primary path — Meta first-party MCP

The Meta first-party MCP is the simplest connection. If it is already attached
to your Claude session you do not need an app, a system user, or a token of your
own — auth is handled by the MCP.

### Confirm it is connected

In your Claude Code session, the MCP tools appear with a `Facebook_MCP` (or
similar Meta) prefix. Confirm by listing the tools available to the session, or
simply ask Claude to run a read-only call such as listing your ad accounts. If
the call returns your accounts, the MCP is connected.

### Tools it exposes

The first-party MCP exposes the full create-and-manage surface this stack relies
on. The ones the skills call are:

- `ads_create_campaign` — create a campaign (objective, buying type).
- `ads_create_ad_set` — create an ad set (budget, schedule, targeting, optimization).
- `ads_create_creative` — register a creative (image/video, copy, link, CTA).
- `ads_create_ad` — create an ad that ties a creative to an ad set.
- `ads_create_custom_audience` — create custom/lookalike audiences.
- `ads_activate_entity` — flip a campaign/ad set/ad from paused to active.
- insights / benchmark tools — `ads_insights_*` (performance trend, industry
  benchmark, auction ranking benchmarks, anomaly signal) for reporting and the
  cron monitor.
- `ads_library_search` — query the public Meta Ad Library for competitor and
  category creative intel.

Every entity in this stack is created **paused**. Nothing spends until you call
`ads_activate_entity` inside business hours, and every write is recorded to the
audit log.

---

## 2. Fallback path — pipeboard-co/meta-ads-mcp

Use this if the first-party MCP is not available to your session.

### Option A — Pipeboard token (fastest)

1. Install the server:

   ```bash
   pip install meta-ads-mcp
   # or run via uvx without installing:
   uvx meta-ads-mcp
   ```

2. Get a Pipeboard API token at <https://pipeboard.co/api-tokens>.

3. Export it and point the MCP at it:

   ```bash
   export PIPEBOARD_API_TOKEN="pb_xxxxxxxxxxxxxxxx"
   ```

4. Register the MCP with Claude Code (example `.mcp.json` entry):

   ```json
   {
     "mcpServers": {
       "meta-ads": {
         "command": "uvx",
         "args": ["meta-ads-mcp"],
         "env": { "PIPEBOARD_API_TOKEN": "pb_xxxxxxxxxxxxxxxx" }
       }
     }
   }
   ```

### Option B — Self-host with your own Meta app

Skip Pipeboard entirely and drive the MCP with a token from your own Meta app
(see section 3 for creating the app and token):

```bash
export META_ACCESS_TOKEN="EAAG...your-system-user-token"
export META_APP_ID="XXXXXXXXXXXX"
export META_APP_SECRET="xxxxxxxxxxxxxxxx"
uvx meta-ads-mcp
```

This is the most control: the token is yours, scoped to your ad account, and no
third party sits in the path.

---

## 3. Meta app + access (for fallback / advanced)

Needed only for the self-hosted fallback (section 2, Option B) or any advanced
direct-API work. Skip if the first-party MCP or a Pipeboard token covers you.

1. **Create an app.** Go to <https://developers.facebook.com> → *My Apps* →
   *Create App*. Choose the **Business** type and link it to your Business
   Manager.

2. **Add the Marketing API.** In the app dashboard, add the **Marketing API**
   product.

3. **Create a system user + token.** In Business Settings → *Users* →
   *System Users*, create a system user, then *Generate New Token* against your
   app. A **system user** token is long-lived and not tied to a personal login,
   which is what you want for an always-on stack.

4. **Grant the ad account.** Assign the ad account (and the backing Page) to the
   system user with full management access, so the token can write to it.

5. **Scope the token.** When generating the token, grant **`ads_management`**
   and **`ads_read`**. `ads_read` covers reporting; `ads_management` is required
   for any create/activate write.

Keep the token out of git — it belongs in an environment variable or a `*.token`
file, both of which are already in `.gitignore`.

---

## 4. Pixel + CAPI prerequisites

Optimization quality is only as good as the events you feed Meta. Before
spending, confirm the full signal path works:

1. **Pixel firing.** Confirm the base pixel and your `Lead` event fire. In
   Events Manager → *Test Events*, trigger a lead on your site and watch the
   `Lead` event appear in **Test Events** in real time.

2. **Server CAPI relaying.** Stand up the Conversions API server-side so the same
   `Lead` event is sent server-to-server with **hashed email and phone**
   (SHA-256), improving match quality and surviving browser/ad-blocker loss.

3. **Dedup via shared event_id.** Send the **same `event_id`** on both the
   browser pixel event and the CAPI event so Meta deduplicates them into one
   conversion instead of double-counting.

4. **CRM-back a qualified-lead event.** Relay a downstream **qualified-lead**
   event from your CRM (e.g. when a lead is marked qualified or books a call) so
   Meta can optimize toward real pipeline, not just raw form fills.

Do not move budget until Test Events shows clean, deduplicated `Lead` events.

---

## 5. Fill config/accounts.yaml

Copy the example and fill in your real values:

```bash
cp config/accounts.yaml.example config/accounts.yaml   # if you renamed it
cp config/accounts.example.yaml config/accounts.yaml
```

Then edit `config/accounts.yaml`:

- `account.ad_account_id` — your `act_XXXXXXXXXX` id.
- `account.page_id` — the Facebook Page backing the ads.
- `account.pixel_id` — the pixel id from section 4.
- `account.currency` and `account.business_hours` — writes only fire in-window.
- `targets.*` — optimization event, target CPL, and test/scale budgets.
- `geo.*` and `reporting.email` — geo lock and where reports go.

`config/accounts.yaml` is git-ignored. Never commit it — it is your live
account's source of truth.

You are now connected. Run the audit skill first to read the account read-only
before any write.
