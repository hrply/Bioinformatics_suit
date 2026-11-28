#!/usr/bin/env python
"""Task 2 verify: GenKI 0.2.3 end-to-end on a synthetic AnnData (200 cells x 80 genes)."""
import inspect
import os
import time

import numpy as np
import pandas as pd
import anndata

WORK = "/tmp/deploy/py/verify_genki"
os.makedirs(WORK, exist_ok=True)
os.chdir(WORK)  # GRN cache ("GRNs/") is written relative to cwd

print("=" * 70)
print("GenKI end-to-end verification")
print("=" * 70)

import GenKI
from GenKI import GenKI as GenKIFacade

try:
    from importlib.metadata import version as _v
    print("GenKI version      :", _v("GenKI"))
except Exception as exc:                                    # pragma: no cover
    print("GenKI version      : <unknown>", exc)
print("GenKI location     :", os.path.dirname(GenKI.__file__))

import torch
import torch_geometric
print("torch              :", torch.__version__, "| cuda:", torch.cuda.is_available())
print("torch_geometric    :", torch_geometric.__version__)
print("numpy              :", np.__version__)
print("anndata            :", anndata.__version__)

# ---------------------------------------------------------------- synthetic data
def make_adata():
    """Fresh AnnData each call.

    NOTE: GenKI.preprocessing.build_adata() mutates the AnnData *in place*
    (layers["norm"] = adata.X then adata.X = StandardScaler(...)), so the same
    object must NOT be reused across runs or it gets standardized twice.
    """
    rng = np.random.default_rng(42)
    n_cells, n_genes = 200, 80
    counts = rng.poisson(lam=2.0, size=(n_cells, n_genes)).astype(np.float32)
    return anndata.AnnData(
        X=counts,
        obs=pd.DataFrame(index=[f"cell{i+1}" for i in range(n_cells)]),
        var=pd.DataFrame(index=[f"G{i+1}" for i in range(n_genes)]),
    )


adata = make_adata()
print(f"\nsynthetic adata    : {adata.shape} (cells x genes), target gene = G1")

# ---------------------------------------------------------------- run GenKI
sig = inspect.signature(GenKIFacade.from_adata)
init_sig = inspect.signature(GenKIFacade.__init__)
print("from_adata signature:", sig)
print("GenKI.__init__      :", init_sig)
# grn_dir is a __init__ kwarg (from_adata forwards **kwargs to it)
HAS_GRN_DIR = "grn_dir" in init_sig.parameters
print("grn_dir supported   :", HAS_GRN_DIR)


def build_runner():
    kwargs = dict(target_gene=["G1"], preprocess=True)
    if HAS_GRN_DIR:
        kwargs["grn_dir"] = os.path.join(WORK, "GRNs")
    return GenKIFacade.from_adata(adata, **kwargs)


t0 = time.time()
runner = build_runner()
ranked = runner.run(epochs=5, seed=1, n_permutations=10)
elapsed = time.time() - t0

print(f"\nrun() finished in {elapsed:.1f} s")
print(f"ranked type        : {type(ranked)}")
print(f"ranked shape       : {ranked.shape}")
print(f"ranked columns     : {list(ranked.columns)}")
print("\n--- ranked head (top 10 perturbed genes) ---")
print(ranked.head(10).to_string())
print("\n--- ranked tail (5 least perturbed) ---")
print(ranked.tail(5).to_string())

assert isinstance(ranked, pd.DataFrame), "ranked is not a DataFrame"
assert len(ranked) > 0, "ranked result is empty"
assert "G1" in ranked.index, "target gene G1 missing from ranked output"
assert "dis" in ranked.columns and "rank" in ranked.columns
print("\nASSERTIONS PASSED: ranked DataFrame non-empty, contains target gene G1")

# determinism check (same seed, fresh AnnData -> same ranking)
kwargs = dict(target_gene=["G1"], preprocess=True)
if HAS_GRN_DIR:
    kwargs["grn_dir"] = os.path.join(WORK, "GRNs")
ranked2 = GenKIFacade.from_adata(make_adata(), **kwargs).run(
    epochs=5, seed=1, n_permutations=10
)
same = list(ranked.index) == list(ranked2.index)
print(f"determinism (seed=1 twice gives same order): {same}")
assert same, "GenKI run is not deterministic for the same seed"

print("\n" + "=" * 70)
print("GENKI VERIFY: OK")
print("=" * 70)
