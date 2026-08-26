# Bivariate choropleth for Iowa census tracts: % uninsured x % below poverty
# Unlike the income x Gini map, both axes here cap out at tract level in the
# Census API (no block-group data exists for these tables), so this renders
# at tract resolution end-to-end -- no repeat-across-parent-geometry trick
# needed. See doc/iowa-health-inequality-data.md for the research behind this.
library(tidyverse)
library(magrittr)
library(sf)
library(tigris)
library(duckdb)
library(viridis)
library(cowplot)

options(tigris_use_cache = TRUE)

default_font_color <- "#4e4d47"
default_background_color <- "#f5f5f2"
default_caption <- paste0(
  "Code: github.com/grssnbchr/bivariate-maps-ggplot2-sf (Iowa health extension)\n",
  "Geometries: US Census Bureau TIGER/Line; ",
  "Data: ACS 5-year estimates 2020-2024, tables S2701 & S1701"
)

## ---- 1. Read ACS data from DuckDB ----------------------------------------
con <- dbConnect(duckdb(), "acs.duckdb", read_only = TRUE)

uninsured <- dbGetQuery(con, "
  SELECT geo_id, s2701_c05_001e AS pct_uninsured
  FROM raw.acs_s2701_c05_001e_tract
  WHERE year = 2024
") %>%
  mutate(GEOID = str_sub(geo_id, 10)) # strip '1400000US' prefix

poverty <- dbGetQuery(con, "
  SELECT geo_id, s1701_c03_001e AS pct_poverty
  FROM raw.acs_s1701_c03_001e_tract
  WHERE year = 2024
") %>%
  mutate(GEOID = str_sub(geo_id, 10))

dbDisconnect(con, shutdown = TRUE)

## ---- 2. Fetch Iowa tract geometry from TIGER/Line -------------------------
iowa_tract_geo <- tracts(state = "IA", cb = TRUE, year = 2024) %>%
  select(GEOID, geometry)

## ---- 3. Join both health variables onto tract geometry --------------------
health_geo <- iowa_tract_geo %>%
  left_join(uninsured %>% select(GEOID, pct_uninsured), by = "GEOID") %>%
  left_join(poverty %>% select(GEOID, pct_poverty), by = "GEOID") %>%
  filter(!is.na(pct_uninsured), !is.na(pct_poverty))

cat("Tracts with complete data:", nrow(health_geo), "\n")

## ---- 4. Map theme (same as the Swiss original / income map) --------------
theme_map <- function(...) {
  theme_minimal() +
    theme(
      text = element_text(color = default_font_color),
      axis.line = element_blank(),
      axis.text.x = element_blank(),
      axis.text.y = element_blank(),
      axis.ticks = element_blank(),
      panel.grid.major = element_line(color = "#dbdbd9", size = 0.2),
      panel.grid.minor = element_blank(),
      plot.background = element_rect(fill = default_background_color, color = NA),
      panel.background = element_rect(fill = default_background_color, color = NA),
      legend.background = element_rect(fill = default_background_color, color = NA),
      plot.margin = unit(c(.5, .5, .2, .5), "cm"),
      panel.border = element_blank(),
      legend.title = element_text(size = 11),
      legend.text = element_text(size = 9, hjust = 0, color = default_font_color),
      plot.title = element_text(size = 15, hjust = 0.5, color = default_font_color),
      plot.subtitle = element_text(size = 10, hjust = 0.5, color = default_font_color),
      plot.caption = element_text(size = 7, hjust = .5, color = "#939184"),
      ...
    )
}

## ---- 5. Bivariate color scale (identical 3x3 palette as the other maps) --
bivariate_color_scale <- tibble(
  "3 - 3" = "#3F2949", # high poverty, high uninsured
  "2 - 3" = "#435786",
  "1 - 3" = "#4885C1", # low poverty, high uninsured
  "3 - 2" = "#77324C",
  "2 - 2" = "#806A8A", # medium poverty, medium uninsured
  "1 - 2" = "#89A1C8",
  "3 - 1" = "#AE3A4E", # high poverty, low uninsured
  "2 - 1" = "#BC7C8F",
  "1 - 1" = "#CABED0" # low poverty, low uninsured
) %>%
  gather("group", "fill")

quantiles_poverty <- health_geo %>%
  st_drop_geometry() %>%
  pull(pct_poverty) %>%
  quantile(probs = seq(0, 1, length.out = 4), na.rm = TRUE)

quantiles_uninsured <- health_geo %>%
  st_drop_geometry() %>%
  pull(pct_uninsured) %>%
  quantile(probs = seq(0, 1, length.out = 4), na.rm = TRUE)

health_geo %<>%
  mutate(
    poverty_quantiles = cut(pct_poverty, breaks = quantiles_poverty, include.lowest = TRUE),
    uninsured_quantiles = cut(pct_uninsured, breaks = quantiles_uninsured, include.lowest = TRUE),
    group = paste(as.numeric(poverty_quantiles), "-", as.numeric(uninsured_quantiles))
  ) %>%
  left_join(bivariate_color_scale, by = "group")

## ---- 6. Draw the map -------------------------------------------------------
map <- ggplot(data = health_geo) +
  geom_sf(aes(fill = fill), color = "white", size = 0.05) +
  scale_fill_identity() +
  labs(
    x = NULL, y = NULL,
    title = "Iowa's regional health inequality",
    subtitle = "Percent uninsured and percent below poverty by Census tract, 2020-2024 ACS",
    caption = default_caption
  ) +
  theme_map()

## ---- 7. Legend --------------------------------------------------------------
legend_data <- bivariate_color_scale %>%
  separate(group, into = c("poverty", "uninsured"), sep = " - ") %>%
  mutate(poverty = as.integer(poverty), uninsured = as.integer(uninsured))

legend <- ggplot() +
  geom_tile(data = legend_data, mapping = aes(x = poverty, y = uninsured, fill = fill)) +
  scale_fill_identity() +
  labs(x = "Higher poverty ⟶", y = "Higher uninsured ⟶") +
  theme_map() +
  theme(axis.title = element_text(size = 6)) +
  coord_fixed()

## ---- 8. Combine and save ---------------------------------------------------
final_map <- ggdraw() +
  draw_plot(map, 0, 0, 1, 1) +
  draw_plot(legend, 0.05, 0.075, 0.2, 0.2)

ggsave("iowa-health-bivariate-map.png", final_map, width = 8, height = 6.5, dpi = 300,
       bg = default_background_color)

cat("Saved iowa-health-bivariate-map.png\n")
