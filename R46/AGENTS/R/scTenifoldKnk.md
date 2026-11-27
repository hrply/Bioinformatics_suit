# scTenifoldKnk

In-silico knockout experiments on single-cell gene regulatory networks; **v2.0** adds up/down **direction prediction** and a heat-kernel transcriptome-wide screen.

## Environment

`library(scTenifoldKnk)`

R 4.5.2 site-library。依赖 scTenifoldNet (>=1.4.3) + enrichR。

## Quick Demo

```r
library(scTenifoldKnk)
knk <- scTenifoldKnk(countMatrix, gKO = "TREM2")      # 或 gKO = c("Hnf4a","Hnf4g")
head(knk$diffRegulation)   # distance/Z/FC/p.value/p.adj + direction/directionScore (v2.0)

# 转录组范围敲除筛选（heat manifold，成本不随 KO 数线性增长）
tw <- scTenifoldKnk(countMatrix, transcriptomeWide = TRUE)
tw$perturbationDistances; tw$perturbationDirections
```

## Key Functions

- `scTenifoldKnk`: Core virtual-knockout pipeline (diffRegulation + direction)
- `knockoutDirection`: Predict up/down response per gene from WT expression
- `heatKernel` / `hkManifoldAlignment`: Heat-kernel manifold for fast transcriptome-wide screens
- `perturbationMap`: Rank KOs by similarity to a reference (e.g. disease) signature
- `plotKO`: Visualize + Enrichr enrichment of a KO result
