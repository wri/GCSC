# Rebuild the 2020–2024 jdLUC factors

The three crop entry points and `rebuild.R` use base R. The bundled district inputs are sufficient to rebuild all nine factor tables. Python is needed for the independent verifier and to prepare those inputs again from the underlying archives.

## Run the release

Run these commands from the repository root. Extracting a Git archive preserves the original CSV bytes on Windows and Linux. The final argument lets R retain the published serialization whenever all independently calculated fields and jurisdiction keys agree within published precision.

```sh
git archive --format=tar --output=published.tar 4146ada05c1ba75906066f275e6e6d3e309b95cc data/jdLUC_emission_factors
mkdir published
tar -xf published.tar -C published
Rscript code/jdLUC/rebuild.R code/jdLUC/inputs rebuilt published/data/jdLUC_emission_factors
python code/jdLUC/verify_release.py code/jdLUC/inputs published/data/jdLUC_emission_factors rebuilt audit
Rscript code/jdLUC/check_examples.R published/data/jdLUC_emission_factors rebuilt
```

Use a separate output directory. Omitting the reference argument writes all calculated values at R's output precision. Each crop script accepts a prepared district file, an output directory and an optional published reference directory. For example, these commands isolate the effects of the district yield correction on the original palm footprint, then apply boundary deduplication as well.

```sh
Rscript code/jdLUC/oilp_global.R code/jdLUC/inputs/before_overlap/OILP.csv.gz palm_weighted published/data/jdLUC_emission_factors
Rscript code/jdLUC/oilp_global.R code/jdLUC/inputs/OILP.csv.gz palm_combined published/data/jdLUC_emission_factors
```

The equivalent individual entry points are `cocoa_Ghana_CIV.R` and `soy_South_America.R`. Individual runs write crop-specific yield flags. The release runner writes their union to `yield_estimates.csv`. The verifier independently calculates the donor pools, district production, emissions-to-production ratios and parent totals. It writes `coverage.csv` and `factor_comparison.csv.gz` with before, after and difference for each area, production, emission and factor value. Comparison keys include administrative level, all relevant GADM IDs, gas and reporting year. Printed rounding is allowed, including the three-significant-digit scientific notation in some older small gas factors.

## Source data

The [manifest](inputs/manifest.csv) gives the size, SHA-256 and source version of each input and published table. Archive entries identify their project-relative object keys, storage version or last-modified time and ETag. The original `yield_area_gadm2_spam20v2.csv` could not be located. The bundled files use the published district yields for cocoa and oil palm. A district absent from the published yield support remains eligible for a province or country estimate. The available soy district yields are the median of the published annual production-to-area ratios for each district. Across years, the maximum relative spread of those ratios is less than 0.000001%. These reconstructed yields do not independently verify the underlying MapSPAM extraction.

The prepared tables use one row per GADM district for cocoa and oil palm, and one row per district and reporting year for soy. `area__ha` is the production footprint. `LD` columns contain emissions assigned to deforestation under the archived rules and weighted across the reporting year and its previous 19 years. Annual weights increase from 1/400 to 39/400 in steps of 2/400. No gas component is reconstructed by subtraction. Both unassigned district groups retain their GADM parent and the original `ALL` label.

With access to the archive, these commands regenerate the inputs. In the examples, `cocoa` and `oilpalm` are directories containing the corresponding source files in the manifest. The Python tools use pandas, NumPy, pyogrio, GeoPandas, Shapely 2 and openpyxl.

```sh
python code/jdLUC/prepare_districts.py COCO published/data/jdLUC_emission_factors prepared/COCO.csv.gz --archive cocoa
python code/jdLUC/palm_boundaries.py oilpalm/palm_erase_intersect_250813.shp spatial
python code/jdLUC/prepare_districts.py OILP published/data/jdLUC_emission_factors prepared/OILP.csv.gz --archive oilpalm --spatial spatial
python code/jdLUC/prepare_districts.py OILP published/data/jdLUC_emission_factors prepared/before_overlap/OILP.csv.gz --archive oilpalm --before-overlap
python code/jdLUC/prepare_districts.py SOYB published/data/jdLUC_emission_factors prepared/SOYB.csv.gz
```

The geometry audit normalizes polygon representations, repairs invalid rings for the topology test, groups equal boundaries and uses a spatial index to test all remaining candidate pairs for shared interiors. It writes the map of identical feature IDs, the invalid-boundary list and the intersection ledger. The calculation checks that repeated measured features have the same hectares and discounted emissions. Unequal overlapping interiors require statistics on the actual overlapping pixels before any subtraction. In this archive, 2,555 polygon IDs had no GeoTrellis record. They contribute no recorded measurement. The independently retrieved full-precision XLSX export supplies the statistics for the 221,817 measured features.

If the original district yield table is recovered, pass `--yield-file` to the preparation step. To replay soy from the original annual GeoTrellis exports and matching GADM intersections, pass `--archive` pointing to the directory containing `GHG_emissions_soy_YYYY.csv` and `soy_YYYY_intersect/soy_YYYY_intersect.dbf` for all five years. The bundled release validates the published annual district series and its rollups. Recovering the original pre-exclusion palm map would allow a separate production footprint while retaining the emissions rules. The [release note](../../data/jdLUC_emission_factors/RELEASE_NOTES.md) gives the outstanding decisions and worked examples.
