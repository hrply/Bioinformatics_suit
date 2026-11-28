#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# versions.R -- snapshot the versions of the pre-existing "core" R packages
#               plus a full inventory of the site-library.
#
# usage: Rscript versions.R <core_outfile> [inventory_outfile]
#
# The core file must be byte-identical before and after installing
# scTenifoldKnk; any difference means the install forced a Matrix / igraph /
# MASS / cli / reshape2 / Seurat change and the deployment is a CONFLICT.
# ---------------------------------------------------------------------------
args      <- commandArgs(trailingOnly = TRUE)
outfile   <- if (length(args) >= 1) args[1] else "versions.txt"
inventory <- if (length(args) >= 2) args[2] else NA_character_

CORE <- c("Matrix", "igraph", "MASS", "Seurat", "cli", "reshape2")

ip  <- installed.packages()
ver <- function(p) if (p %in% rownames(ip)) ip[p, "Version"] else "MISSING"

lines <- c(
  sprintf("%-14s %s", "PACKAGE", "VERSION"),
  sprintf("%-14s %s", "--------------", "--------"),
  sprintf("%-14s %s", CORE, vapply(CORE, ver, character(1)))
)
writeLines(lines, outfile)
cat(paste(lines, collapse = "\n"), "\n")

if (!is.na(inventory)) {
  fn <- sort(rownames(ip))
  writeLines(sprintf("%-24s %s", fn, ip[fn, "Version"]), inventory)
  cat("inventory -> ", inventory, " (", length(fn), " packages)\n", sep = "")
}
