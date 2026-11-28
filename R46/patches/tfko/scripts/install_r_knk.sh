#!/usr/bin/env bash
# ===========================================================================
# install.sh -- deploy scTenifoldKnk v2.0.0 into an rbio_r46 (R 4.6.2)
#               site-library.  Idempotent: safe to re-run.
#
#   bash install.sh
#
# Env overrides:
#   R_CRAN_MIRROR  CRAN mirror           (default tuna)
#   KNK_REPO       github repo           (default cailab-tamu/scTenifoldKnk)
#   KNK_SHA        pinned commit         (default e003c72d... = tag v.2.0.0)
#   KNK_VERSION    expected pkg version  (default 2.0.0)
#   WORK           scratch dir            (default /tmp/deploy/r_knk)
#   NCPUS          parallel installs     (default 4)
# ===========================================================================
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export R_CRAN_MIRROR="${R_CRAN_MIRROR:-https://mirrors.tuna.tsinghua.edu.cn/CRAN}"
export KNK_REPO="${KNK_REPO:-cailab-tamu/scTenifoldKnk}"
export KNK_SHA="${KNK_SHA:-e003c72d3a153ec07512271c1ae0fbeeadc319ca}"
export KNK_VERSION="${KNK_VERSION:-2.0.0}"
export NCPUS="${NCPUS:-4}"
WORK="${WORK:-/tmp/deploy/r_knk}"

SITE_LIB="$(Rscript -e 'cat(.libPaths()[1])')"
SRC="$WORK/src/scTenifoldKnk"

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }

# --- locate the helper scripts that live next to this file, and stage them in
# --- $WORK so the script works no matter where it is invoked from.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$WORK"
for s in versions.R fetch_source.R conflict_check.R verify_r_knk.R loadtest.sh load_one.R \
         list_dependents.R run_tests.sh; do
  if [ -f "$SCRIPT_DIR/$s" ] && ! cmp -s "$SCRIPT_DIR/$s" "$WORK/$s"; then
    cp -f "$SCRIPT_DIR/$s" "$WORK/$s" || true
  fi
done
chmod +x "$WORK"/*.sh 2>/dev/null || true

log "site-library : $SITE_LIB"
log "work dir     : $WORK"
log "scripts from : $SCRIPT_DIR"
log "CRAN mirror  : $R_CRAN_MIRROR"
log "repo @ sha   : $KNK_REPO @ $KNK_SHA"

# --------------------------------------------------------------- 1. before
log "STEP 1/6  snapshot core package versions -> before_versions.txt"
Rscript "$WORK/versions.R" "$WORK/before_versions.txt" "$WORK/before_inventory.txt"

# ------------------------------------------------------------------ 2. deps
log "STEP 2/6  install CRAN dependencies (scTenifoldNet, enrichR, locfdr)"
Rscript -e '
options(repos = c(CRAN = Sys.getenv("R_CRAN_MIRROR")))
options(Ncpus = as.integer(Sys.getenv("NCPUS", "4")))
need <- c("scTenifoldNet", "enrichR", "locfdr")
todo <- setdiff(need, rownames(installed.packages()))
if (length(todo)) {
  cat("installing:", paste(todo, collapse = ", "), "\n")
  install.packages(todo, dependencies = c("Depends", "Imports", "LinkingTo"))
} else {
  cat("all dependencies already present\n")
}
'
Rscript -e '
for (p in c("scTenifoldNet", "enrichR", "locfdr")) {
  if (!requireNamespace(p, quietly = TRUE)) stop("dependency not usable: ", p)
  cat(sprintf("%-16s %s\n", p, as.character(packageVersion(p))))
}
'

# ---------------------------------------------------------------- 3. source
log "STEP 3/6  fetch package source (skips the 800MB+ upstream inst/ data)"
Rscript "$WORK/fetch_source.R" "$SRC"

log "STEP 3/6  check DESCRIPTION Version == $KNK_VERSION"
V="$(sed -n 's/^Version:[[:space:]]*//p' "$SRC/DESCRIPTION" | tr -d '\r')"
if [ "$V" != "$KNK_VERSION" ]; then
  echo "FATAL: DESCRIPTION Version is '$V', expected '$KNK_VERSION'" >&2
  exit 1
fi
log "DESCRIPTION Version = $V  OK"

# ---------------------------------------------------------------- 4. install
log "STEP 4/6  R CMD INSTALL -> $SITE_LIB"
R CMD INSTALL --library="$SITE_LIB" "$SRC"

# ----------------------------------------------------------------- 5. after
log "STEP 5/6  snapshot core package versions -> after_versions.txt"
Rscript "$WORK/versions.R" "$WORK/after_versions.txt" "$WORK/after_inventory.txt"

log "STEP 5/6  diff before/after core versions"
if diff -u "$WORK/before_versions.txt" "$WORK/after_versions.txt" > "$WORK/versions.diff"; then
  echo "core package versions UNCHANGED  -> $WORK/versions.diff (empty)"
else
  echo "CONFLICT: core package versions changed:" >&2
  cat "$WORK/versions.diff" >&2
  exit 1
fi

log "STEP 5/6  inventory delta (expect additions only)"
diff "$WORK/before_inventory.txt" "$WORK/after_inventory.txt" \
  | grep -E '^[<>]' | sort -k2 > "$WORK/inventory.delta" || true
cat "$WORK/inventory.delta"

# ---------------------------------------------------------------- 6. verify
log "STEP 6/6  conflict check (core packages + new packages + version compare)"
Rscript "$WORK/conflict_check.R" "$WORK/before_versions.txt" 2>&1 | tee "$WORK/conflict_check.log"

log "STEP 6/6  isolated load test of every package depending on the core stack"
bash "$WORK/loadtest.sh" 2>&1 | tee "$WORK/loadtest.log"

log "STEP 6/6  functional verification"
Rscript "$WORK/verify_r_knk.R" 2>&1 | tee "$WORK/verify.log"

log "STEP 6/6  upstream testthat suite (informational gate)"
bash "$WORK/run_tests.sh" 2>&1 | tee "$WORK/tests.log" || \
  echo "NOTE: upstream testthat suite did not pass / was unavailable - see tests.log"

log "DONE -- scTenifoldKnk v$KNK_VERSION installed and verified"
