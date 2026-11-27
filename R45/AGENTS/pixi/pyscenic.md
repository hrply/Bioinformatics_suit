# pySCENIC

Upstream TF activity screening: GRN inference + regulon activity (SCENIC).

## Environment

`import pyscenic`

Python: `/opt/scverse/.pixi/envs/default/bin/python`
Docker: `docker exec rbio /opt/scverse/.pixi/envs/default/bin/python script.py`

> 0.12.1，已打 numpy2 补丁（`np.object`/`np.float`/`np.msort`）+ arboreto dask>=2024 兼容补丁；`pyscenic grn`/`aucell` 可用。`pyscenic ctx` 需自备 motif 注释数据库（cistarget）。

## Quick Demo

```bash
# CLI: grn → (ctx) → aucell
pyscenic grn expr.tsv tf_list.txt -o adj.tsv --num_workers 8
pyscenic aucell expr.tsv reg.gmt -o auc_mtx.csv
```

```python
from pyscenic import grnboost, aucell
adjacencies = grnboost(expression_matrix, tf_names=tf_list)
auc_mtx = aucell(expression_matrix, regulons)
```

## Key Functions

- `grnboost`: Infer gene regulatory network using gradient boosting
- `aucell`: Score regulon activity per cell using AUC
- `prune2df`: Prune modules to identify regulons (needs cisTarget DBs)
- `binarize`: Binarize AUC matrix (diptest thresholding)
