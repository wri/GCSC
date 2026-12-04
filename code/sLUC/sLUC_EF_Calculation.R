library(dplyr)
library(readr)
library(stringr)
library(tibble)
library(data.table)

# ============================================================
# sLUC (statistical land use change) emission factors, by crop and year
#
# 1. Non-allocated emissions: read the two geotrellis tree-cover-loss/emissions
#    outputs for the MapSPAM 2020 v2r2 x GADM 4.1 pieces and join them to the
#    piece table.
# 2. Allocated emissions: split each piece's emissions across crops using
#    product-expansion allocation factors (PAF), then compute the 20-year
#    linear-discounted (LD) emissions for each crop and gas.
# 3. Production: build a production-by-year table per crop/grid-cell from
#    MapSPAM 2020 commercial production and annual ratios to 2020.
# 4. EF calculation: EF = LD / production, aggregated to admin0/1/2 and
#    global, for all four gases (CO2e/CO2/CH4/N2O).
#
# Changes from the version at commit 2a67dc8 (November 2026 correction):
#   - Production is apportioned by the area of each piece divided by the
#     summed piece area of its MapSPAM cell. The earlier version multiplied
#     cell production by area__ha / Grid_area_ha, where area__ha had been
#     summed after the driver filter, so only production on land classed as
#     Permanent agriculture or Shifting cultivation was counted.
#   - Production components are summed to one row per cell and crop category
#     before any join. The earlier version joined five production rows to
#     each REST emissions row, which counted REST emissions five times.
#   - Emissions and production are summed separately by jurisdiction and then
#     joined, so production in pieces with no emissions record is kept.
#   - Inputs are the 2025 update inputs: two polygon parts, SPAM 2020 v2r2,
#     loss years through 2025. A piece is identified by (part, key).
#   - Crop production uses the same groups as the emissions allocation.
#   - List released 2025 factors with estimated commercial crop production
#     below one gram in a companion CSV at all four geographic levels.
#
# A piece is one polygon of map20v2r2Gadm4_p1 or _p2: the part of one MapSPAM
# cell that lies in one GADM unit. key is the zero-based feature number in
# its part, which geotrellis reports as feature__id.
#
# This is the calculation from prepared inputs. The repository distributes the
# resulting factors. Preparing the following inputs requires source data outside
# the repository. Put all seven files named below in SLUC_DATA_DIR/input/.
#   pieces.csv  part, fid, CELL5M, Id, GID_0, GID_1, GID_2, piece_area_ha,
#               cell_pieces_area_ha. Use one row per (part, fid). Measure
#               geodesic areas in hectares on WGS84 after densifying edges to
#               0.005 degrees. Sum all pieces for each CELL5M across both
#               parts before selecting jurisdictions.
#   paf.csv     CELL5M, crop_type, PAF0005, PAF0510, PAF1020 (crop shares,
#               by loss-year period). The release uses the shares saved with
#               the September 2026 emissions tables, including PAF1020 for 2025.
#               sLUC_product_allocation_factor.R documents how shares are
#               calculated from crop and pasture maps.
#   ratios.csv  ADM0_NAME, spam_crop, year, ratio (annual country/crop
#               production relative to 2020). Include the recovered 2025
#               ratios and any ratios carried forward from 2024. A missing ratio
#               keeps 2020 production, including for unscaled groups and
#               unmatched crop/country entries.
#               Ratios use the cell's MapSPAM country.
#   geotrellis_p1.tsv and geotrellis_p2.tsv are the September 3, 2026
#               extractions, with a 10% canopy threshold and 2000 extent.
#   spam2020V2r2_global_P_TA.csv and spam2020V2r2_global_P_TS.csv are the
#               original MapSPAM total and rainfed subsistence production tables.
#   See data/sLUC_emission_factors/RELEASE_NOTES.md for guidance on small
#   production estimates and the companion warning table.
#
# Set SLUC_DATA_DIR to a working folder containing input/. Run with Rscript
# and dplyr >= 1.1.1, readr, stringr, tibble and data.table installed.
# Rscript code/sLUC/sLUC_EF_Calculation.R --release-layout writes factors
# under a new release folder, in data/sLUC_emission_factors/. Omitting the
# option keeps the flat emission_factors/ directory used by earlier callers.
# ============================================================

