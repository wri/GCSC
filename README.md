# sLUC emission factors related to deforestation and land occupation

This repository contains the code and tables from land use change and land occupation emissions.

## December 2026 crop sLUC update

The corrected [crop sLUC factors](data/sLUC_emission_factors/) cover 42 crop categories at global, country, first and second administrative levels for reporting years 2020 to 2025. The [co-product tables](data/co_products_sLUC/) use the corrected cocoa, oil palm and soy factors for the same years at country and both subnational levels. Use this release for all six years when comparing trends. The [2020 to 2024 jdLUC release note](data/jdLUC_emission_factors/RELEASE_NOTES.md) describes the district yield and oil palm corrections and the annual soy comparison.

Very low estimated production can give a crop an unusually high emission factor. The [2025 low production table](data/sLUC_emission_factors/low_production_2025_warnings.csv) lists every crop and area with a published factor and estimated 2025 commercial production above zero and below one gram. It gives production in tonnes for both 2024 and 2025 and the combined 2025 CO₂e factor. The [release note](data/sLUC_emission_factors/RELEASE_NOTES.md) gives guidance on using these factors.



\###################################

# sLUC emission factors data structure:

\###################################



The [crop sLUC data directory](data/sLUC_emission_factors/) contains four levels.

| Level | Folder |
| --- | --- |
| Global | [Global factors](data/sLUC_emission_factors/deforestation_emission_factors_global/) |
| Country (ADM0) | [Country factors](data/sLUC_emission_factors/deforestation_emission_factors_admin0/) |
| State or province (ADM1) | [ADM1 factors](data/sLUC_emission_factors/deforestation_emission_factors_adm1/) |
| Municipality, county or equivalent (ADM2) | [ADM2 factors](data/sLUC_emission_factors/deforestation_emission_factors_adm2/) |

The global folder contains one file per gas series, with one row per crop. The three administrative folders group individual crop CSVs by gas. For example, the ADM0 seed cotton factor for all gases combined is in `individual_commodities_CO2e/EF_ADM0_COTT_CO2e.csv`.

An administrative table includes a crop and jurisdiction only when estimated commercial production is positive in all six reporting years. A larger area's emissions include those allocated to smaller areas with zero production. Its emissions can therefore exceed the sum of the published rows for those smaller areas.

When a lower-level GADM identifier is `NA`, the row covers an unassigned area within the known parent jurisdiction. The same `NA` occurs under different parents. Use rows with a complete identifier to match a named district or state to a map. If your sourcing data identify only the parent, use the factor from that parent's table.




\####################################################

# sLUC TABLE VARIABLES:

\####################################################



| Crop table columns | Meaning |
| --- | --- |
| `GID_0`, `GID_1`, `GID_2` | GADM 4.1 country, first-level and second-level identifiers. Each administrative table includes columns down to its own level. Global tables have no GADM columns. |
| `crop_type` | Crop code in the commodity list below. |
| `LD_2020` through `LD_2025` | Linearly discounted emissions for each reporting year, in tonnes CO₂e. Global files use `LD_20` through `LD_25`. |
| `production_2020` through `production_2025` | Estimated commercial crop production for each reporting year, in tonnes. |
| `EF_2020` through `EF_2025` | Discounted emissions divided by that year's production, in tonnes CO₂e per tonne of crop. |

The CO₂, CH₄ and N₂O tables each report one gas's contribution in CO₂e. The CO₂e tables report the combined total.

The [R calculation script](code/sLUC/sLUC_EF_Calculation.R) starts from seven inputs held outside this repository. To recalculate the primary crop tables, place the files listed in the script in an `input/` folder and set `SLUC_DATA_DIR` to its parent directory. From the repository root, run `Rscript code/sLUC/sLUC_EF_Calculation.R --release-layout`. The script prints the new release directory containing `data/sLUC_emission_factors/`.

### Co-product tables

