#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# conflict_check.R -- prove that installing scTenifoldKnk did not damage the
# pre-existing R stack.
#
#  1. every "core" package must still load
#  2. scTenifoldKnk / scTenifoldNet / enrichR / locfdr must load
#  3. the core package versions must be unchanged (compared against
#     before_versions.txt when it is supplied)
#
# The exhaustive "every dependent of the core stack still loads" check lives in
# loadtest.sh -- it runs one pristine Rscript per dependent package, because a
# single shared session produces false failures from cross-package masking
# (e.g. R.utils::verbose colliding with another package in the same session).
#
# usage: Rscript conflict_check.R [before_versions.txt]
# ---------------------------------------------------------------------------
args      <- commandArgs(trailingOnly = TRUE)
before_f  <- if (length(args) >= 1) args[1] else NA_character_

CORE <- c("Matrix", "igraph", "MASS", "Seurat", "cli", "reshape2")
NEW  <- c("scTenifoldNet", "enrichR", "locfdr", "scTenifoldKnk")
FAIL <- 0

cat("=== 1. library() of core packages ===\n")
for (p in CORE) {
  ok <- tryCatch(
    suppressWarnings(suppressPackageStartupMessages(
      require(p, character.only = TRUE, quietly = TRUE))),
    error = function(e) FALSE)
  cat(sprintf("  %-12s %s\n", p, if (isTRUE(ok)) "LOAD OK" else "*** LOAD FAILED ***"))
  if (!isTRUE(ok)) FAIL <- FAIL + 1
}

cat("\n=== 2. library() of newly installed packages ===\n")
for (p in NEW) {
  ok <- tryCatch(
    suppressWarnings(suppressPackageStartupMessages(
      require(p, character.only = TRUE, quietly = TRUE))),
    error = function(e) FALSE)
  cat(sprintf("  %-16s %s", p, if (isTRUE(ok)) "LOAD OK" else "*** LOAD FAILED ***"))
  if (isTRUE(ok)) cat(sprintf("  (v%s)\n", as.character(packageVersion(p))))
  else { cat("\n"); FAIL <- FAIL + 1 }
}

cat("\n=== 3. core package versions now ===\n")
ip <- installed.packages()
now <- vapply(CORE, function(p) ip[p, "Version"], character(1))
for (p in CORE) cat(sprintf("  %-12s %s\n", p, now[[p]]))

if (!is.na(before_f) && file.exists(before_f)) {
  cat("\n=== 4. compare against ", basename(before_f), " ===\n", sep = "")
  old <- readLines(before_f)
  old <- old[!grepl("^(PACKAGE|-+)", old)]
  oldv <- setNames(sub("^\\s*(\\S+)\\s+(\\S+)$", "\\2", old),
                   sub("^\\s*(\\S+)\\s+(\\S+)$", "\\1", old))
  for (p in CORE) {
    same <- identical(oldv[[p]], now[[p]])
    cat(sprintf("  %-12s before=%-10s after=%-10s %s\n",
                p, oldv[[p]], now[[p]], if (same) "UNCHANGED" else "*** CHANGED ***"))
    if (!same) FAIL <- FAIL + 1
  }
}

cat("\nCONFLICT_CHECK_FAILURES=", FAIL, "\n", sep = "")
if (FAIL > 0) quit(status = 1)
cat("CONFLICT_CHECK: PASS\n")
