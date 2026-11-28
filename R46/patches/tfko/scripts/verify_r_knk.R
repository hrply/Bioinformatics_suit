#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# verify.R -- functional smoke test for scTenifoldKnk v2.0.0
#
#  * package loads and reports version 2.0.0
#  * an in-silico knockout pipeline runs end to end on synthetic counts
#  * diffRegulation carries the 8-column layout (incl. `direction`)
#  * heatKernel works on the recovered WT network
# ---------------------------------------------------------------------------
cat("=== verify scTenifoldKnk ===\n")
cat("R           : ", R.version.string, "\n", sep = "")
cat("libPaths    : ", paste(.libPaths(), collapse = " | "), "\n", sep = "")

suppressPackageStartupMessages({library(scTenifoldKnk); library(scTenifoldNet)})

cat("scTenifoldKnk: ", as.character(packageVersion("scTenifoldKnk")), "\n", sep = "")
cat("scTenifoldNet: ", as.character(packageVersion("scTenifoldNet")), "\n", sep = "")
cat("enrichR      : ", as.character(packageVersion("enrichR")), "\n", sep = "")
cat("locfdr       : ", as.character(packageVersion("locfdr")), "\n", sep = "")
cat("Matrix       : ", as.character(packageVersion("Matrix")), "\n", sep = "")
cat("igraph       : ", as.character(packageVersion("igraph")), "\n", sep = "")
cat("MASS         : ", as.character(packageVersion("MASS")), "\n", sep = "")

stopifnot(as.character(packageVersion("scTenifoldKnk")) == "2.0.0")

set.seed(1); nCells <- 300; nGenes <- 60
X <- matrix(rnbinom(nGenes * nCells, size = 20, prob = 0.9), nrow = nGenes) +
     matrix(rpois(nGenes * nCells, lambda = 20), nrow = nGenes)
rownames(X) <- paste0("G", seq_len(nGenes)); colnames(X) <- paste0("C", seq_len(nCells))
cat("input matrix : ", nrow(X), " genes x ", ncol(X), " cells, libSize range ",
    paste(range(colSums(X)), collapse = " .. "), "\n", sep = "")

t0 <- Sys.time()
res <- scTenifoldKnk(X, gKO = "G5", qc_minLibSize = 100, qc_minPCT = 0.05,
                     nc_nComp = 5, nc_nCells = 100, nCores = 2, seed = 1)
cat("elapsed      : ", round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1), " s\n", sep = "")

cat("result names : ", paste(names(res), collapse = ", "), "\n", sep = "")

dr <- res$diffRegulation
cat("diffRegulation: ", nrow(dr), " rows x ", ncol(dr), " cols -> ",
    paste(colnames(dr), collapse = ", "), "\n", sep = "")
stopifnot("direction" %in% colnames(dr), ncol(dr) == 8)
print(utils::head(dr[, c("gene", "distance", "Z", "FC", "p.value", "p.adj", "direction")], 6))

cat("WT network  : ", paste(dim(res$tensorNetworks$WT), collapse = " x "), "\n", sep = "")
stopifnot(nrow(res$tensorNetworks$WT) == nGenes)

hk <- heatKernel(as.matrix(res$tensorNetworks$WT), t = 10)
cat("heatKernel dim: ", paste(dim(hk), collapse = " x "), "\n", sep = "")
stopifnot(nrow(hk) == nGenes, ncol(hk) == nGenes)

cat("\nOK: scTenifoldKnk v2.0.0 verified\n")
