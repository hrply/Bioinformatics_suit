#!/usr/bin/env bash
# =============================================================================
# Deploy pySCENIC (patched), GenKI and DrugReflector into the pixi "default"
# environment of the container `rbio_r46_test` (image rbio_r46:latest).
#
#   container : rbio_r46_test  (rbio_r46:latest, Ubuntu 24.04, root, py 3.12)
#   target    : /opt/scverse/.pixi/envs/default  (python 3.12.16, pip 26.2.2)
#
# Constraints honoured here:
#   * no `docker build`, container is never removed, host FS untouched
#   * github.com / raw.githubusercontent.com are BLOCKED -> the DrugReflector
#     source is pulled from codeload.github.com as a tarball (no git clone,
#     no `pip install git+...`)
#   * zenodo.org throttles a single TCP connection to ~64 KB/s, therefore the
#     3 x 91,355,041 B checkpoints are fetched as parallel HTTP byte ranges
#   * pip cache must not be /custom/.cache/pip (not writable)
#
# The script is IDEMPOTENT: every step detects "already done" and skips it.
#
# Usage (inside the container):  bash /tmp/deploy/py/install.sh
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

export PIP_CACHE_DIR=$WORK/pipcache          # /custom/.cache/pip is read-only
export PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple
export PIP_DISABLE_PIP_VERSION_CHECK=1
export PYTHONUNBUFFERED=1

mkdir -p "$WORK" "$SRC" "$CKPT" "$PIP_CACHE_DIR"
# keep a transcript of every install run
exec > >(tee -a "$WORK/install.log") 2>&1

log() { echo; echo "=============== $* ==============="; }
rc_all=0

# =============================================================================
# TASK 1 - pySCENIC 0.12.1: patch numpy>=2 incompatible aliases
#   np.object / np.float were removed in numpy 1.24 -> AttributeError
#   np.msort was removed in numpy 2.0  -> AttributeError at runtime
# =============================================================================
log "TASK 1: patch pySCENIC for numpy 2"
"$PIP" show pyscenic >/dev/null 2>&1 || {
  echo "pyscenic missing - installing pyscenic==0.12.1"
  "$PIP" install --no-input "pyscenic==0.12.1" || exit 1
}
echo "--- before ---"
grep -rnE "np\.(object|bool|float|int|msort)\b" "$SITE/pyscenic" || echo "(clean)"
sed -i 's/np\.object\b/object/g; s/np\.float\b/float/g' \
  "$SITE/pyscenic/transform.py" \
  "$SITE/pyscenic/diptest.py" \
  "$SITE/pyscenic/rss.py"
sed -i 's/np\.msort\b/np.sort/g' \
  "$SITE/pyscenic/diptest.py" \
  "$SITE/pyscenic/binarization.py"
echo "--- after ---"
grep -rnE "np\.(object|bool|float|int|msort)\b" "$SITE/pyscenic" || echo "(clean)"
"$PY" -c "import pyscenic.cli.pyscenic; print('import pyscenic.cli.pyscenic OK')" || rc_all=1
"$ENV/bin/pyscenic" --help >/dev/null 2>&1 && echo "pyscenic --help OK" || { echo "pyscenic --help FAILED"; rc_all=1; }
"$PIP" show pyscenic | grep -E "^(Name|Version|Location)"

# =============================================================================
# TASK 1b - arboreto 0.1.6 is incompatible with dask >= 2024:
#   create_graph() calls from_delayed([]) for the meta frame when
#   include_meta=False (the default) -> TypeError: Must supply at least one
#   delayed object -> `pyscenic grn` / grnboost2 crashes immediately.
#   Guarding the call is behaviour preserving (all_meta_df is only read in the
#   `if include_meta:` branch).
# =============================================================================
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
  "$PIP" show arboreto | grep -E "^(Name|Version|Location)"
else
  echo "arboreto not installed - skipping (needed by pyscenic grn)"
fi

# =============================================================================
# TASK 2 - GenKI 0.2.3 from PyPI
#   pip must recognise the conda-installed torch 2.14.1, otherwise it would
#   pull ~800 MB of PyPI torch and clobber it.
#   Conflict rule: if resolving GenKI forces a numpy/anndata/scanpy change we
#   do NOT force the install, we report CONFLICT.
# =============================================================================
log "TASK 2: install GenKI"
if "$PIP" show torch >/dev/null 2>&1; then
  echo "pip sees torch -> it will be REUSED:"
  "$PIP" show torch | grep -E "^(Name|Version|Location)"
else
  echo "WARNING: pip cannot see torch, falling back to --no-deps"
