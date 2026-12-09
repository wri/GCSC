# Production and factor calculations shared by the three crop entry points.
ids <- c("GID_0", "GID_1", "GID_2")
years <- 2020:2024
gases <- c("CO2e", "CO2", "CH4", "N2O")
prefix <- c(COCO = "COCO_GHA_CIV", OILP = "OILP", SOYB = "SOYB_SA")

write_table <- function(x, path) {
  write.table(x, path, sep = ",", row.names = FALSE, col.names = TRUE,
              quote = FALSE, na = "", eol = "\n", fileEncoding = "UTF-8")
}

# Only districts with a known yield and positive hectares enter either donor pool.
fill_yields <- function(d, crop) {
  known <- is.finite(d$yield_mt_ha) & d$yield_mt_ha > 0
  d$yield_mt_ha[!known] <- NA_real_
  source <- rep("district", nrow(d))
  geography <- d$GID_2
  for (level in c("province", "country")) {
    location <- if (level == "province") ids[1:2] else ids[1]
    grouping <- c(location, intersect("year", names(d)))
    groups <- do.call(paste, c(d[grouping], sep = "|"))
    tonnes <- ave(ifelse(known, d$area__ha * d$yield_mt_ha, 0), groups, FUN = sum)
    hectares <- ave(ifelse(known, d$area__ha, 0), groups, FUN = sum)
    eligible <- is.na(d$yield_mt_ha) & hectares > 0
    if (level == "province") eligible <- eligible & d$GID_1 != "ALL"
    d$yield_mt_ha[eligible] <- tonnes[eligible] / hectares[eligible]
    source[eligible] <- level
    geography[eligible] <- d[[tail(location, 1)]][eligible]
  }
  missing <- is.na(d$yield_mt_ha)
  source[missing] <- "unavailable"
  geography[missing] <- NA_character_
  d$production_mt <- d$yield_mt_ha * d$area__ha
  flags <- data.frame(commodity = rep(crop, nrow(d)), d[ids],
                      first_year = if ("year" %in% names(d)) d$year else rep(min(years), nrow(d)),
                      last_year = if ("year" %in% names(d)) d$year else rep(max(years), nrow(d)),
                      yield_source = source, source_GID = geography,
                      d[c("area__ha", "yield_mt_ha", "production_mt")])
  list(districts = d, flags = flags[!known, , drop = FALSE])
}

sum_districts <- function(d, keys, values) {
  group <- do.call(paste, c(d[keys], sep = "|"))
  unique_keys <- d[!duplicated(group), keys, drop = FALSE]
  amounts <- rowsum(as.matrix(d[values]), group, reorder = FALSE, na.rm = FALSE)
  cbind(unique_keys, as.data.frame(amounts, row.names = NULL))
}

ordered_rows <- function(x, keys) {
  x[do.call(order, c(x[keys], method = "radix")), , drop = FALSE]
}

make_table <- function(d, crop, level) {
  keys <- ids[seq_len(level + 1)]
  annual <- crop == "SOYB"
  by <- if (annual) c(keys, "year") else keys
  ld <- grep("^LD_", names(d), value = TRUE)
  base <- sum_districts(d, by, c("area__ha", "production_mt", ld))
  base$commodity <- crop
  if (annual) {
    base <- do.call(rbind, lapply(gases, function(gas) {
      data.frame(base[by], commodity = crop, gas_type = gas,
                 LD_emissions = base[[paste0("LD_", gas)]],
                 base[c("production_mt", "area__ha")])
    }))
    base$EF <- base$LD_emissions / base$production_mt
    base <- base[c(keys, "commodity", "gas_type", "year", "LD_emissions", "production_mt", "area__ha", "EF")]
    return(ordered_rows(base, c(keys, "gas_type", "year")))
  }
  base$yield_mt_ha <- base$production_mt / base$area__ha
  ef <- character()
  for (year in years) {
    for (gas in gases) {
      suffix <- paste(year, gas, sep = "_")
      col <- paste0("EF_", suffix)
      base[[col]] <- base[[paste0("LD_", suffix)]] / base$production_mt
      ef <- c(ef, col)
    }
  }
  descriptors <- c("commodity", "area__ha")
  if (crop == "COCO" && level == 1) descriptors <- rev(descriptors)
  ld_order <- unlist(lapply(gases, function(gas) paste("LD", years, gas, sep = "_")))
  ordered_rows(base[c(keys, descriptors, "yield_mt_ha", "production_mt", ld_order, ef)], keys)
}

