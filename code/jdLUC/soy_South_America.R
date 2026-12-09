# Rebuild SOYB district, province and country factors for 2020 through 2024.
command <- commandArgs(FALSE)
file_arg <- grep("^--file=", command, value = TRUE)
script <- if (length(file_arg)) sub("^--file=", "", file_arg[1]) else command[match("-f", command) + 1]
source(file.path(dirname(normalizePath(script)), "factors.R"))
crop_cli("SOYB")
