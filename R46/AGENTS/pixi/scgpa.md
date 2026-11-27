# scGPA

TF→基因层面方向性补充：LLM-assisted directional virtual gene perturbation analysis from single-cell transcriptomes（BMC Genomics 2026）。核心计算模块为 `dosedirko`（DoseDirKO）。

## Environment

独立 pixi workspace（因 anndata>=0.12 / numpy 2.4 与主 default env 的 anndata<0.11 冲突）：

Python: `/opt/scGPA/.pixi/envs/default/bin/python`
Code:   `/opt/scGPA/repo/backend/virtualcell_service/`（核心 `app/dosedirko/`）
Docker: `docker exec rbio /opt/scGPA/.pixi/envs/default/bin/python script.py`

使用时设 `PYTHONPATH=/opt/scGPA/repo/backend/virtualcell_service/app`。

## Quick Demo

```python
import numpy as np
from dosedirko.ko import apply_dose_ko
from dosedirko.direction import compute_direct_input, propagate_direction
from dosedirko.api import DoseDirKO

runner = DoseDirKO(n_subsample=8, pca_k=8, cp_rank=3, n_runs=3, n_top_genes=50)
df = runner.run(X, genes, ko_gene="G3", alpha=0.8)   # -> direction: up/down/ambiguous
```

完整 agent（LLM 注释 + 证据整合）需配置 LLM API（见 repo `backend/agent_api`）。

## Key Functions

- `apply_dose_ko(W, g0_idx, alpha)`: Dose-scaled virtual knockout on the GRN
- `compute_direct_input` / `propagate_direction`: Signed perturbation propagation (up/down)
- `DoseDirKO.run(X, genes, ko_gene)`: End-to-end directional KO → ranked genes
- `grn_pcr.build_pcr_network` / `embed_align.procrustes_align` / `tensor_denoise.denoise_cp`: GRN→embed→denoise pipeline
