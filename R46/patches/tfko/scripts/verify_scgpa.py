#!/usr/bin/env python
"""scGPA (gene-perturb-agent / DoseDirKO) deployment verification.

Run with:
  PYTHONPATH=/opt/scGPA/repo/backend/virtualcell_service/app \
    MTX_DIR=/tmp/deploy/scgpa/mtx_synth VCACHE_DIR=/tmp/deploy/scgpa/cache \
    /opt/scGPA/.pixi/envs/default/bin/python /tmp/deploy/scgpa/verify.py
"""
import importlib
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import time
import traceback
from pathlib import Path

import numpy as np

SVC = "/opt/scGPA/repo/backend/virtualcell_service"
APP = os.environ.get("SVC_APP", "/opt/scGPA/repo/backend/virtualcell_service/app")
DEPLOY = Path(os.environ.get("DEPLOY_DIR", "/tmp/deploy/scgpa"))
PY = "/opt/scGPA/.pixi/envs/default/bin/python"

# self-contained: make dosedirko importable even without PYTHONPATH in the env
if APP not in sys.path:
    sys.path.insert(0, APP)

PASSED, FAILED = [], []


def check(name, fn):
    try:
        msg = fn()
        PASSED.append(name)
        print(f"[PASS] {name} :: {msg}", flush=True)
        return msg
    except Exception as exc:  # noqa: BLE001
        FAILED.append((name, f"{type(exc).__name__}: {exc}"))
        print(f"[FAIL] {name} :: {type(exc).__name__}: {exc}", flush=True)
        traceback.print_exc()
        return None


def section(title):
    print(f"\n{'=' * 78}\n== {title}\n{'=' * 78}", flush=True)


# --------------------------------------------------------------------------
# 0. environment
# --------------------------------------------------------------------------
def t_env():
    import anndata
    import numpy
    import pandas
    import scanpy
    import scipy
    import sklearn
    import tensorly
    info = {
        "python": sys.version.split()[0],
        "executable": sys.executable,
        "numpy": numpy.__version__,
        "scipy": scipy.__version__,
        "pandas": pandas.__version__,
        "scikit-learn": sklearn.__version__,
        "tensorly": tensorly.__version__,
        "anndata": anndata.__version__,
        "scanpy": scanpy.__version__,
    }
    print("ENV: " + json.dumps(info, indent=2), flush=True)
    assert numpy.__version__.startswith("2."), "numpy must be 2.x"
    assert anndata.__version__.startswith("0.12."), "anndata must be 0.12.x"
    assert scanpy.__version__.startswith("1.11."), "scanpy must be 1.11.x"
    assert pandas.__version__.startswith("3."), "pandas must be 3.x"
    return info


section("0. environment")
t_env()

# --------------------------------------------------------------------------
# 1. module imports (10 modules)
# --------------------------------------------------------------------------
MODULES = [
    "dosedirko",
    "dosedirko.ko",
    "dosedirko.direction",
    "dosedirko.grn_pcr",
    "dosedirko.embed_align",
    "dosedirko.preprocess",
    "dosedirko.stability",
    "dosedirko.tensor_denoise",
    "dosedirko.io",
    "dosedirko.api",
]


def t_imports():
    mods = []
    for name in MODULES:
        m = importlib.import_module(name)
        assert m is not None
        mods.append(name)
    from dosedirko import DoseDirKO
    from dosedirko.api import DoseDirKO as DoseDirKO2
    assert DoseDirKO is DoseDirKO2
    assert len(mods) == 10
    return f"{len(mods)} modules imported: {', '.join(mods)}"


section("1. module imports")
check("import_10_modules", t_imports)

# --------------------------------------------------------------------------
# 2. semantic assertions
# --------------------------------------------------------------------------
from dosedirko.ko import apply_dose_ko  # noqa: E402
from dosedirko.direction import (  # noqa: E402
    compute_direct_input,
    propagate_direction,
)


def t_apply_dose_ko():
    rng = np.random.default_rng(0)
    W = rng.normal(size=(6, 6)).astype(np.float32)
    Wko = apply_dose_ko(W, 0, 0.8)
    assert Wko.shape == W.shape
    # row 0 scaled by (1 - alpha) = 0.2
    assert np.allclose(Wko[0, :], 0.2 * W[0, :], atol=1e-6), "row 0 must be 0.2x"
    # other rows untouched
    assert np.allclose(Wko[1:, :], W[1:, :], atol=0)
    # input not mutated
    assert np.allclose(W, Wko / np.where(np.arange(6)[:, None] == 0, 0.2, 1.0), atol=1e-6)
    # alpha=1 -> row zeroed ; alpha=0 -> identity
    assert np.allclose(apply_dose_ko(W, 0, 1.0)[0, :], 0.0)
    assert np.allclose(apply_dose_ko(W, 0, 0.0), W)
    # invalid alpha raises
    for bad in (-0.1, 1.5):
        try:
            apply_dose_ko(W, 0, bad)
        except ValueError:
            pass
        else:
            raise AssertionError(f"alpha={bad} should raise ValueError")
    return "row0 == 0.2*W[0]; other rows unchanged; alpha bounds enforced"


