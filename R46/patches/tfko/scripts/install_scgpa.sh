#!/usr/bin/env bash
# =============================================================================
# scGPA  (gene-perturb-agent / DoseDirKO, BMC Genomics 2026)
# Idempotent deployment script for container `rbio_r46_test`.
#
#   docker cp install.sh rbio_r46_test:/tmp/deploy/scgpa/install.sh
#   docker exec rbio_r46_test bash -lc 'bash /tmp/deploy/scgpa/install.sh'
#
# Notes
#  * Uses a STANDALONE pixi workspace at /opt/scGPA/ .  The production
#    /opt/scverse/.pixi/envs/* (9 envs) are NEVER touched.
#  * Needs anndata 0.12.x / numpy 2.x / pandas 3.x  ->  incompatible with the
#    scverse default env (anndata 0.10.9 / numpy 2.0.1), hence the split.
#  * Nothing is written to /data or /home; all scratch goes to /tmp/deploy/scgpa.
# =============================================================================
set -euo pipefail

WORK=/tmp/deploy/scgpa
OPT=/opt/scGPA
VCS="$OPT/repo/backend/virtualcell_service"
PY="$OPT/.pixi/envs/default/bin/python"
TARBALL_URL="https://codeload.github.com/tangaode/gene-perturb-agent/tar.gz/refs/heads/main"
SRC="$WORK/gene-perturb-agent-main"

log() { echo "[install.sh] $*"; }

mkdir -p "$WORK"
cd "$WORK"

# ---------------------------------------------------------------------------
# 1. standalone pixi workspace  (never touches /opt/scverse)
# ---------------------------------------------------------------------------
log "writing $OPT/pixi.toml"
mkdir -p "$OPT"
cat > "$OPT/pixi.toml" <<'TOML'
[workspace]
name = "scgpa"
channels = ["https://mirrors.tuna.tsinghua.edu.cn/anaconda/cloud/conda-forge"]
platforms = ["linux-64"]
channel-priority = "disabled"
[dependencies]
python = "3.12.*"
pip = "*"
[pypi-dependencies]
numpy = "==2.4.2"
scipy = "==1.17.0"
pandas = "==3.0.0"
scikit-learn = "==1.6.1"
tensorly = "==0.9.0"
umap-learn = "==0.5.9.post2"
matplotlib = "==3.10.6"
anndata = "==0.12.4"
scanpy = "==1.11.4"
harmonypy = "==0.0.10"
python-igraph = "==1.0.0"
leidenalg = "==0.11.0"
fastapi = "==0.128.5"
uvicorn = "==0.40.0"
pydantic = "==2.12.5"
requests = "==2.32.3"
requests-cache = "==1.2.1"
[environments]
default = { features = [] }
TOML

log "pixi install --environment default (workspace: $OPT)"
( cd "$OPT" && pixi install --environment default )
log "pixi env ready: $PY"

# ---------------------------------------------------------------------------
# 2. source checkout  (codeload tarball: github.com may be blocked)
# ---------------------------------------------------------------------------
if [ ! -d "$SRC" ]; then
  log "downloading source tarball"
  curl -fsSL -o "$WORK/gpa.tar.gz" "$TARBALL_URL"
  tar xzf "$WORK/gpa.tar.gz" -C "$WORK"
fi

log "installing backend/virtualcell_service -> $VCS"
mkdir -p "$VCS"
rm -rf "$VCS/app"
cp -r "$SRC/backend/virtualcell_service/app" "$VCS/app"
cp "$SRC/backend/virtualcell_service/requirements.txt" "$VCS/requirements.txt"
cp "$SRC/backend/virtualcell_service/Dockerfile" "$VCS/Dockerfile"

# ---------------------------------------------------------------------------
# 3. verification
# ---------------------------------------------------------------------------
if [ -f "$WORK/verify.py" ]; then
  log "running verify.py -> $WORK/verify.log"
  export PYTHONPATH="$VCS/app"
  export MTX_DIR="$WORK/mtx_synth"
  export VCACHE_DIR="$WORK/cache"      # keep app/main.py off /data
  mkdir -p "$VCACHE_DIR"
  set +e
  "$PY" "$WORK/verify.py" 2>&1 | tee "$WORK/verify.log"
  rc=${PIPESTATUS[0]}
  set -e
  log "verify exit code: $rc"
  exit "$rc"
fi

log "done. python: $PY"
"$PY" -c "import numpy, anndata, scanpy; print('numpy', numpy.__version__, '| anndata', anndata.__version__, '| scanpy', scanpy.__version__)"