# Keep the exact published serialization only after testing every column and key.
# Published fixed-map tables round both significant digits and tiny absolute values.
equivalent_to_reference <- function(x, old, keys) {
  if (!identical(names(x), names(old)) || nrow(x) != nrow(old)) return(FALSE)
  x <- ordered_rows(x, keys)
  old <- ordered_rows(old, keys)
  for (col in names(x)) {
    a <- x[[col]]
    literal <- old[[col]]
    b <- if (is.numeric(a)) as.numeric(literal) else literal
    if (!identical(is.na(a), is.na(b))) return(FALSE)
    ok <- !is.na(a)
    if (is.numeric(a) && is.numeric(b)) {
      tolerance <- 5.1e-10 + 5e-9 * abs(b)
      # Some published small factors have just three significant figures, e.g. 3.02E-05.
      scientific <- ok & grepl("^[0-9]+\\.[0-9]+[eE]-[0-9]+$", literal)
      if (any(scientific)) {
        tokens <- strsplit(tolower(literal[scientific]), "e", fixed = TRUE)
        half_unit <- vapply(tokens, function(t) {
          places <- nchar(sub(".*\\.", "", t[1]))
          0.5 * 10^(as.integer(t[2]) - places)
        }, numeric(1))
        tolerance[scientific] <- pmax(tolerance[scientific], half_unit * (1 + 1e-10))
      }
      if (any(abs(a[ok] - b[ok]) > tolerance[ok])) return(FALSE)
    } else if (!all(a[ok] == b[ok])) return(FALSE)
  }
  TRUE
}

build_crop <- function(crop, input, output, reference = NULL) {
  d <- read.csv(input, check.names = FALSE, stringsAsFactors = FALSE)
  annual <- crop == "SOYB"
  required <- if (annual) paste0("LD_", gases) else unlist(lapply(gases, function(g) paste("LD", years, g, sep = "_")))
  keys <- if (annual) c(ids, "year") else ids
  stopifnot(all(c(keys, "area__ha", "yield_mt_ha", required) %in% names(d)),
            !anyNA(d[keys]), !anyDuplicated(d[keys]), all(is.finite(d$area__ha)), all(d$area__ha > 0),
            all(is.finite(as.matrix(d[required]))), !any(grepl("[|,]", unlist(d[ids]))))
  if (annual) stopifnot(setequal(unique(d$year), years), all(d$GID_0 %in% c("ARG","BOL","BRA","PRY","URY")))
  if (crop == "COCO") stopifnot(all(d$GID_0 %in% c("GHA", "CIV")))
  filled <- fill_yields(d, crop)
  dir.create(output, recursive = TRUE, showWarnings = FALSE)
  for (level in 0:2) {
    x <- make_table(filled$districts, crop, level)
    filename <- sprintf("jdLUC_%s_admin%d.csv", prefix[[crop]], level)
    path <- file.path(output, filename)
    compare_keys <- ids[seq_len(level + 1)]
    if (annual) compare_keys <- c(compare_keys, "gas_type", "year")
    if (!is.null(reference)) {
      original <- file.path(reference, filename)
      old <- read.csv(original, check.names = FALSE, colClasses = "character", na.strings = c("", "NA"))
      if (equivalent_to_reference(x, old, compare_keys)) {
        if (!file.copy(original, path, overwrite = TRUE)) stop("Cannot preserve ", filename)
        next
      }
    }
    write_table(x, path)
  }
  filled$flags
}

crop_cli <- function(crop) {
  a <- commandArgs(trailingOnly = TRUE)
  if (length(a) < 2 || length(a) > 3) stop("Usage: Rscript crop.R district-input.csv.gz output-dir [published-dir]")
  ref <- if (length(a) == 3) a[3] else NULL
  flags <- build_crop(crop, a[1], a[2], ref)
  write_table(flags, file.path(a[2], paste0(crop, "_yield_estimates.csv")))
}
