# Bivariate choropleth for Iowa block groups: median household income x Gini
# (Gini is only published at tract level by the Census Bureau, so every block
# group inherits its parent tract's Gini value -- see docs/adr/0001.)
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
  "Code: github.com/grssnbchr/bivariate-maps-ggplot2-sf (Iowa extension)\n",
  "Geometries: US Census Bureau TIGER/Line; ",
  "Data: ACS 5-year estimates 2020-2024 (income), 2024 vintage (tract Gini)"
)

## ---- 1. Read ACS data from DuckDB ----------------------------------------
con <- dbConnect(duckdb(), "acs.duckdb", read_only = TRUE)

income <- dbGetQuery(con, "
  SELECT geo_id, b19013_001e AS mean_income
  FROM raw.acs_b19013_001e_block_group
  WHERE year = 2024
") %>%
  mutate(GEOID = str_sub(geo_id, 10)) # strip '1500000US' prefix

gini <- dbGetQuery(con, "
  SELECT geo_id, b19083_001e AS gini
  FROM raw.acs_b19083_001e_tract
  WHERE year = 2024
") %>%
  mutate(TRACT_GEOID = str_sub(geo_id, 10)) # strip '1400000US' prefix

dbDisconnect(con, shutdown = TRUE)

## ---- 2. Fetch Iowa block group geometry from TIGER/Line -------------------
iowa_bg_geo <- block_groups(state = "IA", cb = TRUE, year = 2024) %>%
  select(GEOID, geometry)

## ---- 3. Join income (block group) and Gini (via parent tract) ------------
municipality_prod_geo <- iowa_bg_geo %>%
  left_join(income, by = "GEOID") %>%
  mutate(TRACT_GEOID = str_sub(GEOID, 1, 11)) %>%
  left_join(gini, by = "TRACT_GEOID") %>%
  filter(!is.na(mean_income), !is.na(gini))

cat("Block groups with complete data:", nrow(municipality_prod_geo), "\n")

## ---- 4. Map theme (same as the Swiss original) ----------------------------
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

## ---- 5. Bivariate color scale (identical 3x3 palette as the Swiss map) ---
bivariate_color_scale <- tibble(
  "3 - 3" = "#3F2949", # high inequality, high income
  "2 - 3" = "#435786",
  "1 - 3" = "#4885C1", # low inequality, high income
  "3 - 2" = "#77324C",
  "2 - 2" = "#806A8A", # medium inequality, medium income
  "1 - 2" = "#89A1C8",
  "3 - 1" = "#AE3A4E", # high inequality, low income
  "2 - 1" = "#BC7C8F",
  "1 - 1" = "#CABED0" # low inequality, low income
) %>%
  gather("group", "fill")

quantiles_gini <- income %>%
  inner_join(municipality_prod_geo %>% st_drop_geometry() %>% select(GEOID, gini), by = "GEOID") %>%
  pull(gini) %>%
  quantile(probs = seq(0, 1, length.out = 4), na.rm = TRUE)

quantiles_mean <- municipality_prod_geo %>%
  st_drop_geometry() %>%
  pull(mean_income) %>%
  quantile(probs = seq(0, 1, length.out = 4), na.rm = TRUE)

municipality_prod_geo %<>%
  mutate(
    gini_quantiles = cut(gini, breaks = quantiles_gini, include.lowest = TRUE),
    mean_quantiles = cut(mean_income, breaks = quantiles_mean, include.lowest = TRUE),
    group = paste(as.numeric(gini_quantiles), "-", as.numeric(mean_quantiles))
  ) %>%
  left_join(bivariate_color_scale, by = "group")

## ---- 6. Draw the map -------------------------------------------------------
map <- ggplot(data = municipality_prod_geo) +
  geom_sf(aes(fill = fill), color = "white", size = 0.05) +
  scale_fill_identity() +
  labs(
    x = NULL, y = NULL,
    title = "Iowa's regional income (in-)equality",
    subtitle = "Median household income and income (in-)equality by Census block group, 2020-2024 ACS",
    caption = default_caption
  ) +
  theme_map()

## ---- 7. Legend --------------------------------------------------------------
legend_data <- bivariate_color_scale %>%
  separate(group, into = c("gini", "mean"), sep = " - ") %>%
  mutate(gini = as.integer(gini), mean = as.integer(mean))

legend <- ggplot() +
  geom_tile(data = legend_data, mapping = aes(x = gini, y = mean, fill = fill)) +
  scale_fill_identity() +
  labs(x = "Higher inequality ⟶", y = "Higher income ⟶") +
  theme_map() +
  theme(axis.title = element_text(size = 6)) +
  coord_fixed()

## ---- 8. Combine and save ---------------------------------------------------
final_map <- ggdraw() +
  draw_plot(map, 0, 0, 1, 1) +
  draw_plot(legend, 0.05, 0.075, 0.2, 0.2)

ggsave("iowa-bivariate-map.png", final_map, width = 8, height = 6.5, dpi = 300,
       bg = default_background_color)

cat("Saved iowa-bivariate-map.png\n")
