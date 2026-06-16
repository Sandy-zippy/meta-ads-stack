# Structure templates - neutral 3-tier campaign YAML

Author each campaign as a YAML spec first (reviewable, version-controllable), then
deploy via the Meta MCP write tools in the exact order in `SKILL.md`. These
templates are vendor-neutral. Every `${...}` placeholder is filled from
`config/accounts.yaml`; no real account, pixel, or page IDs appear here.

Conventions used below:

- `${ad_account_id}` -> `account.ad_account_id` (e.g. `act_XXXXXXXXXX`)
- `${page_id}` -> `account.page_id`
- `${pixel_id}` -> `account.pixel_id`
- `${currency}` -> `account.currency`
- `${optimization_event}` -> `targets.optimization_event` (e.g. `Lead`)
- `${target_cpl}` -> `targets.target_cpl`
- `${test_budget_per_adset}` -> `targets.test_budget_per_adset`
- `${scale_budget_start}` -> `targets.scale_budget_start`
- `${location_types}` -> `geo.location_types` (e.g. `[home, recent]`)
- `${radius_km}` -> `geo.radius_km`
- `${advantage_audience}` -> `geo.advantage_audience` (0 = OFF, the geo-locked default)
- `${landing_url}` -> your offer's landing page URL

Budget unit note: the Meta API takes budgets in the currency's MINOR unit (e.g.
cents, paise). Multiply the config value by 100 before sending. So a
`test_budget_per_adset` of 600 becomes `60000`. The placeholders below are written
as `${...}_minor` where the minor-unit conversion applies.

UTM template, on every link, every tier:

```
utm_source=facebook&utm_medium=cpc&utm_campaign={{campaign.name}}&utm_content={{ad.id}}&utm_term={{adset.id}}
```

No em dashes anywhere in primary text, headlines, or descriptions.

---

## Tier 1 - ABO testing campaign

One creative per ad set, equal budget per ad set, kill bottom 2 around day 3.
Budget lives at the ad-set level (ABO), never at the campaign level here.

```yaml
testing_campaign:
  name: "Test_${vertical}_${iso_week}"     # e.g. Test_education_2026-W24
  objective: OUTCOME_LEADS                  # OUTCOME_SALES for e-comm purchase
  status: PAUSED                            # ALWAYS paused on create
  buying_type: AUCTION
  bid_strategy: LOWEST_COST_WITHOUT_CAP
  special_ad_categories: []                 # set if in a regulated category
  # No campaign budget: ABO means budget at ad-set level.

  ad_sets:
    - name: "Test_${audience_label}_${concept_id}"
      budget_daily: ${test_budget_per_adset}_minor   # equal across all test ad sets
      optimization_goal: OFFSITE_CONVERSIONS
      billing_event: IMPRESSIONS
      destination_type: WEBSITE
      promoted_object:
        pixel_id: "${pixel_id}"
        custom_event_type: ${optimization_event}      # e.g. LEAD
      targeting:
        age_min: ${age_min}
        age_max: ${age_max}
        genders: []                          # [] = all
        geo_locations:
          # Local/geo-locked: custom radius. National: use countries/regions instead.
          custom_locations:
            - latitude: ${center_lat}
              longitude: ${center_lon}
              radius: ${radius_km}
              distance_unit: kilometer
              country: ${country_code}
          location_types: ${location_types}  # [home, recent] for local; never travel_in alone
        publisher_platforms: [facebook, instagram]
        facebook_positions: [feed, facebook_reels, story, profile_feed]
        instagram_positions: [stream, story, reels, profile_feed]
        targeting_automation:
          advantage_audience: ${advantage_audience}    # 0 = OFF for geo-locked
      attribution_spec:
        - event_type: CLICK_THROUGH
          window_days: 7                     # 1 for high-velocity tests
      ads:
        - name: "${ad_id}_${persona}_${frame}"
          status: PAUSED
          creative:
            object_story_spec:
              page_id: "${page_id}"
              link_data:
                link: "${landing_url}?utm_source=facebook&utm_medium=cpc&utm_campaign={{campaign.name}}&utm_content={{ad.id}}&utm_term={{adset.id}}"
                message: |
                  <PRIMARY TEXT, 90-125 chars, hook + proof + soft CTA, no em dashes>
                name: "<HEADLINE, <= 40 chars>"
                description: "<LINK DESCRIPTION, <= 30 chars>"
                call_to_action:
                  type: LEARN_MORE           # or BOOK_NOW, APPLY_NOW, GET_QUOTE, SHOP_NOW
                  value:
                    link: "${landing_url}?utm_source=facebook&utm_medium=cpc&utm_campaign={{campaign.name}}&utm_content={{ad.id}}"
                image_path: "out/creatives/${batch}/${ad_id}-1080x1350.png"

    # Duplicate the ad_set block above per concept under test.
    # Recommended: 3-5 ad sets per cycle, 1 unique creative each, equal budget.
```

