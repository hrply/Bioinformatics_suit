#!/usr/bin/env bash
# =============================================================================
# Deploy pySCENIC (patched), GenKI and DrugReflector into the pixi "default"
# environment of the running container `rbio`.
#
#   container : rbio (rbio:latest, Ubuntu 24.04, root, python 3.12)
#   target    : /opt/scverse/.pixi/envs/default  (python 3.12.16, pip 26.2.2)
#
# Constraints honoured here:
#   * no docker build, no container restart, host filesystem untouched
#   * github.com / raw.githubusercontent.com are BLOCKED -> use
#     codeload.github.com tarballs instead of git clone / pip install git+
#   * zenodo.org throttles per TCP connection to ~64 KB/s, so the 3 x 87 MB
#     checkpoints are pulled as parallel HTTP byte ranges and concatenated
#
# Usage (inside the container):   bash /tmp/deploy/py/install.sh
# =============================================================================
set -uo pipefail

ENV=/opt/scverse/.pixi/envs/default
PY=$ENV/bin/python
PIP=$ENV/bin/pip
SITE=$ENV/lib/python3.12/site-packages

WORK=/tmp/deploy/py
SRC=$WORK/src
CKPT=/opt/drugreflector/checkpoints
PARTS=/opt/drugreflector/.parts

# keep a transcript of every install run
mkdir -p "$WORK"
exec > >(tee -a "$WORK/install.log") 2>&1

# pip cache must live somewhere writable (the default /custom/.cache/pip is not)
export PIP_CACHE_DIR=$WORK/pipcache
# tuna mirror first, official PyPI as fallback
export PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple

mkdir -p "$WORK" "$SRC" "$CKPT"

log() { echo; echo "=============== $* ==============="; }

# -----------------------------------------------------------------------------
# TASK 1 - pySCENIC 0.12.1: patch numpy>=2 incompatible aliases
#   np.object / np.float were removed in numpy 1.24 -> AttributeError
# -----------------------------------------------------------------------------
log "TASK 1: patch pySCENIC for numpy 2"
if [ ! -d "$SITE/pyscenic" ]; then
  echo "pyscenic not present in $SITE - install pyscenic==0.12.1 first"
  "$PIP" install --no-input "pyscenic==0.12.1" || exit 1
fi
echo "--- before ---"
grep -rnE "np\.(object|bool|float|int|msort)\b" "$SITE/pyscenic" || echo "(clean)"
sed -i 's/np\.object\b/object/g; s/np\.float\b/float/g' \
  "$SITE/pyscenic/transform.py" \
  "$SITE/pyscenic/diptest.py" \
  "$SITE/pyscenic/rss.py"
# np.msort was removed in numpy 2.0 (it was an alias of np.sort that always
# returns a new array) -> pyscenic/diptest.py and pyscenic/binarization.py
# still call it, which breaks diptst()/binarize() at runtime.
sed -i 's/np\.msort\b/np.sort/g' \
  "$SITE/pyscenic/diptest.py" \
  "$SITE/pyscenic/binarization.py"
echo "--- after ---"
grep -rnE "np\.(object|bool|float|int|msort)\b" "$SITE/pyscenic" || echo "(clean)"
"$PY" -c "import pyscenic.cli.pyscenic; print('import pyscenic.cli.pyscenic OK')"
"$ENV/bin/pyscenic" --help

# -----------------------------------------------------------------------------
# TASK 1b - arboreto 0.1.6 is incompatible with dask >= 2024:
#   create_graph() calls from_delayed([]) for the meta frame when
#   include_meta=False (the default) -> TypeError: Must supply at least one
#   delayed object -> `pyscenic grn` / grnboost2 crashes immediately.
#   Guarding the call is behaviour preserving (all_meta_df is only read in the
#   `if include_meta:` branch).
# -----------------------------------------------------------------------------
log "TASK 1b: patch arboreto for dask >= 2024"
if [ -f "$SITE/arboreto/core.py" ]; then
  "$PY" - "$SITE/arboreto/core.py" <<'PYEOF'
