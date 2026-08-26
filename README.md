Bivariate maps with ggplot2 and sf
===========================================

<img src="https://timogrossenbacher.ch/wp-content/uploads/2019/04/bm-thematic-bivariate-map-with-legend-1.png" width="100%" />

This is a fork of [Timo Grossenbacher and Angelo Zehr's original repo](https://github.com/grssnbchr/bivariate-maps-ggplot2-sf), which is the code and data for [the blog post and tutorial on how to create a bivariate choropleth map with R's `ggplot2` and `sf` packages](https://timogrossenbacher.ch/2019/04/bivariate-maps-with-ggplot2-and-sf). The original Switzerland income/Gini map lives in `analysis/` and is unchanged from upstream; instructions for it are in that post.

## Iowa extension

This fork extends the same bivariate-choropleth technique to U.S. Census data for the State of Iowa, in the `iowa/` folder:

* **`iowa-bivariate-map.png`** — median household income x income (in-)equality by Census block group, with Gini repeated from each block group's parent tract (Census doesn't publish Gini below tract level — see [`docs/adr/0001`](docs/adr/0001-tract-level-gini-for-block-groups.md)).
* **`iowa-health-bivariate-map.png`** — percent uninsured x percent below poverty by Census tract (see [`docs/adr/0002`](docs/adr/0002-acs-only-health-inequality-pairing.md)).

Data is pulled from the Census API via [`acs-census-ingest`](https://github.com/bargstadt/acs-census-ingest) into a local DuckDB file, geometry via the R `tigris` package, and both maps reuse the original project's `ggplot2`/`sf`/`cowplot` rendering approach.

See [`doc/iowa-pipeline-build-log.md`](doc/iowa-pipeline-build-log.md) for full setup and rerun instructions, and [`CONTEXT.md`](CONTEXT.md) for project terminology.

## License

License concerning the code and the maps produced: **CC-BY-SA**.
Data licenses: See `index.md` (Switzerland) and the ADRs linked above (Iowa; data is US Census Bureau ACS/TIGER, public domain).