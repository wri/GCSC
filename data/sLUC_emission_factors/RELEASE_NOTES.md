# Crop sLUC emission factors

## December 4, 2026 update

This update corrects the statistical land use change (sLUC) emission factors for 42 crop categories at global, country, first administrative and second administrative levels. It covers reporting years 2020 to 2025 using the inputs from the 2025 update. The [co-product tables](../co_products_sLUC/) use the corrected cocoa, oil palm and soy factors for all six years at country and both subnational levels. For example, the soybean oil factor equals the corrected soybean factor multiplied by the existing allocation ratio for soybean oil. The separate [jurisdictional direct land use change (jdLUC) tables](../jdLUC_emission_factors/) retain their previously published 2020 to 2024 factors.

Use the corrected crop tables in place of the original 2020 to 2024 crop sLUC tables and the subsequent 2025 crop sLUC update. Use the same release for every year when comparing trends.

The [factor tables](./) now contain all six reporting years in one place. Earlier versions remain available in the [September 2026 repository snapshot](https://github.com/wri/GCSC/tree/2a67dc8e6f7e4adad0c43df2e8449d12b0ff644c/data).

## What changed in the calculation

The denominator now includes the crop’s commercial production across the whole jurisdiction. The previously published calculation left out production on land with no recorded forest loss and on land where loss had another driver. Permanent agriculture and shifting cultivation still determine which deforestation emissions enter the numerator.

Across the 42 crops, global 2025 factors fell by a median of 84.7% relative to factors calculated from the published 2025 country tables. The change varies by crop and jurisdiction. For Georgia, United States, the 2025 seed cotton factor fell from 1.260 to 0.1537 tonnes CO₂e per tonne of seed cotton. Both calculations allocate about 213,646 tonnes CO₂e to the crop. The corrected denominator includes 1,389,861 tonnes of commercial seed cotton, compared with 169,594 tonnes previously.

## Very low production estimates in 2025

For some crops and subnational areas, estimated commercial production in 2025 was close to zero. When production is that low, even a small amount of emissions attributed to the crop can yield a very high emission factor per tonne.

Before using an unusually high factor in an inventory, check the 2025 production estimate for the crop in your sourcing area. If you cannot verify the estimate, consider using a factor for a larger area with better production data and document your choice.

The [2025 low production table](low_production_2025_warnings.csv) lists every crop and area in the factor tables with estimated 2025 commercial production above zero and below one gram. All 399 records are subnational and span 37 crop categories across 27 countries and territories. The table shows 2024 production for comparison. Rows with zero allocated emissions are included and have a factor of zero.