# ---- User settings ----
# Root folder for inputs and outputs.
data_dir <- Sys.getenv("SLUC_DATA_DIR")
if (!dir.exists(data_dir)) stop("Set SLUC_DATA_DIR to the working folder containing input/.")
args <- commandArgs(trailingOnly = TRUE)
if (any(!args %in% "--release-layout")) stop("The only supported option is --release-layout.")
release_layout <- "--release-layout" %in% args

years     <- 2020:2025   # years to compute LD and production for
out_years <- 2020:2025   # reporting years written to the EF tables
base_year <- 2020        # the MapSPAM production year
last_loss_year <- max(years)

input_files <- list(
  geotrellis = c(
    p1 = file.path(data_dir, "input", "geotrellis_p1.tsv"),
    p2 = file.path(data_dir, "input", "geotrellis_p2.tsv")
  ),
  pieces = file.path(data_dir, "input", "pieces.csv"),
  paf    = file.path(data_dir, "input", "paf.csv"),
  ta     = file.path(data_dir, "input", "spam2020V2r2_global_P_TA.csv"),
  ts     = file.path(data_dir, "input", "spam2020V2r2_global_P_TS.csv"), # rainfed subsistence portion
  ratios = file.path(data_dir, "input", "ratios.csv")
)

required_inputs <- unlist(input_files, use.names = FALSE)
missing_inputs <- required_inputs[file.access(required_inputs, mode = 4) != 0]
if (length(missing_inputs)) stop("Missing or unreadable input files: ", paste(missing_inputs, collapse = ", "))

run_dir <- data_dir
if (release_layout) {
  run_dir <- file.path(data_dir, "release")
  if (file.exists(run_dir)) run_dir <- tempfile("release-", tmpdir = data_dir)
  if (!dir.create(run_dir)) stop("Could not create a fresh release directory: ", run_dir)
  message("Release output: ", run_dir)
}
results_dir <- file.path(run_dir, "results")
ef_dir <- if (release_layout) file.path(run_dir, "data", "sLUC_emission_factors") else file.path(run_dir, "emission_factors")
tables_dir <- file.path(run_dir, "created_tables")
diagnostics_dir <- if (release_layout) tables_dir else ef_dir
for (d in c(results_dir, ef_dir, tables_dir)) dir.create(d, showWarnings = FALSE, recursive = TRUE)
# Remove the tables of an earlier run, so that a file which this run does not
# write again cannot be read back by a later section.
unlink(list.files(results_dir, pattern = "^LD_[A-Z]{4}_(CO2e|CO2|CH4|N2O)\\.csv$", full.names = TRUE))
unlink(list.files(ef_dir, pattern = "^EF_ADM[012]_[A-Z]{4}_(CO2e|CO2|CH4|N2O)\\.csv$", full.names = TRUE))

selected_drivers <- c("Permanent agriculture", "Shifting cultivation")
gid_cols <- c("GID_0", "GID_1", "GID_2")

# ============================================================
# Shared functions
# ============================================================

# Allocate a gas's yearly emissions to one crop, using that crop's
# product-expansion allocation factor (PAF) for the year's time window:
#   2001-2005 -> PAF0005, 2006-2010 -> PAF0510, 2011 onward -> PAF1020
# The use of PAF1020 for 2025 reproduces the published 2025 update numerators.
# `gas` is the emission column's gas fragment: "all_gases" for CO2e, or
# "CO2"/"CH4"/"N2O".
allocate_emissions <- function(data, gas) {
  emission_cols <- grep(paste0("^gfw_forest_carbon_gross_emissions_", gas, "_\\d{4}__Mg_CO2e$"), names(data), value = TRUE)

  for (col_name in emission_cols) {
    year <- as.numeric(str_extract(col_name, "\\d{4}(?=__Mg)"))

    paf_col <- case_when(
      year %in% 2001:2005 ~ "PAF0005",
      year %in% 2006:2010 ~ "PAF0510",
      year %in% 2011:last_loss_year ~ "PAF1020",
      TRUE ~ NA_character_
    )

    if (is.na(paf_col)) {
      message("No PAF column found for year ", year, " in column ", col_name)
      next
    }

    data[[paste0("allocated_emissions_", year)]] <- data[[col_name]] * data[[paf_col]]
  }
  data
}

