#!/usr/bin/env python
"""Build a tiny loom expression matrix + a GMT signature for the pySCENIC
functional test (grn + aucell)."""
import os
import numpy as np
import pandas as pd
import loompy

WORK = "/tmp/deploy/py/verify_pyscenic"
os.makedirs(WORK, exist_ok=True)

rng = np.random.default_rng(7)
n_cells, n_genes = 300, 60
genes = [f"GENE{i:03d}" for i in range(n_genes)]
cells = [f"cell{i:04d}" for i in range(n_cells)]

# 3 latent programs so the GRN has something to find
programs = rng.normal(size=(n_cells, 3))
loadings = rng.normal(size=(3, n_genes))
counts = rng.poisson(1.5, size=(n_cells, n_genes)).astype(np.float32)
counts += (np.exp(programs @ loadings * 0.6) * 4).astype(np.float32)

loom_path = os.path.join(WORK, "expr.loom")
if os.path.exists(loom_path):
    os.remove(loom_path)
# loom convention: rows = genes, cols = cells
loompy.create(
    loom_path,
    counts.T.astype(np.float32),
    row_attrs={"Gene": np.array(genes, dtype=object)},
    col_attrs={"CellID": np.array(cells, dtype=object)},
)
print("wrote", loom_path, os.path.getsize(loom_path), "bytes")

# GMT: a couple of signatures over 10 genes each
sig = os.path.join(WORK, "signatures.gmt")
with open(sig, "w") as fh:
    fh.write("SIG_A\tfirst signature\t" + "\t".join(genes[:10]) + "\n")
    fh.write("SIG_B\tsecond signature\t" + "\t".join(genes[20:30]) + "\n")
print("wrote", sig)

# TF list for `pyscenic grn` (one gene symbol per line)
tf_list = os.path.join(WORK, "tfs.txt")
with open(tf_list, "w") as fh:
    fh.write("\n".join(genes[:25]) + "\n")
print("wrote", tf_list)
print("genes:", n_genes, "cells:", n_cells)