def t_compute_direct_input():
    rng = np.random.default_rng(1)
    W = rng.normal(size=(6, 6)).astype(np.float32)
    baseline = rng.uniform(0.5, 3.0, size=6).astype(np.float32)
    u = compute_direct_input(W, 0, 0.8, baseline)
    expected = -0.8 * W[0, :] * baseline[0]
    assert u.shape == (6,), u.shape
    assert u.dtype == np.float32, u.dtype
    assert np.allclose(u, expected, atol=1e-6), f"{u} != {expected}"
    return f"u == -alpha*W[0]*baseline[0] (max|diff|={np.abs(u - expected).max():.2e})"


def t_propagate_direction():
    rng = np.random.default_rng(2)
    n = 6
    W = rng.normal(size=(n, n)).astype(np.float32)
    u = rng.normal(size=n).astype(np.float32)
    d = propagate_direction(W, u, beta=0.2, n_hops=3)
    assert d.shape == (n,), d.shape
    assert d.dtype == np.float32, d.dtype
    # manual reference
    ref = u.copy()
    cur = u
    for i in range(3):
        cur = W.T @ cur
        ref = ref + (0.2 ** (i + 1)) * cur
    assert np.allclose(d, ref, atol=1e-4), "propagation mismatch"
    # beta=0 -> pure direct input
    d0 = propagate_direction(W, u, beta=0.0, n_hops=3)
    assert np.allclose(d0, u, atol=1e-5)
    # n_hops=0 -> pure direct input
    d1 = propagate_direction(W, u, beta=0.2, n_hops=0)
    assert np.allclose(d1, u, atol=1e-5)
    return f"shape {d.shape} matches signed 3-hop propagation"


section("2. semantic assertions")
check("apply_dose_ko", t_apply_dose_ko)
check("compute_direct_input", t_compute_direct_input)
check("propagate_direction", t_propagate_direction)


# --------------------------------------------------------------------------
# 3. end-to-end DoseDirKO.run
# --------------------------------------------------------------------------
def make_counts(n_cells=60, n_genes=24, seed=7):
    """Synthetic single-cell-like counts with a known latent structure.

    Layout (genes G0..G23):
      G3    : ko target, strong loading on latent factor f1
      G4-G9 : co-expressed with f1  -> expected DOWN after G3 KO
      G10-14: anti-correlated w/ f1 -> expected UP after G3 KO
      G15-19: independent factor f2 -> expected AMBIGUOUS
      G20-23: all-zero -> dropped by min-cells filter (24 -> 20 genes)
    """
    rng = np.random.default_rng(seed)
    f1 = rng.normal(size=n_cells)
    f2 = rng.normal(size=n_cells)
    base = rng.uniform(0.3, 1.2, size=n_genes)
    lam = np.zeros((n_genes, 2))
    lam[0, 0] = 1.2
    lam[1, 0] = -0.9
    lam[2, 0] = 0.4
    lam[3, 0] = 1.6          # KO gene
    lam[4:10, 0] = 1.3       # down-stream (same sign as G3)
    lam[10:15, 0] = -1.1     # anti-correlated with G3
    lam[15:20, 1] = 1.2      # independent of G3
    # lam (n_genes x 2) @ (2 x n_cells) -> (n_genes x n_cells) -> transpose
    rate = np.exp(base[None, :] + (lam @ np.vstack([f1, f2])).T)
    counts = rng.poisson(rate).astype(np.float64)
    counts[:, 20:24] = 0.0   # 4 dead genes -> filtered out
    return counts