# Linear discount (LD): land converted to a crop keeps "counting" against it
# for 20 years, with a linearly increasing weight (0.0025 for the oldest
# conversion year up to 0.0975 for the most recent). The weights sum to one.
calculate_LD <- function(data,
                         ld_years = years,
                         weights  = seq(0.0025, 0.0975, by = 0.005)) {
  stopifnot(length(weights) == 20, abs(sum(weights) - 1) < 1e-12)

  all_cols  <- grep("^allocated_emissions_\\d{4}$", names(data), value = TRUE)
  all_years <- sort(as.integer(sub("allocated_emissions_", "", all_cols)))
  all_cols  <- paste0("allocated_emissions_", all_years)

  X <- as.matrix(data[, all_cols])
  storage.mode(X) <- "double"
  if (anyNA(X)) stop("missing allocated emissions")

  for (ld_year in ld_years) {
    window_years <- (ld_year - 19):ld_year
    idx <- match(window_years, all_years)
    if (anyNA(idx)) stop("loss years missing for LD_", ld_year)
    data[[paste0("LD_", ld_year)]] <- as.vector(X[, idx, drop = FALSE] %*% weights)
  }
  data
}

write_factors <- function(table, path) {
  # Keep the factor's four significant digits in the CSV text, too. Downstream
  # co-product tables multiply these decimal values by their allocation ratios.
  table %>%
    mutate(across(starts_with("EF_"), ~ sprintf("%.4g", .x))) %>%
    write_csv(path)
}

# Sum emissions and production separately by jurisdiction, then divide the
# totals. A factor is written when production is positive in every output
# year. A crop with production and no emissions record has LD = 0 and EF = 0.
# The excluded file retains the totals for the other rows.
compute_ef_table <- function(gas, admin_level, piece_production, results_dir, ef_dir) {
  group_cols <- switch(admin_level,
                       admin0 = "GID_0",
                       admin1 = c("GID_0", "GID_1"),
                       admin2 = c("GID_0", "GID_1", "GID_2")
  )
  admin_tag <- toupper(sub("admin", "ADM", admin_level))
  crop_dir <- ef_dir
  if (release_layout) {
    level_dir <- switch(admin_level, admin0 = "admin0", admin1 = "adm1", admin2 = "adm2")
    crop_dir <- file.path(ef_dir, paste0("deforestation_emission_factors_", level_dir),
                          paste0("individual_commodities_", gas))
    dir.create(crop_dir, recursive = TRUE, showWarnings = FALSE)
  }
  ld_cols   <- paste0("LD_", out_years)
  prod_cols <- paste0("production_", out_years)

  ld_files <- list.files(results_dir, pattern = paste0("^LD_.*_", gas, "\\.csv$"), full.names = TRUE)
  crops <- sort(unique(c(
    str_extract(basename(ld_files), paste0("(?<=LD_)[A-Z]+(?=_", gas, "\\.csv)")),
    unique(piece_production$crop_type)
  )))

  ef_all_crops <- list()
  excluded <- list()
  all_rows <- list()

  for (crop in crops) {
    file <- file.path(results_dir, paste0("LD_", crop, "_", gas, ".csv"))

    ld_sum <- if (file.exists(file)) {
      read_csv(file, show_col_types = FALSE,
               col_types = cols(GID_0 = "c", GID_1 = "c", GID_2 = "c", part = "c", crop_type = "c", .default = "d")) %>%
        group_by(across(all_of(group_cols))) %>%
        summarise(across(all_of(ld_cols), sum), n_pieces_emissions = n(), .groups = "drop")
    } else {
      NULL
    }

    prod_sum <- piece_production %>%
      filter(crop_type == crop) %>%
      group_by(across(all_of(group_cols))) %>%
      summarise(across(all_of(paste0("adj_prod_", out_years)), sum), n_pieces_production = n(), .groups = "drop")
    names(prod_sum) <- sub("^adj_prod_", "production_", names(prod_sum))

    ef <- if (is.null(ld_sum)) prod_sum %>% mutate(n_pieces_emissions = NA_integer_) else full_join(ld_sum, prod_sum, by = group_cols)
    for (col in ld_cols) if (!col %in% names(ef)) ef[[col]] <- NA_real_

    ef <- ef %>%
      mutate(
        crop_type = crop,
        emissions_status = if_else(is.na(n_pieces_emissions), "no_allocated_emissions_record", "allocated"),
        has_production_record = !is.na(n_pieces_production),
        included = has_production_record & if_all(all_of(prod_cols), ~ !is.na(.x) & .x > 0)
      ) %>%
      # no emissions record: the allocated emissions of the crop are zero here
      mutate(across(all_of(ld_cols), ~ if_else(is.na(.x) & emissions_status == "no_allocated_emissions_record", 0, .x)))

    all_rows[[crop]] <- ef %>% select(crop_type, all_of(ld_cols), any_of(prod_cols))

    excluded[[crop]] <- ef %>% filter(!included) %>%
      select(all_of(group_cols), crop_type, emissions_status, has_production_record, all_of(ld_cols), any_of(prod_cols))

    ef_output <- ef %>% filter(included)
    for (yr in out_years) {
      ef_output[[paste0("EF_", yr)]] <- signif(ef_output[[paste0("LD_", yr)]] / ef_output[[paste0("production_", yr)]], 4)
    }
    ef_output <- ef_output %>%
      select(all_of(group_cols), crop_type, all_of(ld_cols), all_of(prod_cols), all_of(paste0("EF_", out_years))) %>%
      arrange(across(all_of(group_cols)))
    stopifnot(all(is.finite(as.matrix(ef_output[, c(ld_cols, prod_cols)]))))

    if (nrow(ef_output) > 0) {
      write_factors(ef_output, file.path(crop_dir, paste0("EF_", admin_tag, "_", crop, "_", gas, ".csv")))
      ef_all_crops[[crop]] <- ef_output
    }
  }

  ef_master <- bind_rows(ef_all_crops)
  if (!release_layout) write_factors(ef_master, file.path(ef_dir, paste0("emission_factors_", gas, "_", admin_tag, "_master.csv")))
  write_csv(bind_rows(excluded), file.path(diagnostics_dir, paste0("excluded_rows_", gas, "_", admin_tag, ".csv")))
  list(written = ef_master, all_rows = bind_rows(all_rows))
}


