#!/usr/bin/env python
"""scGPA / DoseDirKO verification against the dedicated pixi env at /opt/scGPA."""
import importlib
import os
import sys
import traceback

APP = os.environ.get("SCGPA_APP", "/opt/scGPA/repo/backend/virtualcell_service/app")
sys.path.insert(0, APP)

failures = []


def section(title):
    print("\n" + "=" * 66)
    print(title)
    print("=" * 66)


section("0. ENVIRONMENT")
import importlib.metadata as md
print("python  :", sys.version.split()[0])
print("exe     :", sys.executable)
print("app dir :", APP)
for p in ["numpy", "scipy", "pandas", "scikit-learn", "tensorly", "umap-learn",
          "matplotlib", "anndata", "scanpy", "harmonypy", "python-igraph",
          "leidenalg", "fastapi", "uvicorn", "pydantic", "requests", "requests-cache"]:
    try:
        print(f"  {p:16s} {md.version(p)}")
    except Exception as e:
        print(f"  {p:16s} MISSING ({e})")
        failures.append(f"pkg {p} missing")

section("1. MODULE IMPORTS")
MODULES = ["dosedirko", "dosedirko.ko", "dosedirko.direction", "dosedirko.grn_pcr",
           "dosedirko.embed_align", "dosedirko.preprocess", "dosedirko.stability",
           "dosedirko.tensor_denoise", "dosedirko.io", "dosedirko.api"]
for m in MODULES:
    try:
        importlib.import_module(m)
        print(f"  OK    {m}")
    except Exception as e:
        print(f"  FAIL  {m}: {type(e).__name__}: {e}")
        traceback.print_exc()
        failures.append(f"import {m}")

section("2. SPEC SMOKE TEST (ko.py / direction.py)")
import numpy as np
from dosedirko.ko import apply_dose_ko
from dosedirko.direction import compute_direct_input, propagate_direction

np.random.seed(1)
W = np.random.rand(50, 50).astype(np.float32)
baseline = np.random.rand(50).astype(np.float32)
Wko = apply_dose_ko(W, 0, 0.8)
assert Wko.shape == (50, 50) and np.allclose(Wko[0, :], 0.2 * W[0, :])
u = compute_direct_input(W, 0, 0.8, baseline)
delta = propagate_direction(W, u)
print("dosedirko OK", Wko.shape, delta.shape, int((delta != 0).sum()))
assert delta.shape == (50,)
# direction semantics: u = -alpha * W[g0] * baseline[g0]
expect_u = -0.8 * W[0, :] * baseline[0]
assert np.allclose(u, expect_u, atol=1e-5), "compute_direct_input mismatch"
print("  apply_dose_ko / compute_direct_input / propagate_direction semantics OK")

section("3. FUNCTIONAL SMOKE TEST (remaining modules)")
# grn_pcr
from dosedirko.grn_pcr import build_pcr_network, build_subsampled_networks
rng = np.random.default_rng(0)
X = rng.random((40, 12)).astype(np.float32)
Wnet = build_pcr_network(X, pca_k=5, ridge_alpha=1.0)
assert Wnet.shape == (12, 12) and np.allclose(np.diag(Wnet), 0)
nets = build_subsampled_networks(X, n_subsample=3, subsample_frac=0.8, pca_k=5)
assert len(nets) == 3 and nets[0].shape == (12, 12)
print("  grn_pcr: build_pcr_network/build_subsampled_networks OK", Wnet.shape)

# embed_align
from dosedirko.embed_align import build_similarity, spectral_embedding, procrustes_align
S = build_similarity(Wnet)
assert S.shape == (12, 12) and np.allclose(np.diag(S), 0) and np.allclose(S, S.T)
Z = spectral_embedding(S, embed_dim=4)
assert Z.shape[0] == 12 and Z.shape[1] == 4
Za = procrustes_align(Z, Z + 0.01 * rng.random(Z.shape))
assert Za.shape == Z.shape
print("  embed_align: build_similarity/spectral_embedding/procrustes_align OK", Z.shape)

# preprocess
from dosedirko.preprocess import (filter_genes_min_cells, select_top_genes_by_variance,
                                  normalize_log1p_cp10k)
