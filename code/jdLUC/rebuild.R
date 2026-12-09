command <- commandArgs(FALSE)
file_arg <- grep("^--file=", command, value = TRUE)
script <- if (length(file_arg)) sub("^--file=", "", file_arg[1]) else command[match("-f", command) + 1]
source(file.path(dirname(normalizePath(script)), "factors.R"))

a <- commandArgs(trailingOnly = TRUE)
if (length(a) < 2 || length(a) > 3) stop("Usage: Rscript rebuild.R district-input-dir output-dir [published-dir]")
reference <- if (length(a) == 3) a[3] else NULL
flags <- lapply(names(prefix), function(crop) {
  build_crop(crop, file.path(a[1], paste0(crop, ".csv.gz")), a[2], reference)
})
write_table(do.call(rbind, flags), file.path(a[2], "yield_estimates.csv"))
