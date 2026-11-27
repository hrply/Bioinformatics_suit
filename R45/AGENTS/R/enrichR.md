# enrichR

Gene set enrichment analysis via the Enrichr API (dependency of scTenifoldKnk's `plotKO`).

## Environment

`library(enrichR)`

## Quick Demo

```r
library(enrichR)
dbs <- c("GO_Biological_Process_2025", "KEGG_2021_Human", "MSigDB_Hallmark_2020")
res <- enrichr(c("TREM2", "APOE", "TYROBP"), dbs)
res[["GO_Biological_Process_2025"]]
```

## Key Functions

- `enrichr`: Query Enrichr for a gene list against chosen databases
- `listEnrichrDbs`: List available databases
- `plotEnrich`: Plot enrichment results
