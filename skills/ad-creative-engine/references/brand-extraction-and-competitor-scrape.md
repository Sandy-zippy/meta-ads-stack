# Brand extraction + competitor ad scrape

Load this when the brand has no kit on disk, or when competitor intel should
inform the angles before you draft copy. It produces two things: a verified brand
kit, and a short competitive brief that feeds step 2 of the main tool-chain.

## Hard rules

1. Never use AI-approximated logos. Logos must be the actual brand files
   (PNG/SVG) from the website or the owner. No real logo means STOP and ask.
2. Never proceed to creative work on an unverified brand kit. Confirm it first.
3. Verify every claim before it enters ad copy. If you cannot source it, do not
   use it.

## Brand extraction

`WebFetch` the brand's website and extract:

- Colors (as HEX): primary, secondary, accent/CTA, background, heading text,
  body text.
- Typography: heading font + weights, body font + weights, source (Google Fonts,
  Adobe, or self-hosted).
- Logos (from `<img>`, `<link rel="icon">`, og:image, the header): primary logo
  URL, favicon/mark, light-bg and dark-bg variants, dimensions.
- Messaging: tagline / value prop, headline patterns, tone, trust signals
  (certifications, partnerships, awards), CTA button text patterns.

## Logo preparation (do not skip)

For each logo, download the actual file (SVG preferred, transparent PNG
acceptable). Variants needed for ads: light-bg, dark-bg, icon-only, full lockup.

If a variant is missing (for example no white version for a dark ad), do not
fabricate it with a color inversion (it produces garbage). Ask for the real file.

## brand-kit.md format

Write a `brand-kit.md` next to the logos:

```markdown
# [Brand] Brand Kit

## Colors
| Role | HEX | Usage |
|------|-----|-------|
| Primary / Secondary / Accent-CTA / Background / Text Heading / Text Body | #XXXXXX | ... |

## Typography
- Headings: [family] weights [...]
- Body: [family] weights [...]
- Source: [...]

## Logos
- Primary / Icon / Light-BG / Dark-BG: paths (flag MISSING variants)

## Messaging
- Tagline, tone, trust signals, CTA patterns

## Positioning Rules
- Brand-specific do/don't rules
- Verified vs unverified claims
```

Confirm the kit with the operator before any creative work.

## Competitor ad scrape

### Meta Ad Library (primary)

Use `ads_library_search` via the connected MCP. The Ad Library website is a
JavaScript app, so `WebFetch` on the library URL is a dead end. Per competitor
capture:

- Run duration (longevity is a profitability proxy, a heuristic, not proof).
- Formats in rotation (static, carousel, video).
- Hooks and the first-line patterns.
- Offer and CTA patterns.
- Number of active variations (testing velocity).

### Output: competitive brief

A short brief that feeds step 2 of the main workflow:

- Market gaps (angles nobody is running).
- Proven patterns to adapt and improve.
- Losing patterns to avoid.
- 2 to 3 recommended angles with the reasoning behind each.