from scipy import sparse
genes = [f"G{i}" for i in range(12)]
Xsp = sparse.csr_matrix(X)
Xf, g2 = filter_genes_min_cells(Xsp, genes, 5)
Xs, g3 = select_top_genes_by_variance(Xf, g2, 5, include_genes=["G0"])
assert "G0" in g3 and len(g3) >= 5
Xn = normalize_log1p_cp10k(Xs)
assert Xn.dtype == np.float32 and Xn.shape == Xs.shape
print("  preprocess: filter/select_top_genes_by_variance/normalize_log1p_cp10k OK", Xn.shape)

# stability
from dosedirko.stability import aggregate_runs
eff = rng.random((5, 12)).astype(np.float32)
dlt = rng.random((5, 12)).astype(np.float32)
df = aggregate_runs(eff, dlt, genes)
assert df.shape[0] == 12 and set(["gene", "direction", "p_up", "p_down"]).issubset(df.columns)
print("  stability: aggregate_runs OK", df.shape, "| columns:", list(df.columns))

# tensor_denoise
from dosedirko.tensor_denoise import denoise_cp
T_hat, W_wt = denoise_cp(nets, rank=3, n_iter_max=50)
assert W_wt.shape == (12, 12)
print("  tensor_denoise: denoise_cp OK", T_hat.shape, W_wt.shape)

# io
from dosedirko.io import read_10x_mtx
import tempfile, pathlib
with tempfile.TemporaryDirectory() as td:
    b = pathlib.Path(td)
    (b / "matrix.mtx").write_text("%%MatrixMarket matrix coordinate real general\n3 4 5\n1 1 1.0\n2 2 2.0\n3 1 3.0\n1 3 4.0\n2 3 5.0\n")
    (b / "features.tsv").write_text("g1\tGENE1\ng2\tGENE2\ng3\tGENE3\n")
    (b / "barcodes.tsv").write_text("bc1\nbc2\nbc3\nbc4\n")
    Xm, gm, bc = read_10x_mtx(str(b))
    assert Xm.shape == (4, 3) and len(gm) == 3 and len(bc) == 4
    print("  io: read_10x_mtx OK", Xm.shape, gm)

section("4. END-TO-END DoseDirKO.run()")
from dosedirko.api import DoseDirKO
rng = np.random.default_rng(7)
Xe = rng.random((60, 24)).astype(np.float32)
ge = [f"G{i}" for i in range(24)]
runner = DoseDirKO(n_subsample=3, subsample_frac=0.8, pca_k=8, cp_rank=3,
                   embed_dim=5, beta=0.2, n_hops=3, n_runs=3, n_top_genes=20)
df = runner.run(Xe, ge, ko_gene="G3", alpha=0.8)
assert df.shape[0] == 20, df.shape
assert df.attrs["ko_gene"] == "G3"
up = int((df["direction"] == "up").sum())
down = int((df["direction"] == "down").sum())
print(f"  DoseDirKO.run OK -> DataFrame {df.shape} | up={up} down={down} ambiguous={df.shape[0]-up-down}")
print(df.head(5).to_string())

section("5. SCANPY / ANNDATA STACK (independent of dosedirko)")
import anndata as ad
import scanpy as sc
print("  scanpy", sc.__version__, "| anndata", ad.__version__)
a = ad.AnnData(X=rng.random((30, 10)).astype(np.float32))
a.obs_names = [f"c{i}" for i in range(30)]
a.var_names = [f"g{i}" for i in range(10)]
a.obs["ct"] = ["A"] * 15 + ["B"] * 15
sc.pp.normalize_total(a, target_sum=1e4)
sc.pp.log1p(a)
print("  scanpy pp.normalize_total + pp.log1p OK | X mean =", float(a.X.mean()))
sc.pp.pca(a, n_comps=3)
print("  scanpy pp.pca OK | X shape =", a.X.shape)

section("RESULT")
if failures:
    print("FAILURES:")
    for f in failures:
        print("  -", f)
    sys.exit(1)
print("ALL CHECKS PASSED")
