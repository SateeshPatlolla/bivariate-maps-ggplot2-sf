# Iowa Bivariate Maps — Build Log & How-To

Companion to [`iowa-block-group-bivariate-map.md`](./iowa-block-group-bivariate-map.md) (income/Gini feasibility research), [`iowa-health-inequality-data.md`](./iowa-health-inequality-data.md) (health feasibility research), [`../docs/adr/0001-tract-level-gini-for-block-groups.md`](../docs/adr/0001-tract-level-gini-for-block-groups.md), and [`../docs/adr/0002-acs-only-health-inequality-pairing.md`](../docs/adr/0002-acs-only-health-inequality-pairing.md). This doc records what was actually built, so it can be rerun or modified later. Two maps now share this pipeline; the income map is documented first, the health map in its own section below.

## What this produces

- `iowa/iowa-bivariate-map.png` — a bivariate choropleth of all 2,703 Iowa Census **block groups**, colored by median household income x income inequality, using the same 9-color hex scale, theme, and `geom_tile()` legend as the original Swiss map in `analysis/index.Rmd`.
- `iowa/iowa-health-bivariate-map.png` — a second bivariate choropleth of all 896 Iowa Census **tracts**, colored by percent uninsured x percent below poverty, same visual system.

## Pipeline shape

```
Census API ──(acs-census-ingest, Python)──> iowa/acs.duckdb ──(build_map.R, R)──> iowa-bivariate-map.png
                                                    ^
                              tigris (R) fetches block-group + tract geometry directly from TIGER/Line
```

