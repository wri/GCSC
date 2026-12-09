# Regression cases from the 2020–2024 review. Run after rebuild.R.
a <- commandArgs(trailingOnly = TRUE)
if (length(a) != 2) stop("Usage: Rscript check_examples.R published-dir output-dir")
load_table <- function(folder, name) read.csv(file.path(folder, name))
close <- function(x, y, tolerance) stopifnot(length(x) == length(y), all(abs(x - y) < tolerance))
cocoa <- "jdLUC_COCO_GHA_CIV_admin0.csv"
old <- subset(load_table(a[1], cocoa), GID_0 == "GHA")
new <- subset(load_table(a[2], cocoa), GID_0 == "GHA")
close(c(old$EF_2024_CO2e, new$EF_2024_CO2e), c(10.02444841, 8.49293296), 1e-6)
palm <- "jdLUC_OILP_admin2.csv"
old <- load_table(a[1], palm)
new <- load_table(a[2], palm)
districts <- c("MYS.8.6_1", "IDN.30.4_1", "MYS.2.6_1")
old <- old[match(districts, old$GID_2), ]
new <- new[match(districts, new$GID_2), ]
# Surplus area and 2024 emissions in the original same-attributes-and-vertices control.
excess_ha <- c(25179.557279, 20914.490718, 29878.682879)
excess_ld <- c(427463.031477, 143139.027170, 499260.007213)
control <- (old$LD_2024_CO2e - excess_ld) / ((old$area__ha - excess_ha) * old$yield_mt_ha)
close(100 * (control / old$EF_2024_CO2e - 1), c(0.76717, 11.77273, 0), 0.00002)
close(new$yield_mt_ha, old$yield_mt_ha, 1e-8)
close(100 * (new$EF_2024_CO2e / old$EF_2024_CO2e - 1), c(0.61700, 12.65326, 0.22935), 0.00002)
soy <- "jdLUC_SOYB_SA_admin2.csv"
late <- subset(load_table(a[2], soy), GID_2 == "ARG.10.15_1" & gas_type == "CO2e")
stopifnot(identical(late$year, c(2022L, 2023L)))
close(late$area__ha, c(415.4063345, 185.4822958), 1e-6)
close(late$production_mt, c(1495.462804, 667.736265), 1e-6)
cat("Ghana weighting, three historical and three complete palm controls, and late soy entry passed.\n")
