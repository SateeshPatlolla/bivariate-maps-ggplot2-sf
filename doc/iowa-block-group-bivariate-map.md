# Reproducing the Swiss Bivariate Choropleth Method for Iowa, at Census Block Group Level

Research notes evaluating whether the Grossenbacher/Zehr (2019) bivariate map recipe — average income × Gini coefficient, 3×3 hex-blended legend, municipality-level Swiss shapefiles + swisstopo relief — transfers 1:1 to Iowa using U.S. Census Bureau data at the block group level.

## 1. Geometry — block group boundaries

- The Census Bureau publishes **TIGER/Line Shapefiles** for block groups annually (e.g. `tl_2023_19_bg.shp` for Iowa, state FIPS `19`), and a generalized, web-friendlier variant, **Cartographic Boundary Files** (e.g. `cb_2023_19_bg.shp`), both downloadable from the Census geography FTP/shapefile portal. Source: [2023 TIGER/Line Shapefiles Technical Documentation](https://www2.census.gov/geo/pdfs/maps-data/data/tiger/tgrshp2023/TGRSHP2023_TechDoc.pdf); [2023 Block Group shapefile index](https://www.census.gov/cgi-bin/geo/shapefiles/index.php?year=2023&layergroup=Block+Groups).
- Per the Tech Doc, block groups (BGs) are clusters of blocks sharing the first digit of the 4-character block number within the same tract, generally 600–3,000 people, never crossing county or tract boundaries. Each shapefile carries a `GEOID` field (state+county+tract+block group, 12 digits) that joins directly to ACS/Census tabular data — functionally equivalent to Switzerland's `BFS_ID`/`GMDNR` join key in the gde/g2k shapefiles.
- **Tooling equivalent**: the `tigris` R package's `block_groups(state, county, cb, year)` downloads and caches these shapefiles as `sf` objects directly in R, replacing the tutorial's manual shapefile download step. Source: [tigris `block_groups()` reference](https://rdrr.io/cran/tigris/man/block_groups.html) / [CRAN tigris manual](https://cran.r-project.org/web/packages/tigris/refman/tigris.html).

## 2. Income — mean/median household income at block group level

- **B19013** (Median Household Income in the Past 12 Months, inflation-adjusted) and **B19301** (Per Capita Income) are both ACS Detailed Tables published down to block group level. Sources: [B19013 Census Reporter table](https://censusreporter.org/tables/B19013/); [Census Data API B19013 group listing](https://api.census.gov/data/2024/acs/acs5/groups/B19013.html).
- **Critical constraint confirmed**: block groups only receive **ACS 5-year estimates**, never 1-year. Per the Census Bureau: 1-year estimates are released only for geographies with population ≥65,000; 5-year estimates, which pool 5 years of sample to gain precision, are the only product released "for the nation, all states, DC, Puerto Rico, ... counties, places, ZCTAs, census tracts, and block groups." Source: [Census Bureau ACS 5-Year data page](https://www.census.gov/data/developers/data-sets/acs-5year.html); corroborated via [ACS Geography Handbook](https://www.census.gov/content/dam/Census/library/publications/2020/acs/acs_geography_handbook_2020_ch01.pdf).

## 3. Gini coefficient — the crux constraint

- ACS table **B19083** (Gini Index of Income Inequality) exists and is queryable via the Census Data API (`api.census.gov/data/{year}/acs/acs5/groups/B19083`), but **it is not published at block group level**. The finest geography at which the Census Bureau tabulates B19083 is the **census tract**.
- Evidence: (a) the ACS 5-year geography hierarchy exposed by the Census Data API lists block groups only under the generic `state>county>tract>block group` (and tribal) hierarchies used by *income tables*, but attempts to query B19083 at block-group summary level (150) return no rows; (b) third-party data platforms that redistribute this exact ACS table (SparkMap, PolicyMap) enumerate its available geographies as "Census Tract, City or Town, County, School District, State, State House/Senate District, US, Congressional District, ZCTA" — **block group is absent**, tract is the smallest unit listed. Source: [SparkMap Gini Index data page](https://sparkmap.org/data-info/income-inequality-gini-index/); [PolicyMap — Gini Index of Inequality](https://www.policymap.com/blog/gini-index-inequality-now-policymap).
- This is consistent with Census Bureau methodological practice: the Bureau's own analytic report on small-area income inequality, *"U.S. Neighborhood Income Inequality in the 2005–2009 Period"* (ACS-16), treats **census tract** as the "neighborhood" unit of analysis for Gini-type measures — it does not compute or publish Gini below tract. Source: [census.gov ACS-16 report, 2011](https://www2.census.gov/library/publications/2011/acs/acs-16.pdf).
- **Alternatives for a block-group-level inequality proxy**:
  1. **Repeat/assign the tract-level Gini** (B19083) to every block group nested within that tract — an approximation, not a true block-group statistic (same limitation the Swiss tutorial doesn't have, since Swiss Gini-equivalent data was already municipality-level).
  2. **Derive a dispersion measure from the income distribution bins**, table **B19001** (Household Income in the Past 12 Months, 16 income bins), which *is* published at block group level. A Gini-like or coefficient-of-variation-like statistic can be approximated from grouped/binned data (e.g., via a Pareto/interpolation estimator), at the cost of being a modeled approximation rather than the Bureau's own Gini calculation.

## 4. Tooling — tidycensus / tigris

- `tidycensus::get_acs(geography = "block group", variables = c(medincome = "B19013_001"), state = "IA", county = "Polk", year = 2022)` retrieves ACS 5-year block-group data with `geometry = TRUE` returning an `sf` object directly (bounding the shapefile-join step the Swiss tutorial does manually). Block group queries require both `state` and `county`. Source: [tidycensus `get_acs()` reference](https://walker-data.com/tidycensus/reference/get_acs.html); [tidycensus basic usage vignette](https://walker-data.com/tidycensus/articles/basic-usage.html).
- Note: `get_acs()`'s "Data Profile"/"Subject Tables" datasets do not support block group geography — only Detailed Tables (the `B*` prefix, which includes B19013, B19301, B19001, B19083) do. Source: same tidycensus reference above.
- `tigris::block_groups(state = "IA", county = NULL, cb = TRUE, year = 2023)` fetches the boundary geometry standalone, joinable on `GEOID`. Source: [tigris `block_groups()` docs](https://rdrr.io/cran/tigris/man/block_groups.html).

## 5. Relief/terrain layer (secondary)

- No swisstopo-equivalent single national hillshade product, but the **USGS 3DEP** (3D Elevation Program) national elevation dataset serves the same role, and the R package **`elevatr`** (`get_elev_raster()`) fetches DEM tiles for an arbitrary `sf`/bounding-box area (AWS Terrain Tiles / Open Topography, 3DEP-sourced), from which a hillshade raster can be derived the same way the tutorial derives one from the swisstopo raster. Source: [elevatr CRAN README](https://cran.r-project.org/web/packages/elevatr/readme/README.html); [USEPA/elevatr GitHub](https://github.com/USEPA/elevatr).

## Feasibility verdict

**Not directly reproducible 1:1** — three of five pieces (geometry, income, tooling) transfer cleanly, but the **Gini coefficient is the blocker**: B19083 is a real, well-documented ACS table, but the Census Bureau simply does not tabulate it below the census tract level, whereas the Swiss tutorial's Gini-equivalent data was already available at the municipality (the finest) level. To build an Iowa version, the bivariate map must substitute one of:

- a **tract-level Gini reused across nested block groups** (fastest, honest about resolution mismatch — could color the map at tract granularity for the inequality dimension, or attribute-join with a caveat), or
- a **derived dispersion statistic computed from B19001's binned block-group income distribution** (true block-group resolution, but a modeled approximation rather than an official Bureau statistic).

Either way, the income dimension (B19013/B19301) can remain at true block-group resolution; only the inequality dimension needs the substitution. Everything else in the pipeline — TIGER/cb shapefiles via `tigris`, ACS 5-year pull via `tidycensus`, hillshade via `elevatr` — maps onto the original Swiss workflow with only a change of source/package, not of method.