Each row gives a product, jurisdiction and functional unit. Columns beginning with `COCO_`, `OILP_` or `SOYB_` give the primary crop's discounted emissions, production and combined CO₂e factor for each year. The `co_product` and `functional_unit` columns identify the product and its unit, such as 1 kg of soybean oil. The factors in `co_product_EF_2020` through `co_product_EF_2025` equal each year's primary crop factor multiplied by `allocation_ratio`. They are expressed in kg CO₂e per kg of product, numerically equivalent to tonnes CO₂e per tonne.

To regenerate the nine co-product CSVs using the committed crop tables and the product definitions in the existing files, run `python code/sLUC/update_co_products.py` from the repository root. To use a new R output, first copy `data/co_products_sLUC/` into that release's `data/` folder, then pass the path to that `data/` folder with `--data-dir`.



\######################################################

# jdLUC TABLE VARIABLES:

\######################################################



Each emission factors CSV table contains the following variables:



GID\_0: Country (Administrative level 0) code from GADM 4.1
GID\_1: Administrative level 1 code from GADM 4.1
GID\_2: Administrative level 2 code from GADM 4.1  
commodity: SPAM\_CODE from below

area\_\_ha: Total area of crop X in the jurisdiction. This is used to calculate production (area\_\_ha \* yield\_mt\_ha = production\_mt)

yield\_mt\_ha: Yield in metric tons for crop X based of harvested area. Based on SPAM 2020V2 data

production\_mt: Annual crop production in tonnes
LD\_2020 through LD\_2024:  Linearly discounted emissions for reporting year 20XX in tonnes (t)
EF\_2020 through EF\_2024: Emission factor for reporting year 20XX in tonnes CO2e/tonne crop
Data for many gases: CO2e, CO2, CH4, and N2O. All are expressed in CO2e
CO2e is the sum of the others (CO2 + CH4 + N2O).





\##########################################################################

# YIELD FACTORS TABLE VARIABLES:

\##########################################################################



Each emission factors CSV table contains the following variables:



GID\_0: Country (Administrative level 0) code from GADM 4.1
GID\_1: Administrative level 1 code from GADM 4.1
GID\_2: Administrative level 2 code from GADM 4.1  
crop: SPAM\_CODE from below
yield\_mt: Yield in metric tons for crop X based of physical area (already corrected for multiple cropping based on SPAM crop intensity factors). Based on SPAM 2020V2 data

yield\_kg: Yield in kilograms for crop X based of physical area (already corrected for multiple cropping based on SPAM crop intensity factors). Based on SPAM 2020V2 data

yield\_factor\_kg: The inverse of the yield (1/yield) in kg-1







\###################################

# DATASET DESCRIPTION:

\###################################



Fitts et al. (2025) developed spatially explicit sLUC emission factors for 42 crop categories at global, national (ADM0) and subnational (ADM1 and ADM2) levels. Each reporting year uses the previous 19 years of deforestation-linked emissions and the reporting year itself. For example, the 2020 factor uses emissions from 2001 to 2020, and the 2025 factor uses emissions from 2006 to 2025.

The crop calculations use MapSPAM 2020 for crop distribution and production, with the 10 km v2r2 grid intersected with GADM 4.1 boundaries. Global Pasture Watch (Parente et al. 2024) supplies pasture extent. Global Forest Watch’s tree cover loss data (Hansen et al. 2013, annual updates) and forest carbon flux model (Harris et al. 2021 and Gibbs et al. 2025) provide the loss and emissions estimates. The drivers of forest loss data (Sims et al. 2025) identify loss attributed to permanent agriculture or shifting cultivation. We expect to update the dataset annually as new tree cover loss and emissions data become available.



This dataset also includes standardized yields and yield factors (i.e., 1/yield) to be used in land occupation calculations based on data from SPAM 2020v2.



\###################################

# DATASET CITATION:

\###################################