# ============================================================
# 1. Non-allocated emissions: Geotrellis
# ============================================================
# Reads the two geotrellis outputs. Only rows in the two agricultural driver
# classes are kept, and emissions are summed per piece. The area summed here
# is the area of the piece in those driver classes. It is saved for reference
# as driver_area__ha and is not used to apportion production.

read_geotrellis <- function(path, part) {
  header <- names(fread(path, nrows = 0, sep = "\t"))
  loss_years <- (min(years) - 19):last_loss_year
  emission_cols <- unlist(lapply(c("all_gases", "CO2", "CH4", "N2O"), function(gas) {
    paste0("gfw_forest_carbon_gross_emissions_", gas, "_", loss_years, "__Mg_CO2e")
  }))
  setting_cols <- c("umd_tree_cover_density__threshold", "umd_tree_cover_extent__year")
  required_cols <- c("feature__id", setting_cols, "tcl_driver__class", "area__ha", emission_cols)
  missing_cols <- setdiff(required_cols, header)
  if (length(missing_cols)) stop("Missing GeoTrellis columns in ", path, ": ", paste(missing_cols, collapse = ", "))
  x <- fread(path, sep = "\t", select = required_cols)
  # Each part must use the release settings; a jurisdiction subset can have
  # no features in one of the parts.
  settings <- unique(x[, ..setting_cols])
  if (nrow(settings) > 1 || anyNA(settings)) stop("Mixed or missing canopy settings in ", path)
  if (release_layout && !all(settings$umd_tree_cover_density__threshold == 10 & settings$umd_tree_cover_extent__year == 2000)) {
    stop("Expected a 10% canopy threshold and 2000 tree cover extent in ", path)
  }
  # Keep only permanent agriculture and shifting cultivation as deforestation drivers
  x <- x[tcl_driver__class %in% selected_drivers]
  if (anyNA(x[, ..emission_cols]) || anyNA(x$area__ha)) stop("missing values in geotrellis output ", path)
  x <- x[, c(list(driver_area__ha = sum(area__ha)), lapply(.SD, sum)), by = feature__id, .SDcols = emission_cols]
  x[, part := part]
  list(data = x, settings = settings)
}