import io, sys
path = sys.argv[1]
OLD = ("    all_links_df = from_delayed(delayed_link_dfs, meta=_GRN_SCHEMA)\n"
       "    all_meta_df = from_delayed(delayed_meta_dfs, meta=_META_SCHEMA)\n")
NEW = ("    all_links_df = from_delayed(delayed_link_dfs, meta=_GRN_SCHEMA)\n"
       "    # dask >= 2024 raises TypeError('Must supply at least one delayed object')\n"
       "    # for an empty list, so only build the meta frame when it has content.\n"
       "    if delayed_meta_dfs:\n"
       "        all_meta_df = from_delayed(delayed_meta_dfs, meta=_META_SCHEMA)\n")
with io.open(path, encoding="utf-8") as fh:
    src = fh.read()
if NEW in src:
    print("arboreto dask patch: already applied")
elif OLD in src:
    with io.open(path, "w", encoding="utf-8") as fh:
        fh.write(src.replace(OLD, NEW, 1))
    print("arboreto dask patch: APPLIED")
else:
    print("arboreto dask patch: pattern not found - skipped")
PYEOF
else
  echo "arboreto not installed - skipping (needed by pyscenic grn)"
fi

# -----------------------------------------------------------------------------
# TASK 2 - GenKI 0.2.3 from PyPI
#   pip must recognise the conda-installed torch 2.14.1, otherwise it would
#   pull ~800 MB of PyPI torch and clobber it.
# -----------------------------------------------------------------------------
log "TASK 2: install GenKI"
"$PIP" show torch >/dev/null 2>&1 && echo "pip sees torch -> it will be REUSED" \
  || echo "WARNING: pip cannot see torch, falling back to --no-deps"
if "$PIP" show torch >/dev/null 2>&1; then
  "$PIP" install --no-input GenKI || {
    echo "tuna mirror failed, retrying against official PyPI"
    "$PIP" install --no-input --index-url https://pypi.org/simple GenKI || exit 1
  }
else
  "$PIP" install --no-input --no-deps GenKI torch-geometric tensorboard || exit 1
fi
echo "--- numpy 2 compatibility scan of GenKI ---"
grep -rnE "np\.(object|bool|float|int)\b" "$SITE/GenKI/" || echo "(clean - no patch needed)"
"$PIP" show GenKI | grep -E "^(Name|Version|Location)"

# -----------------------------------------------------------------------------
# TASK 3 - DrugReflector 1.0.1 from a codeload tarball (not on PyPI)
#   github.com is blocked -> codeload.github.com is the only route.
# -----------------------------------------------------------------------------
log "TASK 3: install DrugReflector"
DR_URL=https://codeload.github.com/Cellarity/drugreflector/tar.gz/refs/heads/main
if [ ! -f "$SRC/drugreflector-main/pyproject.toml" ]; then
  echo "downloading $DR_URL"
  curl -L --retry 5 --retry-delay 3 -o "$SRC/drugreflector.tar.gz" "$DR_URL" || exit 1
  rm -rf "$SRC/drugreflector-main"
  tar xzf "$SRC/drugreflector.tar.gz" -C "$SRC" || exit 1
fi
if ! "$PIP" show drugreflector >/dev/null 2>&1; then
  "$PIP" install --no-input "$SRC/drugreflector-main" || {
    echo "install failed, retrying with --no-deps (all deps already in default env)"
    "$PIP" install --no-input --no-deps "$SRC/drugreflector-main" || exit 1
  }
fi
"$PIP" show drugreflector | grep -E "^(Name|Version|Location|Requires)"

