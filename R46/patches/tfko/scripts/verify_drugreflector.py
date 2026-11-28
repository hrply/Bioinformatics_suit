#!/usr/bin/env python
"""Task 3 verify: DrugReflector 1.0.1 end-to-end with the 3 real checkpoints."""
import os
import subprocess

import numpy as np
import pandas as pd
import torch

CKPT_DIR = "/opt/drugreflector/checkpoints"
CKPTS = [os.path.join(CKPT_DIR, f"model_fold_{i}.pt") for i in range(3)]
WORK = "/tmp/deploy/py/verify_drugreflector"
os.makedirs(WORK, exist_ok=True)
os.chdir(WORK)

print("=" * 70)
print("DrugReflector end-to-end verification")
print("=" * 70)

import drugreflector as dr

try:
    from importlib.metadata import version as _v
    print("drugreflector version :", _v("drugreflector"))
except Exception as exc:                                    # pragma: no cover
    print("drugreflector version : <unknown>", exc)
print("drugreflector location:", os.path.dirname(dr.__file__))
print("torch                  :", torch.__version__, "| cuda:", torch.cuda.is_available())

for p in CKPTS:
    assert os.path.exists(p), f"missing checkpoint {p}"
    print(f"checkpoint  : {p}  ({os.path.getsize(p):,} bytes)")

# ---------------------------------------------------------------- checkpoint dims
print("\n--- torch.load(weights_only=True) on every checkpoint ---")
dims = []
for i, p in enumerate(CKPTS):
    ck = torch.load(p, map_location="cpu", weights_only=True)
    in_names = list(ck["dimensions"]["input_names"])
    out_names = list(ck["dimensions"]["output_names"])
    dims.append((len(in_names), len(out_names)))
    print(f"  fold {i}: keys={sorted(ck.keys())}")
    print(f"           input_size={ck['dimensions']['input_size']} "
          f"output_size={ck['dimensions']['output_size']} "
          f"| landmarks={len(in_names)} compounds={len(out_names)}")
    assert len(in_names) == 978, f"fold {i}: expected 978 landmark genes"
    assert len(out_names) == 9597, f"fold {i}: expected 9597 compounds"
print("  -> all 3 checkpoints load with weights_only=True  OK")

ck0 = torch.load(CKPTS[0], map_location="cpu", weights_only=True)
landmarks = list(ck0["dimensions"]["input_names"])
n_compounds = len(ck0["dimensions"]["output_names"])

# ---------------------------------------------------------------- synthetic signature
rng = np.random.default_rng(0)
values = rng.normal(0, 0.3, size=len(landmarks))
values[:40] = rng.uniform(1.5, 4.0, size=40)        # "up" signature
values[40:70] = rng.uniform(-4.0, -1.5, size=30)    # "down" signature
vscore = pd.Series(values, index=landmarks, name="synthetic:control->drug")

# ---------------------------------------------------------------- load ensemble
print("\n--- loading 3-checkpoint ensemble ---")
model = dr.DrugReflector(checkpoint_paths=CKPTS)
print("n loaded models :", len(model.model.loaded_models))
print("n compounds     :", model.n_compounds)
assert len(model.model.loaded_models) == 3, "not all 3 checkpoints were loaded"

# ---------------------------------------------------------------- predict
print("\n--- predict() on the synthetic signature ---")
preds = model.predict(vscore)
print("predictions type   :", type(preds))
print("predictions shape  :", preds.shape)
print("predictions columns:", [c for c in preds.columns][:6], "...")
name = vscore.name
rank_col = ("rank", name)
logit_col = ("logit", name)
prob_col = ("prob", name)
assert rank_col in preds.columns, f"missing column {rank_col}"
print("\n--- top 15 compounds by rank ---")
top = preds[rank_col].nsmallest(15).to_frame("rank")
top["logit"] = preds[logit_col].reindex(top.index)
top["prob"] = preds[prob_col].reindex(top.index)
print(top.to_string())
print("\n--- bottom 3 by rank ---")
print(preds[rank_col].nlargest(3).to_frame("rank").to_string())