Two languages, two tools, one output. `acs-census-ingest` (https://github.com/bargstadt/acs-census-ingest) only does tabular ingest — no geometry — so shapefiles are fetched separately in R via `tigris`, matching the pattern of the original repo (data + geodata joined by ID).

## Files

| File | Purpose |
|---|---|
| `iowa/config.yml` | `acs-census-ingest` config: which states/variables/geographies to pull |
| `iowa/.env` | `CENSUS_API_KEY=...` — gitignored, never committed |
| `iowa/acs.duckdb` | Output of the ingest step — gitignored (regenerate via `acs-ingest run`) |
| `iowa/acs.manifest.json` | Run metadata (row counts, year ranges) — gitignored |
| `iowa/build_map.R` | Reads DuckDB + fetches shapefiles + builds the map |
| `iowa/iowa-bivariate-map.png` | Final output |
| `CONTEXT.md` | Glossary: Block Group, Tract, Gini (this project), Bivariate Color Scale |
| `docs/adr/0001-tract-level-gini-for-block-groups.md` | Why Gini is tract-level, repeated across block groups |

## One-time setup

```bash
# Python side
pip3 install "git+https://github.com/bargstadt/acs-census-ingest.git"

# R side (system libs, if not already present — this repo's environment needed all of these)
brew install udunits gdal geos proj cmake
Rscript -e 'install.packages("Rcpp", repos="https://cloud.r-project.org")'   # sf's `units` dep needs Rcpp >= 1.1.0
Rscript -e 'install.packages(c("sf","tigris"), repos="https://cloud.r-project.org")'
```

Get a free Census API key at https://api.census.gov/data/key_signup.html and put it in `iowa/.env`:

```
CENSUS_API_KEY=your_key_here
```

## Rerunning end-to-end

```bash
cd iowa
acs-ingest run --verbose      # re-pulls from Census API into acs.duckdb (picks up .env automatically)
Rscript build_map.R           # rebuilds iowa-bivariate-map.png
```

`acs-ingest run` always does a full replace (no incremental state), so it's safe to rerun any time — e.g. once a new ACS 5-year vintage is released.

## What each stage does, in order

1. **`config.yml`** tells `acs-census-ingest` to pull two ACS variables for Iowa (`states: [IA]`):
   - `B19013_001E` (median household income) at `block_group` — the income axis, true block-group resolution.
   - `B19083_001E` (Gini Index) at `tract` — the inequality axis. **Census does not publish Gini below tract level**, which is why this isn't also `block_group` (see the ADR).
2. **`acs-ingest run`** hits the Census API, writes `raw.acs_b19013_001e_block_group` and `raw.acs_b19083_001e_tract` tables into `acs.duckdb`. Income only resolved one valid year (2024, i.e. the 2020–2024 5-year estimate); Gini resolved 15 years of history (2010–2024) since its variable label didn't change year to year — `build_map.R` filters this down to `year = 2024` to match.
3. **`build_map.R`**:
   - Reads both tables from DuckDB via the `duckdb` R package.
   - Strips the Census summary-level prefix from `geo_id` (`1500000US...` for block groups, `1400000US...` for tracts) to get the plain `GEOID` that matches `tigris` geometry.
   - Fetches block-group polygons via `tigris::block_groups(state = "IA", cb = TRUE, year = 2024)`.
   - Joins income directly on `GEOID`; derives each block group's parent tract as `substr(GEOID, 1, 11)` and joins Gini on that — so every block group in a tract gets the identical Gini value.
   - Buckets both variables into terciles, maps the `"gini_tercile - income_tercile"` combination to the same 9-color hex table used in `analysis/index.Rmd`.
   - Draws with `geom_sf()` + `scale_fill_identity()`, builds the legend with `geom_tile()`, combines both with `cowplot::draw_plot()` — structurally identical to the Swiss map's final section.

## Known limitation (by design, not a bug)

The inequality layer visibly "steps" at tract boundaries — every block group inside one tract shares one Gini value — while the income layer varies smoothly at true block-group resolution. This is the documented trade-off in [ADR 0001](../docs/adr/0001-tract-level-gini-for-block-groups.md), chosen over modeling an approximate per-block-group Gini from `B19001`'s binned income counts.

## How to modify

- **Change the inequality proxy** (e.g. switch to the B19001-modeled dispersion approach instead of tract Gini): add `B19001_*` variables to `config.yml` at `block_group` geography, compute the dispersion stat in `build_map.R` in place of the `gini` join, and update `CONTEXT.md` + supersede ADR 0001.
- **Change the color scale**: edit the `bivariate_color_scale` tibble in `build_map.R` — it's the same 9-value hex table as `analysis/index.Rmd`, so any change there should be mirrored here if you want the two maps to stay visually consistent.
- **Change geography** (e.g. a single county instead of the full state): `tigris::block_groups()` and the Census API both accept county-level filtering; narrow `config.yml`'s pull and add a county filter after fetching geometry.
- **Add annotations** (arrows/labels like the Swiss map has): port the `annotations` tibble + `pwalk()` loop from `analysis/index.Rmd` into `build_map.R`, with Iowa-specific coordinates.
- **Add a relief/terrain layer**: not implemented here (only briefly noted as feasible via `elevatr`/USGS 3DEP in the original research doc) — would need a new `geom_raster()` step mirroring the Swiss `relief` raster handling.

## Troubleshooting notes from this build

- `install.packages("sf")` failed twice before succeeding: first for missing `udunits2`/`cmake` system libraries (fixed via `brew install`), then because `units`' C++ code requires `Rcpp >= 1.1.0` and this machine had an older cached version (fixed via `install.packages("Rcpp")` first).
- `acs-census-ingest` isn't on PyPI — install via `pip install git+https://...` rather than a plain package name.

---

## Health inequality map (`build_health_map.R`)

Second map, same pipeline, added after [`iowa-health-inequality-data.md`](./iowa-health-inequality-data.md) established that ACS health/disability/poverty tables never populate below tract level for Iowa (confirmed live against the API — see that doc for the full table-by-table verification). Config for this map lives in the same `iowa/config.yml`, under a second report block.

### What's different from the income map

| | Income map | Health map |
|---|---|---|
| Geography | Block group (2,703), Gini repeated from parent tract | Tract (896) throughout, both axes |
| Axis 1 | `B19013_001E` median household income | `S2701_C05_001E` percent uninsured |
| Axis 2 | `B19083_001E` Gini index | `S1701_C03_001E` percent below poverty |
| Pairing structure | "level x inequality-of-that-level" | "rate x rate" (see [[Health Inequality Map]] in `CONTEXT.md`) |
| Resolution mismatch / repeat-across-parent trick | Yes (ADR 0001) | No — both axes are natively tract-level, no mismatch to paper over |
| Script | `build_map.R` | `build_health_map.R` |
| Output | `iowa-bivariate-map.png` | `iowa-health-bivariate-map.png` |

### Config added to `iowa/config.yml`

```yaml
  - name: bivariate_health_inequality
    variables:
      - code: S2701_C05_001E     # Percent uninsured - Subject Table, tract-level only
        geographies: [tract]
      - code: S1701_C03_001E     # Percent below poverty - Subject Table, tract-level only
        geographies: [tract]
```

Both are Subject Table variables (`S`-prefix, auto-routed to the `/acs/acs5/subject` endpoint by `acs-census-ingest`), and both are the Census Bureau's own pre-computed percentages — no manual summing of raw count cells needed, unlike a from-scratch B27001/B17001 computation would require.

### `build_health_map.R` walkthrough

Structurally a tract-only simplification of `build_map.R`:

1. Reads `raw.acs_s2701_c05_001e_tract` and `raw.acs_s1701_c03_001e_tract` from `acs.duckdb`, filtered to `year = 2024`.
2. Strips the `1400000US` tract prefix from `geo_id` to get `GEOID`.
3. Fetches Iowa tract geometry via `tigris::tracts(state = "IA", cb = TRUE, year = 2024)` (the income map's script already fetches tracts too, for the Gini join — same call, reused pattern).
4. Joins both variables directly onto tract `GEOID` — no parent-geography derivation needed, since there's only one geography in play.
5. Buckets both into terciles, reuses the identical 9-color hex table structure (relabeled poverty/uninsured instead of gini/income), same `theme_map()`, same `geom_tile()` legend, same `cowplot` combination.

### Rerunning

```bash
cd iowa
acs-ingest run --verbose      # re-pulls all 4 tables (income, gini, uninsured, poverty) into acs.duckdb
Rscript build_health_map.R    # rebuilds iowa-health-bivariate-map.png
```

### How to modify

- **Swap poverty for a genuine health outcome**: replace the `S1701_C03_001E` axis with a CDC PLACES tract-level measure (e.g. diabetes or poor-mental-health prevalence). This needs a new, separate ingest step outside `acs-census-ingest` (PLACES is a CDC/Socrata download, not a Census API pull) joined on `GEOID` the same way — see [ADR 0002](../docs/adr/0002-acs-only-health-inequality-pairing.md) and the PLACES section of `iowa-health-inequality-data.md` for the join mechanics.
- **Compute uninsured/poverty from raw counts instead of pre-computed percentages**: use `B27001_*` / `B17001_*` cell codes and derive the rate manually in `build_health_map.R` — only useful if you need an age/sex breakdown the Subject Table percentages collapse away.
- **Change geography to county**: both S2701 and S1701 are available at county too; swap `tracts()` for `counties()` in the script and `tract` for `county` in `config.yml`.
