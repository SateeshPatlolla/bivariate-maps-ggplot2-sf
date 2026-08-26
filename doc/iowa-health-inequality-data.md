# Extending the Bivariate Method to Health Inequality in Iowa

Research notes evaluating whether the income × Gini bivariate recipe used in [`iowa-block-group-bivariate-map.md`](./iowa-block-group-bivariate-map.md) can be re-pointed at a **health**-inequality pairing for Iowa, using the same `acs-census-ingest` → DuckDB → `tigris`/`sf`/`ggplot2` pipeline. Findings below are from the Census Data API itself (queried live against `api.census.gov` with the project's own key from `iowa/.env`), plus CDC's PLACES program documentation for the non-Census complement.

## 1. Health-relevant ACS variables, and what geography each actually resolves at

The Census Data API accepts a `block group` geography predicate structurally for every Detailed Table (`B*`), including health ones — the same way it does for B19013. But structural acceptance is not the same as populated data, and that gap turned out to be the crux finding here (mirroring how B19083's *documented* tract floor was the crux for income). Verified live against Iowa (`state:19`), 2023 ACS 5-year:

| Table | Concept | Block group query | Tract query | Verdict |
|---|---|---|---|---|
| **B27001** | Health Insurance Coverage Status by Sex by Age (230 vars) | Accepted structurally, **0/2,703 Iowa block groups non-null** | 896/896 tracts non-null | Effectively **tract-level only**, despite being a B-table |
| **S2701** | Selected Characteristics of Health Insurance Coverage in the United States | `error: unknown/unsupported geography hierarchy` | 896/896 tracts non-null | **Tract-level only** (Subject Table — never goes to block group) |
| **B18101** | Sex by Age by Disability Status (158 vars) | Accepted structurally, **0/2,703 non-null** | 896/896 tracts non-null | Effectively **tract-level only** |
| **B17001** | Poverty Status in the Past 12 Months by Sex by Age (238 vars) | Accepted structurally, **0/2,703 non-null** (tested both `_001E` and `_002E`) | 896/896 tracts non-null | Effectively **tract-level only** |
| **S1701** | Poverty Status in the Past 12 Months | `error: unknown/unsupported geography hierarchy` | Works at tract | **Tract-level only** (Subject Table) |
| **B19001** (income bins, control) | Household Income in the Past 12 Months | 2,703/2,703 non-null | — | Confirms the query mechanism works; contrast case |
| **B01001** (age/sex, control) | Sex by Age | 2,703/2,703 non-null | — | Confirms the null pattern above is table-specific, not a query bug |

Two distinct mechanisms produce the same practical floor:
- **Subject Tables** (`S`-prefix, S2701 and S1701) reject the block-group predicate outright — this matches the existing repo doc's note that `tidycensus`'s Subject Tables dataset never supports block group.
- **Detailed Tables** (`B`-prefix: B27001, B18101, B17001) accept the block-group predicate but return **every cell as null statewide** — the Census Bureau simply never populates those cross-tabulated health/disability/poverty-by-sex-by-age tables at block-group resolution, likely a disclosure-avoidance/reliability suppression given how many age×sex×status cells they cross. This is a materially different failure mode from B19083 (which has no block-group *column* in the hierarchy at all) — here the column exists and the query succeeds, it's just empty.

There is **no health-insurance-type table (public vs. private) published below tract** either — B27002/B27003 (insurance by employment status) and B992701-style detail all sit in the same B27xxx/S2701 family and behave like B27001 above.

## 2. Is there a health analog to B19083's Gini?

**No.** The only ACS inequality/dispersion-index tables in the entire Detailed Table catalog are B19080–B19083 (income quintile shares, Gini), confirmed via the Bureau's own income-inequality data-tables page. Source: [Census Bureau — ACS Income Inequality Data Tables](https://www.census.gov/topics/income-poverty/income-inequality/data/data-tables/acs-data-tables.html) ("For data on income inequality and income by quintile, see Tables B19080, B19081, B19082 and B19083").

This isn't just an omission — it reflects a real conceptual mismatch. Gini is a shape-of-distribution statistic computed over a **continuous** variable (household income). B27001, B18101, and B17001 are cross-tabulations of **binary status variables** (insured/uninsured, disabled/not, in poverty/not) by sex and age band. There is no distribution to compute dispersion *over* — the only thing available is a **prevalence rate** (e.g., percent uninsured, computed as `B27001_005E+...(uninsured cells)/B27001_001E`). So a health bivariate map cannot reproduce "level × inequality-of-that-level" the way income × Gini does; the closest honest structure is **rate × rate** — pairing two different prevalence measures (e.g., % uninsured × % in poverty) as the two bivariate axes, the same way the *Swiss tutorial's* underlying method generalizes beyond income/Gini specifically to "any two correlated numeric variables per polygon."

## 3. CDC PLACES — a non-Census complement (scope note: different agency)

CDC's **PLACES** project (Population Level Analysis and Community Estimates, successor to 500 Cities) is the closest thing to granular health-*outcome* data (diabetes, obesity, poor mental health days, etc., not just insurance/poverty status), but it is a **CDC** product, not a Census Bureau one — a genuine scope expansion beyond "ACS only." Its estimates are model-based (multilevel regression and poststratification over BRFSS survey responses, poststratified using Census/ACS population and demographic data as covariates), released at **county, place, census tract, and ZCTA** — confirmed by the dataset naming and release structure on CDC's own portal (e.g., "PLACES: Census Tract Data (GIS Friendly Format)" on `data.cdc.gov`) and corroborated by CDC's *Preventing Chronic Disease* methodology writeups. Source: [CDC PLACES: Census Tract Data (GIS Friendly Format), 2024 release](https://data.cdc.gov/500-Cities-Places/PLACES-Census-Tract-Data-GIS-Friendly-Format-2024-/yjkw-uj5s); [CDC PCD — PLACES: Local Data for Better Health](https://www.cdc.gov/pcd/issues/2022/21_0459.htm).

**PLACES does not publish block group** — census tract is its finest geography, and tract-level PLACES files ship a `TractFIPS`/`LocationID` field in the standard `1400000USxxyyyzzzzzz`-style GEOID form, joinable directly to `tigris::tracts()` output on `GEOID` exactly like the existing pipeline already joins tract-level Gini. So PLACES would slot into this repo's pattern as a **second, parallel data source at the same tract resolution** the Gini axis already uses — not a Census API pull via `acs-census-ingest`, but a separate CSV/Socrata download joined the identical way.

## 4. Candidate variable pairs and what geography each renders at

| Candidate pair | Axis 1 | Axis 2 | Rendered geography | Repeat-across-parent needed? |
|---|---|---|---|---|
| **% uninsured × poverty rate** (both ACS) | B27001-derived uninsured share | B17001-derived poverty rate (or S1701's pre-computed `S1701_C03_001E`) | **Tract**, both axes | No — both axes are natively tract-level, so no resolution mismatch at all (unlike the income/Gini map) |
| **% with a disability × poverty rate** (both ACS) | B18101-derived disability share | B17001/S1701 poverty rate | **Tract**, both axes | No |
| **% uninsured (ACS, tract) × PLACES health outcome (CDC, tract)** | B27001-derived uninsured share | e.g. PLACES "no health insurance" or a comorbid outcome (diabetes, poor mental health) | **Tract**, both axes | No, but requires a second non-Census ingest step |
| Any of the above **rendered at block group** | — | — | Would require assigning every block group its parent tract's value on **both** axes (not just one, as in the income map) | Yes, on both axes — a bigger resolution downgrade than the current map |

Unlike the income × Gini map, there is no way to keep one axis at true block-group resolution here — **every** ACS health/poverty/disability variable checked above tops out at tract. So a health-inequality bivariate map is naturally a **tract-resolution** map end-to-end, not a block-group map with one repeated axis.

## Feasibility verdict

**Directly buildable, and structurally simpler than the income map** — because both plausible axes cap out at the same geography (tract), this sidesteps the resolution-mismatch problem that motivated ADR 0001 entirely; there's no "repeat across nested block groups" trick needed.

**Recommended next build**: `% uninsured (from B27001) × poverty rate (from B17001 or S1701_C03_001E)`, both at census tract, both pure-ACS via `acs-census-ingest` — no new data source, no CDC ingest, minimal new pipeline risk. Concretely, in `iowa/config.yml`, add:

- `B27001_*` (or the `S2701` subject-table percent-uninsured cell, if the ingest tool supports Subject Tables) at `tract` geography, alongside a small helper computation of `1 - (sum of "with coverage" cells)/B27001_001E` (or pull `S2701_C05_001E`, the Bureau's own pre-computed percent-uninsured estimate, if reachable — it avoids summing ~20 raw cells by hand).
- `B17001_002E` and `B17001_001E` (or `S1701_C03_001E`, the pre-computed poverty rate) at `tract` geography.
- No block-group pull for either variable — unlike the income map, this pipeline run needs exactly one geography level, and `build_map.R`'s tract-fetch (`tigris::tracts(state = "IA", year = 2024)`) already exists in the codebase for the Gini join, so the geometry side needs no new code, only a new join key set as the primary polygon instead of the block-group secondary one.

A **second-phase** option — swapping the poverty axis for a genuine CDC PLACES health-outcome measure — is worth flagging in a future ADR once the ACS-only version is working, since it's a strictly larger change (new non-Census data source, new join, new "which agency published this" caveat in `CONTEXT.md`) than the recommended first cut above.