fi

GENKI_CONFLICT=0
if ! "$PIP" show GenKI >/dev/null 2>&1; then
  echo "--- dry-run resolution plan ---"
  DRY=$("$PIP" install --dry-run --no-input GenKI 2>&1)
  echo "$DRY" | tail -5
  PLAN=$(echo "$DRY" | grep -i "^Would install" || true)
  echo "plan: $PLAN"
  if echo "$PLAN" | grep -qiE "(numpy|anndata|scanpy)-[0-9]"; then
    echo "CONFLICT: resolving GenKI would change numpy/anndata/scanpy -> abort"
    GENKI_CONFLICT=1
  elif echo "$PLAN" | grep -qiE "(^| )torch-[0-9]"; then
    echo "plan wants a PyPI torch -> installing with --no-deps to protect the conda torch"
    "$PIP" install --no-input --no-deps GenKI torch-geometric tensorboard || {
      echo "tuna mirror failed, retrying against official PyPI"
      "$PIP" install --no-input --no-deps --index-url https://pypi.org/simple \
          GenKI torch-geometric tensorboard || exit 1
    }
  else
    "$PIP" install --no-input GenKI || {
      echo "tuna mirror failed, retrying against official PyPI"
      "$PIP" install --no-input --index-url https://pypi.org/simple GenKI || exit 1
    }
  fi
else
  echo "GenKI already installed - skipping pip install"
fi
if [ "$GENKI_CONFLICT" = "1" ]; then
  echo "GENKI_STATUS=CONFLICT"
else
  echo "GENKI_STATUS=OK"
fi
echo "--- numpy 2 compatibility scan of GenKI ---"
grep -rnE "np\.(object|bool|float|int)\b" "$SITE/GenKI/" || echo "(clean - no patch needed)"
"$PIP" show GenKI | grep -E "^(Name|Version|Location|Requires)"

# =============================================================================
# TASK 3 - DrugReflector 1.0.1 from a codeload tarball (not on PyPI)
#   github.com is blocked -> codeload.github.com is the only route.
# =============================================================================
log "TASK 3: install DrugReflector"
DR_URL=https://codeload.github.com/Cellarity/drugreflector/tar.gz/refs/heads/main
if [ ! -f "$SRC/drugreflector-main/pyproject.toml" ]; then
  echo "downloading $DR_URL"
  # -C - : resume-safe, never restarts/truncates an interrupted transfer
  curl -sSL --retry 5 --retry-delay 3 --connect-timeout 30 --max-time 600 \
       -C - -o "$SRC/drugreflector.tar.gz" "$DR_URL" || exit 1
  rm -rf "$SRC/drugreflector-main"
  tar xzf "$SRC/drugreflector.tar.gz" -C "$SRC" || exit 1
else
  echo "source already extracted - skipping download"
fi
ls -la "$SRC/drugreflector-main" | head -5
if ! "$PIP" show drugreflector >/dev/null 2>&1; then
  "$PIP" install --no-input "$SRC/drugreflector-main" || {
    echo "install failed, retrying with --no-deps (all deps already in default env)"
    "$PIP" install --no-input --no-deps "$SRC/drugreflector-main" || exit 1
  }
else
  echo "drugreflector already installed - skipping pip install"
fi
"$PIP" show drugreflector | grep -E "^(Name|Version|Location|Requires)"

# =============================================================================
# TASK 3b - model checkpoints (3 x 91,355,041 B) from Zenodo
#   Parallel HTTP range requests: zenodo throttles every connection, a single
#   stream needs ~23 min per file.
#
#   IMPORTANT curl detail (verified empirically against zenodo):
#   `-C -` MUST NOT be combined with `-r` on a partially downloaded file:
#   curl's resume offset (the *local* file size) overrides the -r range and it
#   then downloads from that offset to EOF of the whole resource, which
#   silently corrupts the chunk.  Therefore the chunked download uses explicit
#   `-r` ranges plus a per-chunk size check (the resume is done at chunk
#   granularity by recomputing the range from the verified part size), while
#   the whole-file fallback path uses the canonical `curl -C -` resume form.
# =============================================================================
log "TASK 3b: download checkpoints"
BASE="https://zenodo.org/api/records/17437512/files"
CHUNK=$((2*1024*1024))
POOL=${POOL:-32}
EXPECTED_SIZE=91355041