def t_e2e():
    from dosedirko.api import DoseDirKO
    counts = make_counts()
    genes = [f"G{i}" for i in range(counts.shape[1])]
    assert counts.shape == (60, 24), counts.shape
    t0 = time.time()
    model = DoseDirKO(random_state=0)
    df = model.run(counts, genes, ko_gene="G3", alpha=0.8)
    dt = time.time() - t0
    assert df.shape == (20, 9), f"expected (20, 9), got {df.shape}"
    expected_cols = [
        "gene", "effect_mean", "effect_ci_low", "effect_ci_high",
        "delta_mean", "direction", "p_up", "p_down", "topk_freq",
    ]
    assert list(df.columns) == expected_cols, list(df.columns)
    dirs = set(df["direction"].unique().tolist())
    assert dirs <= {"up", "down", "ambiguous"}, dirs
    counts_by_dir = df["direction"].value_counts().to_dict()
    # 4 all-zero genes must be dropped by the min-cells filter -> 20 genes left
    assert set(df["gene"]) == {f"G{i}" for i in range(20)}, sorted(df["gene"])
    assert "G20" not in set(df["gene"])
    # sorted by effect_mean desc
    assert list(df["effect_mean"]) == sorted(df["effect_mean"], reverse=True)
    # attrs propagated
    assert df.attrs.get("ko_gene") == "G3"
    assert df.attrs.get("alpha") == 0.8
    # per-label sanity: genes 4-9 -> down, 10-14 -> up
    lab = dict(zip(df["gene"], df["direction"]))
    down_hit = sum(lab.get(f"G{i}") == "down" for i in range(4, 10))
    up_hit = sum(lab.get(f"G{i}") == "up" for i in range(10, 15))
    amb_hit = sum(lab.get(f"G{i}") == "ambiguous" for i in range(15, 20))
    print(f"E2E result head:\n{df.head(8).to_string(index=False)}", flush=True)
    print(f"E2E direction counts: {counts_by_dir}", flush=True)
    return (
        f"shape={df.shape} in {dt:.1f}s; direction counts={counts_by_dir}; "
        f"expected down {down_hit}/6, up {up_hit}/5, ambiguous {amb_hit}/5"
    )


def t_e2e_direction_mix():
    """The direction column must actually contain up/down/ambiguous labels."""
    from dosedirko.api import DoseDirKO
    counts = make_counts(seed=7)
    genes = [f"G{i}" for i in range(counts.shape[1])]
    df = DoseDirKO(random_state=0).run(counts, genes, ko_gene="G3", alpha=0.8)
    dirs = set(df["direction"].unique().tolist())
    assert dirs == {"up", "down", "ambiguous"}, f"direction labels = {sorted(dirs)}"
    return f"all three labels present: {sorted(dirs)}"


section("3. end-to-end DoseDirKO")
check("e2e_dosedirko_run_shape", t_e2e)
check("e2e_direction_labels_up_down_ambiguous", t_e2e_direction_mix)


# --------------------------------------------------------------------------
# 4. scanpy stack
# --------------------------------------------------------------------------
def t_scanpy():
    import anndata as ad
    import pandas as pd
    import scanpy as sc

    counts = make_counts()
    genes = [f"G{i}" for i in range(counts.shape[1])]
    adata = ad.AnnData(X=counts, var=pd.DataFrame(index=pd.Index(genes)))
    sc.pp.normalize_total(adata, target_sum=1e4)
    sc.pp.log1p(adata)
    sc.pp.pca(adata, n_comps=5)
    assert adata.obsm["X_pca"].shape == (60, 5), adata.obsm["X_pca"].shape
    sc.pp.neighbors(adata, n_neighbors=5)
    sc.tl.leiden(adata, flavor="igraph", n_iterations=2, directed=False, random_state=0)
    assert "leiden" in adata.obs, list(adata.obs.columns)
    return (
        f"X_pca={adata.obsm['X_pca'].shape}; leiden labels="
        f"{adata.obs['leiden'].nunique()} clusters"
    )


section("4. scanpy stack")
check("scanpy_normalize_log1p_pca_leiden", t_scanpy)


# --------------------------------------------------------------------------
# 5. io.read_10x_mtx (genes x cells input, transposed internally)
# --------------------------------------------------------------------------
def ensure_mtx():
    """Create a synthetic 10x MTX sample dir (genes x cells layout)."""
    from scipy import sparse
    from scipy.io import mmwrite

    base = DEPLOY / "mtx_synth" / "sample1"
    if (base / "matrix.mtx").exists():
        return base
    base.mkdir(parents=True, exist_ok=True)
    counts = make_counts()                      # cells x genes
    genes = [f"G{i}" for i in range(counts.shape[1])]
    barcodes = [f"BC{i:04d}" for i in range(counts.shape[0])]
    mtx = sparse.csr_matrix(counts.T)           # genes x cells  (10x layout)
    mmwrite(str(base / "matrix.mtx"), mtx)
    (base / "features.tsv").write_text(
        "\n".join(f"ENSG{i:08d}\t{g}" for i, g in enumerate(genes)) + "\n"
    )
    (base / "barcodes.tsv").write_text("\n".join(barcodes) + "\n")
    return base


