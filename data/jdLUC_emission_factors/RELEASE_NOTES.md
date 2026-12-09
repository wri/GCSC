# 2020–2024 jurisdictional direct land use change factors

This update covers cocoa in Ghana and Côte d’Ivoire, oil palm on the existing global crop map, and soy in Argentina, Bolivia, Brazil, Paraguay and Uruguay. National and provincial factors now use the sum of estimated district production. The palm calculation also counts ground shared by identical crop polygons once. The three soy tables reproduce the published annual series.

## What changed

| 2024 combined-gas factor | Published | With district yields on the original footprint | Removing duplicates at the published yield | Proposed |
| --- | ---: | ---: | ---: | ---: |
| Ghana cocoa | 10.02445 | 8.49293 | | 8.49293 |
| Côte d’Ivoire cocoa | 11.83685 | 11.78415 | | 11.78415 |
| Indonesia oil palm | 0.92772 | 0.71896 | 0.94996 | 0.73738 |
| Malaysia oil palm | 0.77201 | 0.76356 | 0.78194 | 0.77628 |

Values are tonnes CO₂e per tonne of crop. The two middle columns isolate each correction. The proposed palm result applies both and recomputes donor yields using deduplicated hectares. All four gas series use tonnes of CO₂e for emissions and tonnes of CO₂e per tonne of crop for factors.

**Ghana cocoa.** The map covers 2,806,576 ha. The district estimates sum to 2,413,428 tonnes of cocoa, compared with 2,044,709 tonnes when applying the previous national yield. Dividing the same 20,497,085 tonnes of discounted 2024 emissions by the new production gives 8.49293. The published cocoa district table already reproduces within its displayed precision.

**Missing yields.** A district’s tonnes equal its mapped hectares times its local yield. When the local yield is missing, the calculation divides known districts’ total crop tonnes by their total mapped hectares, first within the same province, then within the same country. Estimated districts never serve as donors. The [yield estimates table](yield_estimates.csv) lists every estimate, its donor geography, hectares and tonnes. These figures apply to each reporting year on the fixed palm map.

| Oil palm yield source | Districts | Mapped hectares | Estimated tonnes per year |
| --- | ---: | ---: | ---: |
| Other districts in the province | 85 | 66,520 | 612,478 |
| Other districts in the country | 59 | 112,899 | 604,840 |
| Unavailable in the country | 4 | 12,345 | Unavailable |

All four unavailable districts are in India. Their areas and emissions appear at all three levels. Their yield, tonnes and factors are blank. Cocoa and soy needed no borrowed yields on the available district inputs. Belize and Singapore retain two groups with a blank district ID in the source. The district tables identify them as `ALL` within `BLZ.6_1` (49.12 ha) and `SGP.4_1` (37.30 ha). Each parent includes that land once.

**Identical palm polygons.** The archived intersection contains 224,372 boundaries across 20 regional layers. Of the 221,817 features with GeoTrellis statistics, 77,458 repeat the ground of another measured feature. One copy of each supplies its measured hectares and discounted emissions. The intersecting-interiors test found no partial overlaps among the remaining polygons. Across 36 mapped countries, the footprint falls from 30,234,352 ha to 19,856,537 ha. This removes 10,377,815 repeated hectares across 703 districts. The comparison includes India in both footprint totals.

| District | Change in 2024 factor, earlier confirmed groups | Change in 2024 factor, all identical boundaries |
| --- | ---: | ---: |
| Lipis, Malaysia | +0.77% | +0.62% |
| Dharmasraya, Indonesia | +11.77% | +12.65% |
| Kulim, Malaysia | 0.00% | +0.23% |

Both checks hold the district yield fixed. The earlier test first required matching crop type, shape attributes and GeoTrellis records, then compared polygon vertices across regional layers. The full-map check compared geometry across every feature and found additional copies. For example, the full check takes Dharmasraya from 80,067 to 57,900 ha. Its 2024 emissions fall from 821,527 to 669,250 tonnes CO₂e, and its factor rises from 0.60040 to 0.67637.

The archived palm workbook retains the precision of the original feature export. Before deduplication, it reproduces all 39,500 published palm gas-by-year emissions values within source precision. The shorter CSV differed in 105 values across administrative levels, concentrated in seven Indonesian and Malaysian districts. Using the workbook resolves all 105 differences before any polygon is removed.

**Older plantations.** The archived processing history combines the regional palm layers, removes land overlapping the historical plantation mask, then intersects the result with GADM 4.1. The release still uses that post-exclusion map for production. The original pre-exclusion layers and exact erase input could not be verified. In two Malaysian sample windows, an independent 2021 palm map identifies 1,213 ha in Lipis and 438 ha in Kulim inside the historical mask. Outside the mask, the archived footprint covers only 745 of 782 ha and 290 of 345 ha, respectively, of that reference palm. These differences prevent using the reference directly to restore hectares. The amount of omitted production remains unknown. No historical hectares were added. [2021 palm reference](https://doi.org/10.5281/zenodo.13379129)

**Annual soy.** Each year uses every district mapped in that year. For example, Argentina’s `ARG.10.15_1` first appears in 2022 with 415.41 ha and 1,495.46 tonnes. It contributes 185.48 ha and 667.74 tonnes in 2023. Using annual areas and one fixed yield per district reproduces all 25 country-year totals and the three published CSVs within source precision. The original annual spatial inputs were unavailable. The reconstruction uses published district areas and discounted emissions, with district yields inferred from tonnes divided by hectares across available years. This verifies the rollup and factor arithmetic. The original annual maps and carbon extraction remain to be checked against Lucia’s source files.

## Coverage and reproduction

The comparison covers all 109,200 previously published factors. Of those, 16,709 change beyond published precision and 92,491 reproduce. Oil palm adds one country row, 12 province rows and 148 district rows. Across four gases and five years these are 3,220 new factor positions, of which 160 have no usable yield. No published jurisdiction or soy gas-year row was removed. Five of the nine factor files have numerical updates. The published soy files and cocoa district file are byte-identical to the baseline.

The calculation preserves the 20-year linear weighting of deforestation emissions. Cocoa and palm use fixed mapped areas over 2020–2024. Soy uses each reporting year’s mapped area. Two separate rebuilds produced identical hashes for the spatial audit, prepared crop inputs, nine factor files and yield estimates. The [reproduction instructions and source manifest](../../code/jdLUC/README.md) describe the input versions, reconstruction limits, numerical checks and how to generate the full comparison against the [published reference](https://github.com/wri/GCSC/tree/4146ada05c1ba75906066f275e6e6d3e309b95cc/data/jdLUC_emission_factors).