declare -A SIZES
for fold in 0 1 2; do
  sz=$(curl -sIL --max-time 60 "$BASE/model_fold_${fold}.pt/content" \
        | tr -d '\r' | awk 'tolower($1)=="content-length:"{n=$2} END{print n}')
  [ -z "$sz" ] && { echo "cannot get size for fold $fold"; exit 1; }
  SIZES[$fold]=$sz
  echo "fold $fold -> $sz bytes (expected $EXPECTED_SIZE)"
done

JOBS=$WORK/chunk_jobs.txt
: > "$JOBS"
for fold in 0 1 2; do
  total=${SIZES[$fold]}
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
    if [ "$have" -eq "$want" ]; then return 0; fi
    if [ "$have" -gt "$want" ]; then rm -f "$part"; have=0; fi
    start=$((off+have))
    remaining=$((want-have))
    tmp="$part.tmp"
    rm -f "$tmp"
    curl -sS --connect-timeout 30 --max-time 900 --retry 3 --retry-delay 2 \
         -r "${start}-${end}" -o "$tmp" "$url" >/dev/null 2>&1
    got=0; [ -f "$tmp" ] && got=$(stat -c%s "$tmp")
    if [ "$got" -eq "$remaining" ]; then
      cat "$tmp" >> "$part" && rm -f "$tmp" && return 0
    fi
    # keep whatever arrived (it starts at $start) and resume from there
    if [ "$got" -gt 0 ] && [ "$got" -lt "$remaining" ]; then
      cat "$tmp" >> "$part"; rm -f "$tmp"
    else
      rm -f "$tmp"
    fi
    sleep 2
  done
  echo "FAIL fold=$fold chunk=$idx"
  return 1
}
export -f fetch_chunk; export BASE PARTS

# -r: without it xargs still invokes the command once when the job list is
# empty (all checkpoints already present), which would append a bogus "FAIL".
xargs -a "$JOBS" -r -P "$POOL" -n 4 bash -c 'fetch_chunk "$0" "$1" "$2" "$3"' \
  > "$WORK/chunk_results.log" 2>&1
echo "chunk failures: $(grep -c '^FAIL' "$WORK/chunk_results.log" || true)"

rc=0
for fold in 0 1 2; do
  total=${SIZES[$fold]}
  target="$CKPT/model_fold_${fold}.pt"
  if [ ! -f "$target" ] || [ "$(stat -c%s "$target")" != "$total" ]; then
    if [ -d "$PARTS/fold_$fold" ] && [ "$(ls -1 "$PARTS/fold_$fold"/part_* 2>/dev/null | wc -l)" -gt 0 ]; then
      cat "$PARTS/fold_$fold"/part_* > "$target" 2>/dev/null
    fi
  fi
  have=$(stat -c%s "$target" 2>/dev/null || echo 0)
  if [ "$have" != "$total" ]; then
    echo "fold $fold: SIZE MISMATCH have=$have want=$total -> whole-file fallback (curl -C -)"
    rm -f "$target"
    curl -sS -L --connect-timeout 30 --max-time 7200 --retry 10 --retry-delay 5 \
         -C - -o "$target" "$BASE/model_fold_${fold}.pt/content"
    have=$(stat -c%s "$target" 2>/dev/null || echo 0)
  fi
  if [ "$have" = "$total" ]; then
    echo "fold $fold: OK ($have bytes)"
  else
    echo "fold $fold: FAILED (have=$have want=$total)"; rc=1; rc_all=1
  fi
done
ls -la "$CKPT"
sha256sum "$CKPT"/*.pt | tee "$WORK/checkpoints.sha256"

# --- cross-check against the MD5 checksums published by the Zenodo record ---
echo "--- MD5 cross-check against the Zenodo record ---"
"$PY" - > "$WORK/checkpoints.md5" <<'PYEOF'
import json
import sys
import urllib.request

url = "https://zenodo.org/api/records/17437512"
try:
    with urllib.request.urlopen(url, timeout=90) as fh:
        rec = json.load(fh)
except Exception as exc:                                    # pragma: no cover
    print(f"# could not fetch {url}: {exc}", file=sys.stderr)
    raise SystemExit(0)
for f in rec.get("files", []):
    chk = f.get("checksum", "")
    if chk.startswith("md5:"):
        print(f"{chk[4:]}  {f['key']}")
PYEOF
if [ -s "$WORK/checkpoints.md5" ]; then
  ( cd "$CKPT" && md5sum -c "$WORK/checkpoints.md5" ) || { echo "MD5 CHECK FAILED"; rc=1; rc_all=1; }
else
  echo "MD5 list unavailable (zenodo API unreachable) - skipped"
fi
rm -rf "$PARTS"

log "DONE (rc=$rc)"
exit $rc
