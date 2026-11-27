suppressPackageStartupMessages({library(scTenifoldKnk); library(scTenifoldNet)})
v <- as.character(packageVersion("scTenifoldKnk"))
cat("VERSION:", v, "\n")
stopifnot(v == "2.0.0")
set.seed(1); nCells <- 300; nGenes <- 60
X <- matrix(rnbinom(nGenes * nCells, size = 20, prob = 0.9), nrow = nGenes) +
     matrix(rpois(nGenes * nCells, lambda = 20), nrow = nGenes)
rownames(X) <- paste0("G", seq_len(nGenes)); colnames(X) <- paste0("C", seq_len(nCells))
res <- scTenifoldKnk(X, gKO = "G5", qc_minLibSize = 100, qc_minPCT = 0.05,
                     nc_nComp = 5, nc_nCells = 100, nCores = 2, seed = 1)
dr <- res$diffRegulation
cat("dim:", dim(dr), "\n"); print(head(dr, 4))
stopifnot("direction" %in% colnames(dr), ncol(dr) == 8)
hk <- heatKernel(as.matrix(res$tensorNetworks$WT), t = 10)
cat("heatKernel dim:", dim(hk), "\n")
cat("OK: scTenifoldKnk v2.0.0 verified\n")
