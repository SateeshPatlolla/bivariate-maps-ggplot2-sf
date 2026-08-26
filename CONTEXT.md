# Bivariate Maps (ggplot2 + sf)

Reproduces a bivariate choropleth (average income × income inequality) originally built for Swiss municipalities, now being extended to Iowa Census block groups.

## Language

**Block Group**:
The finest-grained geography in this project's Iowa map — a Census subdivision of a tract, typically a few hundred to a few thousand people. Plays the same visual role the Swiss *municipality* played in the original map: it's the unit each map polygon represents.
_Avoid_: Municipality (Swiss-only term), tract (a coarser, different geography)

**Tract**:
A Census geography one level coarser than a block group; several block groups nest inside one tract. In this project, tract is the finest geography at which the Census Bureau publishes a Gini coefficient (table B19083).
_Avoid_: Block group (finer, does not have official Gini)

**Gini (this project)**:
The inequality-axis value assigned to each Iowa block group. Because the Census Bureau does not publish Gini below tract level, this project assigns every block group its parent tract's official B19083 Gini value — so all block groups within one tract share an identical Gini figure. This is a deliberate resolution mismatch against the income axis (see [[0001-tract-level-gini-for-block-groups]]), not a per-block-group statistic.
_Avoid_: "Block-group Gini" (does not exist as an official figure)

**Bivariate Color Scale**:
The 3×3 hex-color lookup table that jointly encodes two binned variables (e.g. income tercile × Gini tercile, or uninsured tercile × poverty tercile) into a single fill color per polygon, as opposed to a univariate scale that encodes only one variable.

**Health Inequality Map**:
A second bivariate map in this project pairing percent uninsured (ACS S2701) with percent below poverty (ACS S1701) per Iowa census tract. Structurally different from the income × Gini map: both axes here are natively tract-level (no ACS health/poverty table publishes below tract), so this is a "rate × rate" pairing rendered at one uniform geography, not a "level × inequality-of-that-level" pairing with a repeated coarser axis. See [[0002-acs-only-health-inequality-pairing]].
_Avoid_: Conflating with the income × Gini map's block-group resolution — the health map is tract-resolution throughout.
