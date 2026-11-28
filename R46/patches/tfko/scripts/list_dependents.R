#!/usr/bin/env Rscript
# Emit the list of installed packages that depend on any of the core packages.
CORE <- c("Matrix","igraph","MASS","Seurat","cli","reshape2")
ip <- installed.packages()
desc <- ip[, c("Depends","Imports","LinkingTo")]
dep_of <- function(pkg) {
  f <- paste(desc[rownames(desc) != pkg, , drop=FALSE], collapse=",")
  rownames(desc)[grepl(paste0("(^|[,[:space:]])", pkg, "([,[:space:](]|$)"), f)]
}
d <- unique(unlist(lapply(CORE, dep_of)))
d <- setdiff(d, c(CORE, "scTenifoldKnk", "scTenifoldNet"))
cat(sort(d), sep="\n")