**Testing rules baked in:** equal ad-set budgets, single creative per ad, no
asset-mixed dynamic creative in testing, kill bottom 2 by CTR + landing-page-view
rate after roughly `3-4 x test_budget_per_adset` spend per ad set, top 2 by CPL
graduate to scale.

---

## Tier 2 - CBO scale campaign

Graduated winners only. 1-3 ad sets, 3-5 proven creatives per ad set. Budget at
the campaign level (CBO). Scale +20% every 3-4 days.

```yaml
scale_campaign:
  name: "Scale_${vertical}_${year}"
  objective: OUTCOME_LEADS
  status: PAUSED                             # paused on create; activate separately
  buying_type: AUCTION
  bid_strategy: LOWEST_COST_WITHOUT_CAP
  daily_budget: ${scale_budget_start}_minor  # campaign-level; +20% every 3-4 days
  campaign_budget_optimization: true         # CBO ON

  ad_sets:
    - name: "${audience_a_label}"            # e.g. an audience/persona split
      # No ad-set budget when CBO is on.
      optimization_goal: OFFSITE_CONVERSIONS
      billing_event: IMPRESSIONS
      destination_type: WEBSITE
      promoted_object:
        pixel_id: "${pixel_id}"
        custom_event_type: ${optimization_event}
      targeting:
        age_min: ${a_age_min}
        age_max: ${a_age_max}
        geo_locations:
          custom_locations:
            - latitude: ${center_lat}
              longitude: ${center_lon}
              radius: ${radius_km}
              distance_unit: kilometer
              country: ${country_code}
          location_types: ${location_types}
        publisher_platforms: [facebook, instagram]
        targeting_automation:
          advantage_audience: ${advantage_audience}
      ads:
        # 3-5 graduated winning creatives (from Tier 1). Reference approved manifest entries.
        - { name: "${win_1}", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#${win_1}" }
        - { name: "${win_2}", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#${win_2}" }
        - { name: "${win_3}", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#${win_3}" }

    - name: "${audience_b_label}"            # optional second audience split
      optimization_goal: OFFSITE_CONVERSIONS
      billing_event: IMPRESSIONS
      destination_type: WEBSITE
      promoted_object:
        pixel_id: "${pixel_id}"
        custom_event_type: ${optimization_event}
      targeting:
        age_min: ${b_age_min}
        age_max: ${b_age_max}
        geo_locations:
          custom_locations:
            - latitude: ${center_lat}
              longitude: ${center_lon}
              radius: ${radius_km}
              distance_unit: kilometer
              country: ${country_code}
          location_types: ${location_types}
        publisher_platforms: [facebook, instagram]
        targeting_automation:
          advantage_audience: ${advantage_audience}
      ads:
        - { name: "${win_4}", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#${win_4}" }
        - { name: "${win_5}", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#${win_5}" }
```