Fitts, L.A., O. James, D. Gibbs, E. Goldman, N.Harris, M. Ramlow, L. Sloat, B. Wielgosz, C. Wilson, C. Winchester, A. Ernstoff, T. Hohmann, V. Rossi, and A. Stern. 2025. “Statistical land use change emissions from deforestation and land occupation for crops.” Technical Note. Washington, DC: World Resources Institute. Available online at doi.org/10.46830/writn.25.00085.



\###################################

# COMMODITY CODES:

\###################################



Individual commodities:

SPAM\_CODE	COMMODITY\_NAME
BANA	Banana
BARL	Barley
BEAN	Bean
CASS	Cassava
CHIC	Chickpea
CNUT	Coconut
COCO	Cocoa
ACOF	Arabica\_Coffee
RCOF	Robusta\_Coffee
COTT	Cotton
COWP	Cowpea
GROU	Groundnut
LENT	Lentil
MAIZ	Maize
PMIL	Pearl\_Millet
SMIL	Small\_Millet
OILP	Oil\_Palm
PIGE	Pigeon\_Pea
PLNT	Plantain
POTA	Potato
RAPE	Rapeseed
RICE	Rice
SESA	Sesame\_Seed
SORG	Sorghum
SOYB	Soybean
SUGB	Sugarbeet
SUGC	Sugarcane
SUNF	Sunflower
SWPO	Sweet\_Potato
TEAS	Tea
TOBA	Tobacco
WHEA	Wheat
YAMS	Yams

Grouped commodities:

SPAM\_CODE	COMMODITY\_NAME
OCER	Other\_Cereals
OFIB	Other\_Fibre\_Crops
OOIL	Other\_Oil\_Crops
OPUL	Other\_Pulses
ORTS	Other\_Roots
REST	Rest\_of\_Crops
TEMF	Temperate\_Fruit
TROF	Tropical\_Fruit
VEGE	Vegetables



\###################################

# CAUTIONS/LIMITATIONS:

\###################################



\#############################

Scope:

\#############################



This dataset focuses exclusively on metrics relevant for tracking GHG emissions from deforestation, defined as land use change from forests (or other areas with at least 10 percent tree canopy density and woody vegetation greater than 5 m in height) and associated soil GHG emissions to cropland (e.g., agricultural commodity-linked deforestation). LUC emissions due to other land use conversions (e.g., conversion of natural grasslands to croplands, conversion of natural grassland to managed grassland, etc.) are not covered. Despite this limitation, deforestation is a dominant contributor to land use change emissions, thus the methods described here should cover a major part of scope 1 and scope 3 land sector emissions. See Fitts et al. 2025 “Beyond deforestation” section for an interim solution on how to calculate the LUC emission factors beyond deforestation.



This database is intended only for crop commodities. Non-crop commodities (animal products, pulp and paper, etc.) are out of scope.

The current methodology is agnostic to companies’ traceability approaches for their supply chains. It assumes that companies have followed traceability requirements and recommendations in the Greenhouse gas protocol and are applying the correct sLUC method given their circumstances.



\#############################

Traceability level to choose:

\#############################



Use the most detailed factor that your sourcing information and the production data support. Country factors average across areas that can have very different levels of deforestation.

Check the estimated commercial production before using an unusually high local factor. The calculation excludes subsistence production, and the crop map can assign a small amount of commercial production to a city or another area that grows little of the crop. If you cannot verify the production estimate, consider using a factor for a larger area with better production data, such as the state or province, and document your choice. If you use a production threshold, explain why it fits your supply chain.

For municipalities smaller than or similar in area to the gridded data used to calculate sLUC (for example, a municipality under 10 km²), we recommend using the state or provincial factor.



\#############################

Uncertainty:

\#############################



Our ability to calculate uncertainty on our results depends on the uncertainty of our input datasets, including SPAM, which does not provide pixel-level uncertainty and the carbon flux model (CFM). The CFM also does not quantify uncertainty in emissions from the CFM at spatial scales below climate domain (boreal, temperate, subtropical, and tropical forests) due to limitations in the uncertainty of the input datasets. However, the GHG protocol’s LSRS does not require quantitative uncertainty assessments.
