# scTenifoldNet

Construct and compare single-cell gene regulatory networks (scGRN) from scRNA-seq (tensor decomposition + manifold alignment). Dependency of scTenifoldKnk.

## Environment

`library(scTenifoldNet)`

## Quick Demo

```r
library(scTenifoldNet)
net <- scTenifoldNet(X = counts)                       # 构建 scGRN
# 或比较两组：
cmp <- scTenifoldNet(X = counts_wt, Y = counts_ko)     # WT vs KO 差异调控
cmp$diffRegulation
```

## Key Functions

- `makeNetworks`: PCA-regression network construction (subsampled)
- `tensorDecomposition`: CANDECOMP/PARAFAC tensor denoising
- `manifoldAlignment`: Non-linear manifold alignment of two networks
- `cpmNormalization` / `scQC` / `checkMemory`: Preprocessing utilities
