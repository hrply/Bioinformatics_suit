#!/usr/bin/env Rscript
# Load exactly one package in a pristine R process.
# argv[1] = package name.  Exit 0 = loaded, 1 = failed.
p <- commandArgs(trailingOnly = TRUE)[1]
ok <- tryCatch({
  suppressWarnings(suppressPackageStartupMessages(require(p, character.only = TRUE, quietly = TRUE)))
}, error = function(e) {
  cat("ERROR:", conditionMessage(e), "\n", file = stderr())
  FALSE
})
if (!isTRUE(ok)) {
  cat("FAIL\n", file = stderr())
  quit(status = 1)
}
cat("OK\n")
quit(status = 0)
