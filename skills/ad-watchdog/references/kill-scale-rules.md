# Kill / Scale Rules

The numeric rulebook `ad-watchdog` applies to live insights. Every threshold here
is a heuristic distilled from how performance media buyers run lead-gen and
e-commerce accounts. Tune the numbers to your account by editing this file; the
skill reads thresholds from here, not from hardcoded values.

All currency comparisons are made against `targets.target_cpl` in
`config/accounts.yaml`, expressed in your account currency. "Events" means the
optimization event you set in `targets.optimization_event` (Lead, Purchase, etc).

---

## 1. The 50-events-per-week learning rule

This is the load-bearing constraint behind every other decision. Meta needs about
**50 optimization events per ad set per 7 days** to exit the learning phase and
deliver stable cost. Below that, cost numbers are noise and you should not kill or
scale on them yet.

### The math

```
weekly_events  = (daily_budget * 7) / cost_per_event
learning_ready = weekly_events >= 50
```

Rearranged, the minimum daily budget an ad set needs to have a chance of exiting
learning is:

```
min_daily_budget = (50 * cost_per_event) / 7   (about 7.1 x the cost per event)
```

### Worked tiers

Replace "units" with your account currency. The point is the ratio, not the
absolute number.

| Cost per event | Min daily budget per ad set | Realistic weekly events | Time to exit learning |
|---|---:|---:|---|
| Low (micro-conversion, cheap lead) | about 7 x cost per event | 50 to 100 | 5 to 7 days |
| Medium (qualified lead, low ticket) | about 7 to 10 x cost per event | 25 to 50 | 7 to 10 days |
| High (booking, high ticket) | about 7 to 14 x cost per event | 10 to 25 | 10 to 14 days |
| Very high (enterprise, luxury) | usually cannot reach 50/week | under 10 | will not exit; move the event up funnel |

### How the watchdog uses it

For every ad set the watchdog estimates `weekly_events` from spend and event
count over the window. Then:

- `weekly_events < 50` and the entity is young (under its tier's exit window):
  action `hold`, severity `low`, reason "still in learning, insufficient events to
  judge."
- `weekly_events < 50` but the entity is past its exit window: action `refresh` or
  `hold`, severity `medium`, reason "starved: budget x window cannot deliver 50
  events; raise budget, move event up funnel, or consolidate ad sets." The
  watchdog never raises budget itself; it only flags it.
- `weekly_events >= 50`: the kill/scale thresholds below are now valid for this
  entity.

Do not apply kill or scale rules to an entity that has not cleared 50 events.
This single guard prevents most premature kills.

---

## 2. Kill / scale thresholds (ad-set and ad level)

Apply only after the entity has >= 50 events in the window. Evaluate top to
bottom; the first matching row wins. CPL here is cost per your optimization event.

| Signal | Threshold | Action | Severity |
|---|---|---|---|
| CPL at or below 50% of target | hero performer | `scale` | high |
| CPL within target +/- 10% | healthy | `hold` | low |
| CPL 10% to 30% above target | watch zone | `hold` (refresh creative if no improvement in 3 days) | medium |
| CPL more than 30% above target, after meaningful spend | underperforming | `pause` | high |
| Frequency above 3.0 in a 7-day cold audience | early fatigue | `refresh` | medium |
| Frequency above 3.5 in a 7-day cold audience | hard fatigue | `pause` or `refresh` regardless of CPL | high |
| CTR down more than 30% week over week | creative decay | `refresh` | medium |
| CPM up more than 25% week over week without a scale change | auction pressure | `refresh` (check audience overlap, consider broadening) | medium |
| Hook rate (3-second video views / impressions) below 15% on video | weak scroll-stop | `pause` the ad | medium |

Notes on each signal:

- **"Meaningful spend"** for the CPL kill means the entity has spent at least
  enough to have produced the events it needed (it has cleared the 50-event gate,
  or has spent well past the point where a healthy ad would have converted). Do
  not kill a zero-conversion ad that has barely spent; that is a learning problem,
  not a loser.
- **Frequency** applies to cold prospecting audiences. Retargeting audiences run
  hot by design; do not flag them on frequency alone.
- **CTR decay and CPM rise** are week-over-week comparisons; the watchdog pulls a
  performance trend, not a single snapshot, to compute them.
- **Hook rate** only applies to video creatives. Skip it for static image ads.

---

## 3. Scale safety (informs the `scale` action, executed later by ad-optimizer)

The watchdog only proposes `scale`. When a human approves it and `ad-optimizer`
runs, these rules govern the actual write:

- Scale means **+20% on the budget-holding entity, never more per run**. Larger
  jumps reset the learning phase.
- **Never edit a winning ad** (copy, headline, creative, audience, bid, or event).
  Each of those edits resets ad-level learning. To scale, **duplicate** the
  winning ad set or campaign (which preserves the original's learning) and raise
  the duplicate's budget by 20%.
- Vertical scaling (+20% every 3 to 4 days on the same entity) has a practical
  ceiling around 4x to 6x the launch budget, or whenever frequency passes 3.0 or
  CTR drops more than 30% from baseline. Past that, scale horizontally (duplicate
  for a new audience or a fresh creative batch) instead of stacking budget.

---

## 4. What resets the learning phase (why scale = duplicate, not edit)

| Action | Resets learning? | Implication for the optimizer |
|---|---|---|
| Budget increase above 20% | yes | cap every scale at +20% per run |
| Budget increase 20% or less | no | this is the only safe budget lever |
| Adding a creative to an existing ad set | yes | duplicate the ad set instead |
| Editing copy or headline of a live ad | yes | duplicate the ad, never edit the winner |
| Changing audience or targeting | yes | duplicate, do not tweak in place |
| Changing bid strategy | yes | treat as a relaunch |
| Changing the optimization event | yes (severe) | relaunch, never edit |
| Brief pause then unpause (a few hours) | minimal | tolerated |

This table is why `ad-optimizer` scales by duplicate-then-+20% and only ever
pauses or duplicates; it never edits a live winning entity.
