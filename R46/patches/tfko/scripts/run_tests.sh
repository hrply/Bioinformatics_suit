#!/usr/bin/env bash
# Run the upstream testthat suite of scTenifoldKnk against the INSTALLED package.
set -uo pipefail
WORK=/tmp/deploy/r_knk
SRC="$WORK/src/scTenifoldKnk/tests"
export R_LIBS_SITE=/usr/local/lib/R/site-library

Rscript -e '
if (!requireNamespace("testthat", quietly=TRUE)) { cat("testthat MISSING\n"); quit(status=3) }
cat("testthat ", as.character(packageVersion("testthat")), "\n", sep="")
res <- testthat::test_dir(commandArgs(trailingOnly=TRUE)[1],
                          package = "scTenifoldKnk",
                          reporter = "summary", stop_on_failure = FALSE)
df <- as.data.frame(res)
cat("\n=== SUMMARY ===\n")
cat("files   :", nrow(df), "\n")
cat("PASS    :", sum(df$passed), "\n")
cat("FAIL    :", sum(df$failed), "\n")
cat("ERROR   :", sum(df$error), "\n")
cat("SKIP    :", sum(df$skipped), "\n")
if (sum(df$failed) + sum(df$error) > 0) quit(status=1)
cat("UPSTREAM_TESTS: PASS\n")
' "$SRC/testthat"
