# DrugReflector

转录组逆转虚拟筛选：rank compounds whose expression signature reverses a query signature, using an ensemble of neural networks (Cellarity).

## Environment

`import drugreflector`

Python: `/opt/scverse/.pixi/envs/default/bin/python`
Docker: `docker exec rbio /opt/scverse/.pixi/envs/default/bin/python script.py`

> 1.0.1 (GitHub `Cellarity/drugreflector`，不在 PyPI)。
> 集成模型 checkpoints（3 fold，~87MB each）在 `/opt/drugreflector/checkpoints/`。
> 输入为 978 landmark genes 的 v-score signature；输出 9597 compounds 排序。

## Quick Demo

```python
from drugreflector import DrugReflector
model = DrugReflector(checkpoint_paths=[f"/opt/drugreflector/checkpoints/model_fold_{i}.pt" for i in range(3)])
preds = model.predict(vscore_series)        # Series/DataFrame/AnnData over 978 landmarks
tops = model.get_top_compounds(vscore_series, n_top=10)
```

CLI:
```bash
drugreflector signature.h5ad --model1 .../model_fold_0.pt --model2 .../model_fold_1.pt --model3 .../model_fold_2.pt -o predictions.csv
```

## Key Functions

- `DrugReflector(checkpoint_paths)`: Load ensemble (3 checkpoints)
- `.predict(signature)`: Rank all compounds (rank/logit/prob)
- `.get_top_compounds(signature, n_top)`: Top-N reversal compounds