gt_parts <- lapply(names(input_files$geotrellis), function(p) read_geotrellis(input_files$geotrellis[[p]], p))
if (nrow(unique(rbindlist(lapply(gt_parts, "[[", "settings")))) > 1) stop("Canopy settings differ across GeoTrellis parts.")
geotrellis_simpl <- rbindlist(lapply(gt_parts, "[[", "data"))
rm(gt_parts)
stopifnot(!anyDuplicated(geotrellis_simpl[, .(part, feature__id)]))

pieces <- fread(input_files$pieces, na.strings = c("", "NA"),
                colClasses = list(character = c("part", gid_cols)))
# Quoted missing GADM IDs can survive fread as text. Use the same missing
# key for production and emissions before the intermediate LD files are read.
for (gid in gid_cols) set(pieces, which(pieces[[gid]] %in% c("", "NA")), gid, NA_character_)
stopifnot(!anyDuplicated(pieces[, .(part, fid)]),
          all(pieces$piece_area_ha > 0),
          all(pieces$piece_area_ha <= pieces$cell_pieces_area_ha * (1 + 1e-12)))
cell_cover <- pieces[, .(share = sum(piece_area_ha) / cell_pieces_area_ha[1],
                         valid_total = all(is.finite(cell_pieces_area_ha)) &&
                                       all(cell_pieces_area_ha == cell_pieces_area_ha[1])), by = CELL5M]
if (any(!cell_cover$valid_total | cell_cover$share > 1 + 1e-9)) {
  stop("A cell has inconsistent total piece areas or its piece shares exceed one.")
}

geotrellis_gadm <- merge(pieces[, c("part", "fid", "Id", "CELL5M", gid_cols), with = FALSE],
                         geotrellis_simpl, by.x = c("part", "fid"), by.y = c("part", "feature__id"))
if (nrow(geotrellis_gadm) != nrow(geotrellis_simpl)) {
  stop(nrow(geotrellis_simpl) - nrow(geotrellis_gadm), " geotrellis features have no piece")
}


# ============================================================
# 2. Allocated emissions: product expansion
# ============================================================
# Splits each piece's emissions across crops using a product-expansion
# allocation factor (PAF), then computes linear-discounted emissions for
# every crop x gas combination.

paf_product_expansion <- fread(input_files$paf, select = c("CELL5M", "crop_type", "PAF0005", "PAF0510", "PAF1020"))
stopifnot(!anyDuplicated(paf_product_expansion[, .(CELL5M, crop_type)]),
          !anyNA(paf_product_expansion))
paf_product_expansion <- paf_product_expansion[!crop_type %in% c("PAST", "SUBS")]

emissions <- as_tibble(geotrellis_gadm) %>% rename(key = fid)

gas_regex <- c(CO2e = "all_gases", CO2 = "CO2", CH4 = "CH4", N2O = "N2O")
id_cols <- c("part", "key", "Id", "CELL5M", gid_cols, "driver_area__ha")

crop_types <- sort(unique(paf_product_expansion$crop_type))

for (gas_label in names(gas_regex)) {
  gas_cols <- grep(paste0("^gfw_forest_carbon_gross_emissions_", gas_regex[[gas_label]], "_\\d{4}__Mg_CO2e$"), names(emissions), value = TRUE)
  emissions_ratios <- emissions %>% select(all_of(id_cols), all_of(gas_cols))

  for (crop in crop_types) {
    crop_data <- as_tibble(paf_product_expansion[crop_type == crop]) %>%
      inner_join(emissions_ratios, by = "CELL5M")
    if (nrow(crop_data) == 0) next

    allocated <- allocate_emissions(crop_data, gas_regex[[gas_label]])
    LD_result <- calculate_LD(as.data.frame(allocated))

    write_csv(LD_result, file.path(results_dir, paste0("LD_", crop, "_", gas_label, ".csv")))
    message("Saved: LD_", crop, "_", gas_label, ".csv")
  }
}


# ============================================================
# 3. Production
# ============================================================
# Commercial production in metric tons: total production (TA) minus the
# rainfed subsistence portion (TS), joined on grid_code.

cells <- unique(pieces$CELL5M)

