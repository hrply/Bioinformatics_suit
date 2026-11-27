#!/usr/bin/env bash
# scGPA (gene-perturb-agent) deployment into container `rbio`.
# Uses a DEDICATED pixi workspace at /opt/scGPA -- never touches /opt/scverse.
set -euo pipefail

DEPLOY_DIR=/tmp/deploy/scgpa
WORKSPACE=/opt/scGPA
PIXI_BIN=/usr/local/bin/pixi
PY="$WORKSPACE/.pixi/envs/default/bin/python"
REPO_URL="https://codeload.github.com/tangaode/gene-perturb-agent/tar.gz/refs/heads/main"
TARBALL="$DEPLOY_DIR/gene-perturb-agent-main.tar.gz"

mkdir -p "$DEPLOY_DIR" "$WORKSPACE"

echo "=============================================================="
echo "[$(date -Is)] STEP 1: pixi binary"
echo "=============================================================="
"$PIXI_BIN" --version
if [ ! -x "$PIXI_BIN" ]; then
  echo "FATAL: $PIXI_BIN missing"; exit 1
fi

echo "=============================================================="
echo "[$(date -Is)] STEP 2: write pixi manifest + install default env"
echo "=============================================================="
cp "$DEPLOY_DIR/pixi.toml" "$WORKSPACE/pixi.toml"
cat "$WORKSPACE/pixi.toml"

cd "$WORKSPACE"
# Only the `default` environment exists in the manifest, so this creates
# exactly one env: /opt/scGPA/.pixi/envs/default  (scverse is NOT touched).
"$PIXI_BIN" install --environment default

echo "=============================================================="
echo "[$(date -Is)] STEP 2b: installed package versions"
echo "=============================================================="
"$PY" - <<'PYVER'
import importlib.metadata as md
for p in ["numpy","scipy","pandas","scikit-learn","tensorly","umap-learn","matplotlib",
          "anndata","scanpy","harmonypy","python-igraph","leidenalg","fastapi",
          "uvicorn","pydantic","requests","requests-cache"]:
    try:
        print(f"  {p}=={md.version(p)}")
    except Exception as e:
        print(f"  {p}: MISSING ({e})")
import sys
print("  python", sys.version.split()[0], sys.executable)
PYVER

echo "=============================================================="
echo "[$(date -Is)] STEP 3: fetch gene-perturb-agent source"
echo "=============================================================="
rm -rf "$DEPLOY_DIR/src" "$DEPLOY_DIR/gene-perturb-agent-main"
curl -fsSL --retry 3 --retry-delay 3 -o "$TARBALL" "$REPO_URL"
ls -l "$TARBALL"
tar -xzf "$TARBALL" -C "$DEPLOY_DIR"
SRC="$DEPLOY_DIR/gene-perturb-agent-main"
test -d "$SRC/backend/virtualcell_service"

# Copy the service (dosedirko lives under app/) into the independent workspace.
mkdir -p "$WORKSPACE/repo/backend"
rm -rf "$WORKSPACE/repo/backend/virtualcell_service"
cp -a "$SRC/backend/virtualcell_service" "$WORKSPACE/repo/backend/virtualcell_service"
echo "--- deployed tree (depth 3):"
find "$WORKSPACE/repo/backend/virtualcell_service" -maxdepth 3 | head -60

echo "=============================================================="
echo "[$(date -Is)] STEP 4: quick import smoke test"
echo "=============================================================="
PYTHONPATH="$WORKSPACE/repo/backend/virtualcell_service/app" "$PY" -c "
import numpy, anndata, scanpy
print('numpy', numpy.__version__, '| anndata', anndata.__version__, '| scanpy', scanpy.__version__)
"

echo "[$(date -Is)] INSTALL COMPLETE"