def t_read_10x():
    from dosedirko.io import read_10x_mtx

    base = ensure_mtx()
    counts = make_counts()
    genes = [f"G{i}" for i in range(counts.shape[1])]
    barcodes = [f"BC{i:04d}" for i in range(counts.shape[0])]

    X, gnames, bcs = read_10x_mtx(str(base.parent))
    assert X.shape == (60, 24), X.shape
    assert gnames == genes, gnames[:5]
    assert bcs == barcodes, bcs[:3]
    assert np.allclose(np.asarray(X.todense()), counts)
    return f"read_10x_mtx -> X{X.shape} (cells x genes) from genes x cells mtx"


section("5. io.read_10x_mtx")
check("read_10x_mtx_transpose", t_read_10x)


# --------------------------------------------------------------------------
# 6. bonus: uvicorn service, /health + /perturb
# --------------------------------------------------------------------------
def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


def t_service():
    import urllib.request

    ensure_mtx()
    port = free_port()
    env = dict(os.environ)
    env["PYTHONPATH"] = SVC + ":" + APP
    env["MTX_DIR"] = str(DEPLOY / "mtx_synth")
    env["VCACHE_DIR"] = str(DEPLOY / "cache")   # keep app/main.py off /data
    env["VC_USE_SAMPLE"] = "0"
    env["VC_N_RUNS"] = "5"
    env["VC_N_SUBSAMPLE"] = "5"
    # the container has http_proxy set -> local requests must bypass it
    env["no_proxy"] = "127.0.0.1,localhost"
    env["NO_PROXY"] = "127.0.0.1,localhost"
    Path(env["VCACHE_DIR"]).mkdir(parents=True, exist_ok=True)

    # proxy-free opener
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))

    logf = open(DEPLOY / "uvicorn.log", "w")
    proc = subprocess.Popen(
        [
            f"{PY[:-len('/python')]}/uvicorn", "app.main:app",
            "--host", "127.0.0.1", "--port", str(port), "--log-level", "info",
        ],
        env=env, cwd=SVC, stdout=logf, stderr=subprocess.STDOUT, text=True,
    )
    base = f"http://127.0.0.1:{port}"
    try:
        health = None
        last_err = None
        for _ in range(60):
            if proc.poll() is not None:
                logf.flush()
                raise RuntimeError(
                    "uvicorn died early:\n" + (DEPLOY / "uvicorn.log").read_text()
                )
            try:
                with opener.open(base + "/health", timeout=5) as r:
                    if r.status == 200:
                        health = json.loads(r.read().decode())
                        break
            except Exception as exc:  # noqa: BLE001
                last_err = exc
                time.sleep(0.5)
        assert health is not None, f"/health not ready (last error: {last_err})"
        assert health.get("status") == "ok", health
        print(f"/health -> 200 {health}", flush=True)

        payload = json.dumps({"gene": "G3", "alpha": 0.8, "context": "verify"}).encode()
        req = urllib.request.Request(
            base + "/perturb", data=payload,
            headers={"Content-Type": "application/json"}, method="POST",
        )
        with opener.open(req, timeout=900) as r:
            assert r.status == 200, r.status
            body = json.loads(r.read().decode())
        results = body["results"]
        assert len(results) > 0, "no results returned"
        scores = [x["effect_score"] for x in results]
        assert scores == sorted(scores, reverse=True), "results not sorted by effect_score"
        assert all(x["delta_sign"] in ("up", "down") for x in results), "bad delta_sign"
        assert 0.0 <= results[0]["p_up"] <= 1.0
        assert body["input_gene"] == "G3"
        print(f"/perturb -> 200, {len(results)} results, top3={results[:3]}", flush=True)
        return (
            f"/health 200 ok; /perturb 200 with {len(results)} sorted results "
            f"(top effect={scores[0]:.4f})"
        )
    finally:
        proc.send_signal(signal.SIGINT)
        try:
            proc.wait(timeout=15)
        except subprocess.TimeoutExpired:
            proc.kill()
        logf.close()


section("6. bonus: uvicorn service")
check("service_health_and_perturb", t_service)


# --------------------------------------------------------------------------
# summary
# --------------------------------------------------------------------------
section("SUMMARY")
print(f"passed={len(PASSED)} failed={len(FAILED)}", flush=True)
for n in PASSED:
    print(f"  PASS  {n}")
for n, e in FAILED:
    print(f"  FAIL  {n} -> {e}")
out = {"passed": PASSED, "failed": [{"name": n, "error": e} for n, e in FAILED]}
(DEPLOY / "verify_result.json").write_text(json.dumps(out, indent=2))
sys.exit(1 if FAILED else 0)