assert len(preds) == n_compounds, "unexpected number of ranked compounds"
# NOTE: EnsembleModel._add_ranks_layer uses `stats.rankdata(-scores, axis=1) - 1`,
# i.e. ranks are 0-based (0 = best). scipy's rankdata assigns the *average*
# rank to tied scores, so the column is a permutation of 0..n-1 except for
# ties (which duplicate one rank).
assert preds[rank_col].min() == 0, f"expected 0-based rank, got min={preds[rank_col].min()}"
assert preds[rank_col].max() == n_compounds - 1
assert preds[prob_col].sum() > 0, "probabilities are all zero"
assert np.isfinite(preds[logit_col].to_numpy()).all(), "non-finite logits"
print(f"\nprob sum = {preds[prob_col].sum():.6f} (softmax over {n_compounds} compounds)")

# ranks must be consistent with the logit ordering (higher logit -> lower rank)
order = preds[logit_col].sort_values(ascending=False).index
assert preds[rank_col].reindex(order).is_monotonic_increasing, \
    "rank column is not consistent with the logit ordering"
n_tied = n_compounds - preds[rank_col].nunique()
print(f"rank column spans 0..{n_compounds-1}, "
      f"{n_tied} tied pair(s) (scipy rankdata averages ties)  OK")

# ---------------------------------------------------------------- get_top_compounds
print("\n--- get_top_compounds() ---")
tops = model.get_top_compounds(vscore, n_top=10)
for k, df in tops.items():
    print(f"[{k}] top 5:", df.head(5)["compound"].tolist())

# ---------------------------------------------------------------- determinism
preds2 = model.predict(vscore)
same = np.allclose(preds[logit_col].to_numpy(), preds2[logit_col].to_numpy())
print(f"\ndeterminism (same input twice -> same logits): {same}")
assert same

# ---------------------------------------------------------------- multi-signature + AnnData input
print("\n--- multi-transition DataFrame input ---")
df = pd.DataFrame(
    [values, values * 0.5 + 0.2, -values],
    index=["sig_A", "sig_B", "sig_C"],
    columns=landmarks,
)
preds_multi = model.predict(df)
print("multi shape:", preds_multi.shape, "| columns:", [c[0] for c in preds_multi.columns])
assert preds_multi.shape[0] == n_compounds

from anndata import AnnData

adata = AnnData(X=df.to_numpy(), var=pd.DataFrame(index=df.columns),
                obs=pd.DataFrame(index=df.index))
preds_adata = model.predict(adata)
print("anndata input shape:", preds_adata.shape)
assert preds_adata.shape[0] == n_compounds

# ---------------------------------------------------------------- CLI entry point
print("\n--- CLI entry point ---")
h5 = os.path.join(WORK, "signature.h5ad")
adata.write_h5ad(h5)
out = os.path.join(WORK, "predictions.csv")
r = subprocess.run(
    ["/opt/scverse/.pixi/envs/default/bin/drugreflector", h5,
     "--model1", CKPTS[0], "--model2", CKPTS[1], "--model3", CKPTS[2],
     "--output", out, "--n-top", "20"],
    capture_output=True, text=True, cwd=WORK,
)
print("CLI stdout tail:", r.stdout.strip().splitlines()[-2:])
if r.returncode != 0:
    print("CLI stderr:", r.stderr[-2000:])
assert r.returncode == 0, f"CLI failed rc={r.returncode}"
assert os.path.exists(out) and os.path.getsize(out) > 0, "CLI produced no output"
cli_df = pd.read_csv(out, index_col=0)
print("CLI output rows:", cli_df.shape[0], "| cols:", cli_df.shape[1])
print(cli_df.iloc[:5, :4].to_string())

print("\n" + "=" * 70)
print("DRUGREFLECTOR VERIFY: OK")
print("=" * 70)