**Scale rules baked in:** 1-3 ad sets max, 3-5 creatives per ad set, +20% per 3-4
days vertical, stop vertical when frequency > 3.0 or CTR drops > 30% from
baseline, then scale horizontally (duplicate, never edit a winner).

---

## Tier 3 - Retargeting campaign

Warm audiences only. Build the custom audiences first (via
`ads_create_custom_audience`), then reference them. Each custom audience must be
>= 1,000 users or Meta will not deliver well.

```yaml
retargeting_campaign:
  name: "Retarget_${vertical}_${year}"
  objective: OUTCOME_LEADS                   # or OUTCOME_SALES for e-comm
  status: PAUSED
  buying_type: AUCTION
  bid_strategy: LOWEST_COST_WITHOUT_CAP
  daily_budget: ${retarget_budget}_minor     # typically 10-20% of scale budget
  campaign_budget_optimization: true

  custom_audiences:                          # create these first, then reference by id
    - { ref: engagers_90d,  source: page_and_ig_engagers, retention_days: 90 }
    - { ref: visitors_180d, source: pixel_all_visitors,   retention_days: 180 }
    - { ref: leads_not_bought_180d, source: pixel_lead_minus_purchase, retention_days: 180 }

  ad_sets:
    - name: "Warm_${vertical}"
      optimization_goal: OFFSITE_CONVERSIONS
      billing_event: IMPRESSIONS
      destination_type: WEBSITE
      promoted_object:
        pixel_id: "${pixel_id}"
        custom_event_type: ${optimization_event}
      targeting:
        custom_audiences: [engagers_90d, visitors_180d, leads_not_bought_180d]
        # Exclude existing customers/converters so you do not pay to retarget buyers.
        excluded_custom_audiences: [purchasers_180d]
        geo_locations:
          custom_locations:
            - latitude: ${center_lat}
              longitude: ${center_lon}
              radius: ${radius_km}
              distance_unit: kilometer
              country: ${country_code}
          location_types: ${location_types}
        publisher_platforms: [facebook, instagram]
        targeting_automation:
          advantage_audience: 0              # never expand a retargeting pool
      ads:
        - { name: "Retarget_offer_1", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#retarget_1" }
        - { name: "Retarget_offer_2", status: PAUSED, creative_ref: "out/creatives/${batch}/manifest.json#retarget_2" }
```

---

## National (non-geo-locked) variant

For national prospecting, replace the `custom_locations` block with a
country/region target and turn Advantage+ audience expansion on only if the
strategy proposal calls for it:

```yaml
        geo_locations:
          countries: ["${country_code}"]     # or regions/cities arrays
          location_types: [home, recent]
        targeting_automation:
          advantage_audience: ${advantage_audience}   # 1 only for broad national e-comm
```

Cold prospecting audience size: aim 1-5M. Under 1M starves learning; over 50M
dilutes signal.

---

## Read-back verification fields

After build, read each entity back (campaign, ad sets, ads) and confirm every
field below matches the spec. Report any diff before handing off for activation.

| Field | Where | Must equal |
|---|---|---|
| status | campaign, ad set, ad | PAUSED |
| objective | campaign | spec objective |
| campaign_budget_optimization | campaign | true for CBO scale/retarget, false/absent for ABO test |
| daily_budget (CBO) / budget_daily (ABO) | campaign or ad set | config value x 100 (minor units) |
| optimization_goal | ad set | OFFSITE_CONVERSIONS |
| promoted_object.custom_event_type | ad set | `${optimization_event}` |
| promoted_object.pixel_id | ad set | `${pixel_id}` |
| geo radius + custom_locations | ad set | `${radius_km}` and configured center |
| location_types | ad set | `${location_types}` (never travel_in alone) |
| advantage_audience | ad set | `${advantage_audience}` (0 for geo-locked) |
| attribution_spec window_days | ad set | 7 (lead-gen) or 1 (high-velocity test) |
| UTMs on link + CTA link | ad creative | full UTM template, both links |