# -----------------------------------------------------------------------------
# TASK 3b - model checkpoints (3 x ~87 MB) from Zenodo
#   Parallel HTTP range requests: zenodo throttles each connection to ~64 KB/s,
#   a single stream would need ~45 min per file.
# -----------------------------------------------------------------------------
log "TASK 3b: download checkpoints"
BASE="https://zenodo.org/api/records/17437512/files"
CHUNK=$((2*1024*1024))
POOL=${POOL:-32}

declare -A SIZES
for fold in 0 1 2; do
  sz=$(curl -sIL --max-time 60 "$BASE/model_fold_${fold}.pt/content" \
        | tr -d '\r' | awk 'tolower($1)=="content-length:"{n=$2} END{print n}')
  [ -z "$sz" ] && { echo "cannot get size for fold $fold"; exit 1; }
  SIZES[$fold]=$sz
  echo "fold $fold -> $sz bytes"
done

JOBS=$WORK/chunk_jobs.txt
: > "$JOBS"
for fold in 0 1 2; do
  total=${SIZES[$fold]}
  # already complete? -> keep it and skip the download (idempotent re-runs)
  existing="$CKPT/model_fold_${fold}.pt"
  if [ -f "$existing" ] && [ "$(stat -c%s "$existing")" = "$total" ]; then
    echo "fold $fold: already present and size-verified, skipping download"
    continue
  fi
  mkdir -p "$PARTS/fold_$fold"
  i=0; off=0
  while [ "$off" -lt "$total" ]; do
    end=$((off+CHUNK-1)); [ "$end" -ge "$total" ] && end=$((total-1))
    printf '%s %s %s %s\n' "$fold" "$i" "$off" "$end" >> "$JOBS"
    i=$((i+1)); off=$((end+1))
  done
done

fetch_chunk() {
  fold=$1; idx=$2; off=$3; end=$4
  url="$BASE/model_fold_${fold}.pt/content"
  part="$PARTS/fold_$fold/part_$(printf '%05d' "$idx")"
  want=$((end-off+1))
  for attempt in 1 2 3 4 5 6 7 8; do
    have=0; [ -f "$part" ] && have=$(stat -c%s "$part")
    [ "$have" -eq "$want" ] && return 0
    # -C - resumes a partially written chunk instead of restarting it
    curl -sS --connect-timeout 30 --max-time 600 --retry 3 --retry-delay 2 \
         -r "${off}-${end}" -C - -o "$part" "$url" >/dev/null 2>&1
    have=0; [ -f "$part" ] && have=$(stat -c%s "$part")
    [ "$have" -eq "$want" ] && return 0
    sleep 2
  done
  echo "FAIL fold=$fold chunk=$idx"
  return 1
}
export -f fetch_chunk; export BASE PARTS

# -r/--no-run-if-empty: without it xargs still invokes the command once when
# the job list is empty (all checkpoints already present), which would append a
# bogus "FAIL" line.
xargs -a "$JOBS" -r -P "$POOL" -n 4 bash -c 'fetch_chunk "$0" "$1" "$2" "$3"' \
  > "$WORK/chunk_results.log" 2>&1
echo "chunk failures: $(grep -c '^FAIL' "$WORK/chunk_results.log" || true)"
rc=0
for fold in 0 1 2; do
  total=${SIZES[$fold]}
  target="$CKPT/model_fold_${fold}.pt"
  if [ ! -f "$target" ] || [ "$(stat -c%s "$target")" != "$total" ]; then
    cat "$PARTS/fold_$fold"/part_* > "$target" 2>/dev/null
  fi
  have=$(stat -c%s "$target" 2>/dev/null || echo 0)
  if [ "$have" = "$total" ]; then
    echo "fold $fold: OK ($have bytes)"
  else
    echo "fold $fold: SIZE MISMATCH have=$have want=$total"; rc=1
  fi
done
ls -la "$CKPT"
sha256sum "$CKPT"/*.pt
rm -rf "$PARTS"

log "DONE (rc=$rc)"
exit $rc