read_spam <- function(path, value_name) {
  x <- fread(path)
  crop_cols <- setdiff(names(x), c("grid_code", "x", "y", "FIPS0", "FIPS1", "FIPS2", "ADM0_NAME", "ADM1_NAME", "ADM2_NAME"))
  stopifnot(!anyDuplicated(x$grid_code))
  x <- x[grid_code %in% cells]
  melt(x, id.vars = c("grid_code", "ADM0_NAME"), measure.vars = crop_cols,
       variable.name = "spam_crop", value.name = value_name, variable.factor = FALSE)
}

ta <- read_spam(input_files$ta, "ta_t")
ts <- read_spam(input_files$ts, "ts_t")

# A cell with total production and no subsistence row has no subsistence
# production. A cell with a subsistence row and no total row keeps a negative
# value. Negative values are counted and kept.
prod_long <- merge(ta, ts, by = c("grid_code", "spam_crop"), all = TRUE, suffixes = c("", "_ts"))
prod_long[, ADM0_NAME := fifelse(is.na(ADM0_NAME), ADM0_NAME_ts, ADM0_NAME)]
prod_long[, prod_mt := fcoalesce(as.double(ta_t), 0) - fcoalesce(as.double(ts_t), 0)]
prod_long[, spam_crop := toupper(spam_crop)]
message("cell and crop cases with negative commercial production: ", sum(prod_long$prod_mt < 0),
        " (", round(sum(prod_long$prod_mt[prod_long$prod_mt < 0]), 1), " t)")
prod_long <- prod_long[, .(CELL5M = grid_code, ADM0_NAME, spam_crop, prod_mt)]

# ---- Project production forward with annual ratios to base_year ----
# ratios.csv holds one ratio per MapSPAM country name, MapSPAM crop column and
# year: FAOSTAT production relative to 2020 for 2021 to 2024, and for 2025 the
# ratio read from the published 2025 update tables, because the forecast used
# for that release was not recovered. A country and crop with no ratio keeps
# its base_year production, as in the earlier version.
ratios <- fread(input_files$ratios, select = c("ADM0_NAME", "spam_crop", "year", "ratio"))
stopifnot(!anyDuplicated(ratios[, .(ADM0_NAME, spam_crop, year)]))
mapspam_projected <- copy(prod_long)
mapspam_projected[, (paste0("prod_mt_", base_year)) := prod_mt]
for (yr in years[years > base_year]) {
  ratio_col <- paste0("factor_", yr)
  mapspam_projected[, (ratio_col) := NA_real_]
  mapspam_projected[ratios[year == yr], on = .(ADM0_NAME, spam_crop), (ratio_col) := as.double(i.ratio)]
  f <- mapspam_projected[[ratio_col]]
  mapspam_projected[, (paste0("prod_mt_", yr)) := prod_mt * fifelse(is.na(f), 1, f)]
}

production_file <- file.path(tables_dir, "production_by_cell_crop_year.csv")
fwrite(mapspam_projected, production_file)


# ============================================================
# 4. Calculate EF
# ============================================================
# EF = LD / production, at admin0/1/2 and global, for all four gases.

# Use the same crop groups as the emissions allocation and sum production to
# one row per cell and crop group.
production <- mapspam_projected %>%
  as_tibble() %>%
  mutate(crop_type = case_when(
    spam_crop == "COFF" ~ "ACOF", # Arabica coffee
    spam_crop == "MILL" ~ "SMIL", # small millet
    spam_crop == "CITR" ~ "TROF",
    spam_crop %in% c("ONIO", "TOMA") ~ "VEGE",
    spam_crop == "RUBB" ~ "REST",
    TRUE ~ spam_crop
  )) %>%
  group_by(CELL5M, crop_type) %>%
  summarise(across(all_of(paste0("prod_mt_", years)), sum), n_components = n(), .groups = "drop")
stopifnot(!anyDuplicated(production[, c("CELL5M", "crop_type")]))

# Production of each piece: the cell's production times the piece's share of
# the cell. The share is the piece area divided by the summed area of all
# pieces of the cell, so the shares of a cell sum to one. Every piece is used,
# in every driver class, with or without emissions.
piece_production <- as_tibble(pieces) %>%
  select(part, fid, CELL5M, all_of(gid_cols), piece_area_ha, cell_pieces_area_ha) %>%
  inner_join(production, by = "CELL5M", relationship = "many-to-many")
