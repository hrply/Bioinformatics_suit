# GenKI

Virtual knockout cross-validation: in-silico gene KO inference from scRNA-seq via a variational graph auto-encoder (VGAE).

## Environment

`from GenKI import GenKI`

Python: `/opt/scverse/.pixi/envs/default/bin/python`
Docker: `docker exec rbio /opt/scverse/.pixi/envs/default/bin/python script.py`

> 0.2.3 (PyPI)，复用环境内 conda torch 2.14.1 + torch-geometric 2.8.1。
> 注意：`build_adata()` 会原地修改传入的 AnnData，重复运行需用新对象。

## Quick Demo

```python
from GenKI import GenKI
ranked = GenKI.from_h5ad("wt.h5ad", target_gene=["TUBG1"]).run(
    epochs=100, seed=8096, n_permutations=100)
print(ranked)   # genes ranked by perturbation effect (dis/index/hit/rank)
```

## Key Functions

- `GenKI.from_h5ad` / `GenKI.from_adata`: Load data and knock out target gene(s)
- `.run(epochs, seed, n_permutations)`: Train VGAE and rank perturbation effects
- `.fit()` / `.predict()`: Separate train/infer steps for inspection
