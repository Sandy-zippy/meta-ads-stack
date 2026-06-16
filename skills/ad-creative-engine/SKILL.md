---
name: ad-creative-engine
description: >-
  Turns a niche + offer into approved Meta (Facebook/Instagram) static ad
  creatives, the right way. Scrapes the Meta Ad Library for angles that are
  running long (a working-angle proxy), derives 3-5 offer angles and hooks,
  writes primary text / headlines / CTAs with no em dashes, and composes
  finished statics in all three placement sizes (1080x1350, 1080x1080,
  1080x1920). Use when the operator says "make ad creatives", "generate Meta
  ads", "create static FB/IG ads", "build a creative batch", "what angles are
  working in <niche>", or before campaign-builder needs creatives. Enforces an
  8-layer composition standard and a ONE-batch-at-a-time approval gate so bare
  photos never ship as ads. NOT for video ads, copy-only requests, raw
  background images with no ad layers, or campaign structure and scaling (use
  campaign-builder and ad-watchdog for those).
---

# Ad Creative Engine

Produce Meta static image ads that a human approves before they ever enter a
campaign. The engine does three jobs in order: find proven angles in the Ad
Library, write the copy, and compose the finished creatives. It stops at a human
approval gate. It never launches anything.

## Why this skill exists

A Meta paid-social ad is not a photograph. It is a complete unit:

> image base + audience callout + problem hook + headline + sub-line + CTA chip + brand lockup + trust stack

If any of those layers is missing, it is an asset, not an ad. This skill refuses
to present a bare image as a creative, and it refuses to batch-generate a dozen
images before one format is approved. Both habits burn budget and tokens for
nothing.

## Inputs

| Input | Where it comes from | Required |
|---|---|---|
| Niche / competitors | Operator prompt (names, handles, or category) | Yes |
| Offer | Operator prompt (what is being sold + the promise) | Yes |
| Account context | `config/accounts.yaml` (`account.*`, `targets.optimization_event`, `targets.target_cpl`, geo) | Yes |
| Brand kit | Operator-provided logo files + palette, OR extract via `references/brand-extraction-and-competitor-scrape.md` | Yes |
| Sizes needed | Operator prompt; default to all three placement sizes | No |

This skill reads `config/accounts.yaml` for the currency, geo, and the
optimization event so copy and CTA match what the account actually optimizes
toward (for example, a `Lead` event implies a lead-capture CTA, not a purchase
CTA). It never reads or writes the live ad account.

## The 8 mandatory layers

Every finished static ad must contain all eight. Missing any one means it does
not ship.

| # | Layer | What it is |
|---|---|---|
| 1 | Image base | Photographic background, illustration, or a typography canvas |
| 2 | Audience callout | Implicit visual cue or explicit text ("For first-time founders", "New to <city>?") |
| 3 | Problem hook | The pain or aspiration the persona feels, in the headline or first sub-line |
| 4 | Headline | One scroll-stopping sentence. Specific, 14 words max |
| 5 | Sub-line | Proof points: numbers, named partners, recognition. 2 lines max |
| 6 | CTA chip | Verb-led and specific ("Book a Free Consult", "Get the Pricing Guide"). Never "Click Here" |
| 7 | Brand lockup | The brand logo top-left, never bottom (the bottom eats CTA real estate) |
| 8 | Trust stack | Verified partner or trust logos only. Adds authority |

## Tool-chain (exact order)

Run these steps in order. Do not skip to image generation.

### 1. Scrape proven angles

```
ads_library_search   (Meta Ad Library)
```

Search the niche and the named competitors. For each advertiser pull: run
duration, formats, hooks, offer/CTA patterns, and number of active variations
(testing velocity).

> Heuristic, not truth: an ad running for a long time is a proxy for "it is
> probably profitable", because losers get turned off. Treat longevity as a
> signal to investigate, not proof. Label it as a heuristic in the output.

If the brand has no kit on disk, or you need deeper competitor intel first, load
`references/brand-extraction-and-competitor-scrape.md` and run the extraction and
scrape recipes there before continuing.

### 2. Derive 3-5 offer angles + hooks

From the scrape, synthesize 3 to 5 distinct angles. For each angle name: the
persona, the frame (Pain / Pleasure / Authority, pick one not all), and the
one-sentence hook. Do not ship one angle five times. Do not ship ten.

### 3. Draft the copy (no em dashes)

For each angle write: primary text (the caption above the image), one headline
(14 words max), one sub-line (proof points, 2 lines max), and one CTA chip.

Copy rules, enforced:

- No em dashes anywhere. Use a period, a comma, or a colon instead.
- CTA is verb-led and specific to the offer. Never "Click Here" or "Learn More"
  when a clearer action exists.
