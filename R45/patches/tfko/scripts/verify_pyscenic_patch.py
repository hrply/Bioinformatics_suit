#!/usr/bin/env python
"""Exercise exactly the three pyscenic files that were patched for numpy 2.

  transform.py : module-level `np.object` -> `object`  (DF_META_DATA)
  rss.py       : `np.float`               -> `float`    (regulon_specificity_scores)
  diptest.py   : `np.float`               -> `float`    (diptst / dip_fn)

Before the patch:
  * importing pyscenic.transform raised
      AttributeError: module 'numpy' has no attribute 'object'
  * calling rss.regulon_specificity_scores / diptest.diptst raised
      AttributeError: module 'numpy' has no attribute 'float'
"""
import numpy as np
import pandas as pd

print("=" * 70)
print("pyscenic numpy-2 patch: direct exercise of the patched code paths")
print("=" * 70)

# ---------------------------------------------------------------- transform.py
# DF_META_DATA is a module-level constant: if `np.object` is still there, merely
# importing pyscenic.transform explodes.
from pyscenic.transform import DF_META_DATA, module2df, modules2df
from pyscenic import transform as T

print("\n[transform.py] DF_META_DATA dtypes (object = patched np.object):")
for col, dt in DF_META_DATA.dtypes.items():
    print(f"    {col} -> {dt}")
assert (DF_META_DATA.dtypes == "object").sum() == 3, "expected 3 object dtypes"
print("    -> np.object resolved to builtin object  OK")

# DF_META_DATA is used by pyscenic as a *dask meta* frame
# (prune.py: partial(from_delayed, meta=DF_META_DATA)) and as a column
# selector (transform.py: df[DF_META_DATA.columns]).
from dask.dataframe.utils import make_meta

meta_rt = make_meta(DF_META_DATA)
assert meta_rt.dtypes.equals(DF_META_DATA.dtypes)
print("    -> dask make_meta(DF_META_DATA) round-trips  OK")
print("    -> DF_META_DATA.columns is a", type(DF_META_DATA.columns).__name__,
      "of len", len(DF_META_DATA.columns))

# and the real code path module2df() runs end-to-end
from ctxcore.rnkdb import RankingDatabase
from ctxcore.genesig import Regulon


class TinyDB(RankingDatabase):
    """Minimal in-memory ranking database (features x genes)."""

    def __init__(self, genes, frame):
        super().__init__("tiny")
        self._genes = list(genes)
        self._frame = frame

    @property
    def total_genes(self):
        return len(self._genes)

    @property
    def genes(self):
        return tuple(self._genes)

    def load_full(self):
        return self._frame

    def load(self, gs):
        return self._frame


rng = np.random.default_rng(0)
genes = [f"G{i}" for i in range(60)]
# 2 motif features; feature "M1" ranks the signature genes first
ranks = pd.DataFrame(
    {
        "M1": [rng.permutation(60) for _ in range(1)][0],
        "M2": [rng.permutation(60) for _ in range(1)][0],
    },
    index=genes,
).T
db = TinyDB(genes, ranks)

regulon = Regulon(
    name="G0",
    gene2weight={f"G{i}": 1.0 for i in range(12)},
    gene2occurrence={f"G{i}": 1.0 for i in range(12)},
    transcription_factor="G0",
)
motif_annotations = pd.DataFrame(
    {"Annotation": ["ann1", "ann2"]},
    index=pd.MultiIndex.from_tuples(
        [("G0", "M1"), ("G0", "M2")], names=["TF", "MotifID"]
    ),
)

df = module2df(db, regulon, motif_annotations)
print(f"\n[transform.py] module2df() -> {type(df).__name__} shape={df.shape}")
print("    columns:", list(df.columns)[:4], "...")
assert isinstance(df, pd.DataFrame)
print("    -> module2df ran without the numpy2 AttributeError  OK")

# ---------------------------------------------------------------- rss.py
from pyscenic.rss import regulon_specificity_scores

auc_mtx = pd.DataFrame(
    rng.random((40, 3)),
    index=[f"c{i}" for i in range(40)],
    columns=["reg1", "reg2", "reg3"],
)
cell_types = pd.Series(
    ["A"] * 20 + ["B"] * 20, index=auc_mtx.index, name="cell_type"
)
rss = regulon_specificity_scores(auc_mtx, cell_types)
print(f"\n[rss.py] regulon_specificity_scores -> {rss.shape} (cell_type x regulon)")
print(rss.round(4).to_string())
assert rss.shape == (2, 3)
assert np.isfinite(rss.to_numpy()).all()
print("    -> np.float resolved to builtin float  OK")

# ---------------------------------------------------------------- diptest.py
from pyscenic.diptest import diptst, dip_fn

# dip_fn/diptst expect a 1-D sample vector (not a 2-D histogram)
data = np.sort(rng.normal(size=200))
d, pval, _ = diptst(data)
print(f"\n[diptest.py] diptst -> dip={d:.6f} p-value={pval:.6f}")
assert np.isfinite(pval) and 0.0 <= pval <= 1.0
print("    -> np.float resolved to builtin float  OK")

# also via the public binarization API that calls diptst
from pyscenic.binarization import binarize

auc_df = pd.DataFrame(
    {"reg1": rng.normal(size=200), "reg2": rng.normal(size=200)}
)
binned, thresholds = binarize(auc_df, seed=1)
print(f"[binarization] binarize() -> binned{binned.shape}, thresholds={dict(thresholds)}")
assert binned.shape == auc_df.shape
print("    -> diptest reached through the public binarize() API  OK")

print("\n" + "=" * 70)
print("PATCHED CODE PATHS: ALL OK")
print("=" * 70)