for (yr in years) {
  piece_production[[paste0("adj_prod_", yr)]] <-
    piece_production[[paste0("prod_mt_", yr)]] * piece_production$piece_area_ha / piece_production$cell_pieces_area_ha
}

# Conservation: for every cell whose pieces are all in the piece table,
# production summed over its pieces equals the cell's production. With the
# full set of pieces that is every cell. With a subset of jurisdictions, cells
# that extend outside the subset are left out of the check.
complete_cells <- cell_cover[abs(share - 1) < 1e-9, CELL5M]
message("cells with all pieces present: ", length(complete_cells), " of ", nrow(cell_cover))
for (yr in years) {
  a <- sum(piece_production[[paste0("adj_prod_", yr)]][piece_production$CELL5M %in% complete_cells])
  b <- sum(production[[paste0("prod_mt_", yr)]][production$CELL5M %in% complete_cells])
  if (abs(a - b) > 1e-9 * abs(b)) stop("production is not conserved in ", yr)
}

# One warning per released CO2e row, including rows with zero emissions.
low_production_warnings <- function(table, level) {
  if (!"production_2025" %in% names(table)) return(NULL)
  flagged <- filter(table, production_2025 > 0, production_2025 < 1e-6)
  for (gid in setdiff(gid_cols, names(flagged))) flagged[[gid]] <- rep("", nrow(flagged))
  if (!"production_2024" %in% names(flagged)) flagged$production_2024 <- rep(NA_real_, nrow(flagged))
  flagged %>%
    transmute(admin_level = level, GID_0, GID_1, GID_2, crop_type, year = 2025L,
              production_2024_t = production_2024, production_2025_t = production_2025,
              EF_2025_CO2e_t_per_t = EF_2025,
              warning = "Estimated 2025 commercial production is below one gram.")
}

warnings_by_level <- list()
for (gas_label in names(gas_regex)) {
  for (admin_level in c("admin0", "admin1", "admin2")) {
    ef <- compute_ef_table(gas_label, admin_level, piece_production, results_dir, ef_dir)
    if (gas_label == "CO2e") {
      warnings_by_level[[admin_level]] <- low_production_warnings(ef$written, sub("admin", "", admin_level))
    }
    message("Completed EF for ", gas_label, " at ", admin_level)

    # Global: emissions summed over all country records, divided by production
    # summed over all country records. A record that is not written at country
    # level, because the country has no production of the crop, still counts
    # toward the global emissions.
    if (admin_level == "admin0") {
      global <- ef$all_rows %>%
        group_by(crop_type) %>%
        summarise(across(all_of(c(paste0("LD_", out_years), paste0("production_", out_years))), ~ sum(.x, na.rm = TRUE)), .groups = "drop") %>%
        filter(if_all(all_of(paste0("production_", out_years)), ~ .x > 0))
      for (yr in out_years) {
        global[[paste0("EF_", yr)]] <- signif(global[[paste0("LD_", yr)]] / global[[paste0("production_", yr)]], 4)
      }
      names(global) <- sub("^LD_20", "LD_", names(global))
      global_dir <- if (release_layout) file.path(ef_dir, "deforestation_emission_factors_global") else ef_dir
      dir.create(global_dir, showWarnings = FALSE)
      write_factors(global, file.path(global_dir, paste0("global_", gas_label, ".csv")))
      if (gas_label == "CO2e") warnings_by_level[["global"]] <- low_production_warnings(global, "global")
    }
  }
}

warning_schema <- tibble(admin_level = character(), GID_0 = character(), GID_1 = character(),
                         GID_2 = character(), crop_type = character(), year = integer(),
                         production_2024_t = double(), production_2025_t = double(),
                         EF_2025_CO2e_t_per_t = double(), warning = character())
bind_rows(warning_schema, bind_rows(warnings_by_level)) %>%
  arrange(match(admin_level, c("global", "0", "1", "2")),
          across(all_of(gid_cols), ~ coalesce(.x, "NA")), crop_type, .locale = "C") %>%
  write_factors(file.path(ef_dir, "low_production_2025_warnings.csv"))
old_warning <- file.path(ef_dir, "cotton_2025_forecast_warnings.csv")
if (!release_layout && file.exists(old_warning) && !file.remove(old_warning)) {
  stop("Could not remove the superseded warning file: ", old_warning)
}