- Every proof point in a sub-line must be verifiable. If you cannot source a
  claim, cut it. No invented stats, awards, or partners.
- Never name a competitor or frame one negatively. State your own value.

### 4. Generate the statics in all three sizes

Use an image generator (Nano Banana or gpt-image-2) for the photographic base,
then compose the 8 layers over it. Produce every approved angle in all three
placement sizes:

| Size | Placement |
|---|---|
| 1080x1350 (4:5) | Feed (Facebook + Instagram) |
| 1080x1080 (1:1) | Feed square, right-column, marketplace |
| 1080x1920 (9:16) | Stories and Reels |

When prompting the base image, explicitly request "no text, no logos, no
watermarks" and leave negative space where the headline and CTA will sit. The
layers are composed on top, not generated into the image.

## Output / artifact

```
out/creatives/<batch>/
  <angle-id>-<size>.png        one PNG per angle per size
  manifest.json
```

`manifest.json` is the contract the rest of the stack reads. One entry per
rendered file:

```json
{
  "batch": "2026-06-16-niche-launch",
  "created": "2026-06-16T10:00:00Z",
  "source_angles": [
    {
      "angle_id": "A1",
      "persona": "first-time founder evaluating tools",
      "frame": "authority",
      "library_evidence": "3 competitors run this hook 60+ days (heuristic)"
    }
  ],
  "creatives": [
    {
      "angle_id": "A1",
      "size": "1080x1350",
      "path": "out/creatives/2026-06-16-niche-launch/A1-1080x1350.png",
      "primary_text": "...",
      "headline": "...",
      "sub_line": "...",
      "cta": "Book a Free Consult",
      "approved": false
    }
  ]
}
```

Every creative starts `"approved": false`. `campaign-builder` consumes only
manifest entries marked `"approved": true`.

## Gate

Human approval, ONE batch at a time.

1. Render the batch.
2. Open the rendered PNGs for the operator to view (do not approve from HTML or
   CSS alone, look at the actual pixels).
3. The operator marks which creatives pass by setting `"approved": true` in
   `manifest.json`.
4. Only then may `campaign-builder` use them.

Do not start a second batch until the current one is approved or killed. Do not
push creatives into a campaign yourself. This skill ends at the manifest.

## Self-review (before showing the operator)

Rate each creative 0-10 against this list. Below 8, redo it.

- [ ] All 8 layers present
- [ ] Persona readable in 2 seconds
- [ ] Headline scroll-stops and is specific, not generic
- [ ] Sub-line names only verified proof points
- [ ] CTA is action-clear and offer-specific
- [ ] Brand lockup top-left, trust logos stacked
- [ ] Negative space respected (no text crammed into busy image areas)
- [ ] Mobile-readable (mentally preview at 360x450)
- [ ] Zero em dashes in any copy
- [ ] Dimensions exact (verify with `sips -g pixelWidth -g pixelHeight <file>`)

## Forbidden patterns

1. Shipping the photographic base as the ad (no layers = not an ad).
2. Batch-generating 4+ images before one format is approved.
3. Generic "Click Here" / "Learn More" CTAs when a specific action is clearer.
4. Em dashes in ad copy, anywhere, for any account.
5. Unverified claims in sub-lines or trust stacks. Trace it or cut it.
6. Naming or negatively framing a competitor in copy.
7. AI-recreated logos. Use the real brand and partner logo files only.
8. Asking "want me to do the next one?" mid-flow. Run end to end to an
   approval-ready batch, then stop at the gate.

## Acceptance (dry-run check)

In a scratch session, invoke the skill for a sample niche and offer (for example,
"a local meal-prep service in a mid-size city"). Confirm, with no campaign
created and no live account touched:

1. It returns 3 to 5 distinct angles, each with persona + frame + hook.
2. The drafted copy contains zero em dashes
   (`grep -RP "\x{2014}" out/creatives/<batch>/manifest.json` returns nothing).
3. `out/creatives/<batch>/manifest.json` exists and lists every angle in all
   three sizes (1080x1350, 1080x1080, 1080x1920) with a `path`, `cta`, and
   `"approved": false`.
4. No `ads_create_*` tool was called.

## References

- `references/brand-extraction-and-competitor-scrape.md`: load when the brand has
  no kit on disk, or when competitor Ad Library intel should inform the angles
  before drafting copy.

## Prerequisites

- Meta Ad Library access via the connected MCP (`ads_library_search`). See
  `docs/setup-guide.md`.
- An image generator: Nano Banana or gpt-image-2 for photographic bases.
- An HTML-to-PNG compositor (for example Puppeteer / headless Chromium) to render
  the 8 layers at exact pixel dimensions.
- Real brand and partner logo files. Never fabricate a logo.
