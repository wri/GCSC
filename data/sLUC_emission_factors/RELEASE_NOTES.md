# Crop sLUC emission factors

## December 4, 2026 update

This update corrects the statistical land use change (sLUC) emission factors for 42 crop categories at global, country, first administrative and second administrative levels. It covers reporting years 2020 to 2025 using the inputs from the 2025 update. The jurisdictional direct land use change (jdLUC) tables retain their previous version. The separate cocoa, oil palm and soy co-product tables also use the earlier crop factors.

Use the corrected crop tables in place of the original 2020 to 2024 crop sLUC tables and the subsequent 2025 crop sLUC update. Use the same release for every year when comparing trends.

The [factor tables](./) now contain all six reporting years in one place. Earlier versions remain available in the [September 2026 repository snapshot](https://github.com/wri/GCSC/tree/2a67dc8e6f7e4adad0c43df2e8449d12b0ff644c/data).

## What changed in the calculation

The denominator now includes the crop’s commercial production across the whole jurisdiction. The published calculation left out production on land with no recorded forest loss and on land where loss had another driver. Permanent agriculture and shifting cultivation still determine which deforestation emissions enter the numerator. The correction also counts Rest of Crops emissions once. The previous join counted them five times.

The production groups now match the emissions groups. Citrus is in Tropical Fruit, onions and tomatoes are in Vegetables, and rubber is in Rest of Crops. Fifteen countries and territories now have zero commercial production in Rest of Crops and therefore have no factor for that group.

Across the 42 crops, global 2025 factors fell by a median of 84.7% relative to factors calculated from the published 2025 country tables. The change varies by crop and jurisdiction. For Georgia, United States, the 2025 seed cotton factor fell from 1.260 to 0.1537 tonnes CO₂e per tonne of seed cotton. Both calculations allocate about 213,646 tonnes CO₂e to the crop. The corrected denominator includes 1,389,861 tonnes of commercial seed cotton, compared with 169,594 tonnes previously.

## Warning for 2025 seed cotton

For 11 departments in El Salvador and 205 local records across El Salvador (189), Honduras (13) and Guatemala (3), the 2025 forecast gives less than one gram of commercial seed cotton production per jurisdiction. Dividing emissions by such small estimates produces extreme factors. The tables retain the calculated values in all four series (CO₂e, CO₂, CH₄ and N₂O). These entries each have a combined factor above 10¹⁵ tonnes CO2e per tonne. The warning applies to reporting year 2025 at the listed administrative levels.

Check [cotton_2025_forecast_warnings.csv](cotton_2025_forecast_warnings.csv) for the GADM IDs, forecast tonnes and combined CO₂e factor. Before using a flagged factor in an inventory, check the production estimate for the sourcing jurisdiction. If it cannot be substantiated, consider a higher-level factor with better-supported production and document the choice. Country and global factors use aggregate emissions divided by aggregate production.

## Provisional 2025 inputs

The calculation uses 2025 production ratios recovered from the published tables. For 18 country and crop pairs without a recoverable ratio, it uses the 2024 ratio. For sunflower in Nepal, it uses 2020 production. The calculation uses the saved crop allocation shares from the 2025 update and carries the most recent shares through the 2025 loss year. A follow-up sLUC update is planned when FAOSTAT publishes reported 2025 production.

The [crop comparison workbook](sLUC_factor_comparisons.xlsx) provides the global comparisons by crop and year. The factor tables report tonnes CO₂e per tonne of commercial crop production. Each gas contribution is also expressed in CO₂e.
