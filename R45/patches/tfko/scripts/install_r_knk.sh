#!/usr/bin/env bash
# =============================================================================
# Deploy scTenifoldKnk v2.0.0 into the rbio container (rbio:latest, Ubuntu 24.04,
# R 4.5.2, root). Self-contained, idempotent, and safe to re-run.
#
#   REF  = e003c72d3a153ec07512271c1ae0fbeeadc319ca   (tag v.2.0.0)
#   CRAN = https://mirrors.tuna.tsinghua.edu.cn/CRAN   (China mirror)
#
# Usage (inside container):  bash /tmp/deploy/r_knk/install.sh
#
# Notes for whoever bakes this into a Dockerfile:
#  * In the rbio network, raw.githubusercontent.com and github.com are BLOCKED.
#    The script therefore tries, in order:
#      1) raw.githubusercontent.com   (fast; usually fine in a Docker build)
#      2) GitHub REST contents API   (works in rbio; but 60 req/hr unauthenticated
#                                    -> can hit rate limits, see fallback)
#      3) codeload.github.com tarball (works in rbio; slow, ~75 MB repo)
#  * Whichever method succeeds, every file is verified against a pinned
#    git blob SHA-1 manifest, so the tarball/raw paths are also integrity-checked.
#  * All R logic lives in generated .R files (not `Rscript -e`) to avoid
#    R's top-level `if/else` parsing quirk.
# =============================================================================
set -euo pipefail

REF="e003c72d3a153ec07512271c1ae0fbeeadc319ca"
REPO="cailab-tamu/scTenifoldKnk"
CRAN="https://mirrors.tuna.tsinghua.edu.cn/CRAN"
WORK="/tmp/deploy/r_knk"
SRC="$WORK/src"
LIB="/usr/local/lib/R/site-library"

mkdir -p "$WORK" "$SRC/R" "$SRC/man"
LOG="$WORK/install.log"
: > "$LOG"
say() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }

FILES=(
  DESCRIPTION NAMESPACE
  R/dRegulation.R R/heatKernel.R R/perturbationMap.R R/plotKO.R
  R/qFilter.R R/restoreSeed.R R/scQC.R R/scTenifoldKnk.R R/strictDirection.R
  man/dRegulation.Rd man/heatKernel.Rd man/hkManifoldAlignment.Rd
  man/knockoutDirection.Rd man/perturbationMap.Rd man/plotKO.Rd
  man/scQC.Rd man/scTenifoldKnk.Rd
)

# Pinned git blob SHA-1 manifest for every file at REF (verified locally).
cat > "$WORK/manifest.sha1" <<'EOF'
404e9ea3b263f0c43789aace9b45a8260e052203  DESCRIPTION
9091c23122f52b75039dc14df2923c4ae5adf7d7  NAMESPACE
1c36a7dc4d32907bb2d333b247634f50af8eb47d  R/dRegulation.R
20a6d5b576b34f951330db68e253c98e5f9954c7  R/heatKernel.R
96203af46664be0715018d4dc63ee2572cbd5175  R/perturbationMap.R
cf555fc878af446276009780a361f9d96484fa64  R/plotKO.R
27164dfbef26f572d2bc37deea80184445ec678b  R/qFilter.R
4c28d274954a3c43854fdebd8f98c4523cac27aa  R/restoreSeed.R
b1dab51ad23fa0e8f7778fb8cd9250da8e00dd83  R/scQC.R
7887084bd510890c34eb38ee8932a84a3c3984a0  R/scTenifoldKnk.R
d46b9a1d87bc2a94967561ceb07ee6bbd79a9360  R/strictDirection.R
6b26ce241e477d399420f89985c8ddf5496b8222  man/dRegulation.Rd
e583bf353558b22f243a7c8a0e5634ffdc5d127d  man/heatKernel.Rd
910efa1bedf37227b5aaaa35d629fd3c8246378a  man/hkManifoldAlignment.Rd
d8256234c1346cbbce8829b9008eda091f41122b  man/knockoutDirection.Rd
b1f8434b40b547c157bf75f424def87b4744d31d  man/perturbationMap.Rd
249621b8eb65e49301b488deb0212a25a08d2e28  man/plotKO.Rd
c22a42467f8826f0f6b2d668ee5eff913276ce88  man/scQC.Rd
ca141097f304cb3fcc10551f3ca07457a104b24d  man/scTenifoldKnk.Rd
EOF

verify_manifest() {  # $1 = dir to check
  python3 - "$1" "$WORK/manifest.sha1" <<'PYEOF'
import hashlib, sys
d, mf = sys.argv[1], sys.argv[2]
bad, n = [], 0
for line in open(mf):
    line = line.strip()
    if not line: continue
    want, path = line.split(None, 1)
    path = path.strip()
    try:
        data = open(f"{d}/{path}", "rb").read()
    except OSError:
        bad.append(f"{path}: MISSING"); continue
    got = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    if got != want: bad.append(f"{path}: sha1 mismatch")
    else: n += 1
if bad:
    print("MANIFEST FAIL:"); [print("  " + b) for b in bad]; sys.exit(1)
print(f"manifest OK: {n} files verified against pinned git blob SHA-1")
PYEOF
}

# --- 0. record pre-install versions of core packages (for conflict detection) --
say "STEP 0: recording pre-install versions of core packages"
cat > "$WORK/_before_versions.R" <<'RCODE'
lib <- "/usr/local/lib/R/site-library"
.libPaths(c(lib, .libPaths()))
ip <- installed.packages()
pk <- c("Matrix", "igraph", "MASS", "Seurat", "cli", "reshape2")
con <- file("/tmp/deploy/r_knk/before_versions.txt", "w")
for (p in pk) cat(p, "=", as.character(ip[p, "Version"]), "\n", file = con)
close(con)
RCODE
Rscript "$WORK/_before_versions.R" 2>&1 | tee -a "$LOG"

# --- 1. CRAN dependencies ------------------------------------------------------
say "STEP 1: installing CRAN dependencies (scTenifoldNet, enrichR) from $CRAN"
cat > "$WORK/_install_deps.R" <<'RCODE'
options(repos = c(CRAN = "https://mirrors.tuna.tsinghua.edu.cn/CRAN"), Ncpus = 4, warn = 1)
lib <- "/usr/local/lib/R/site-library"
.libPaths(c(lib, .libPaths()))
# scTenifoldNet + enrichR are hard Imports of scTenifoldKnk.
# locfdr is a Suggests dep, required only for dr_empiricalNull = TRUE
# (Efron's empirical null instead of the theoretical chi-square null).
pkgs <- c("scTenifoldNet", "enrichR", "locfdr")
ip <- installed.packages(lib.loc = lib)
need <- pkgs[!(pkgs %in% rownames(ip))]
cat("need to install:", if (length(need)) paste(need, collapse = ", ") else "(none)", "\n")
if (length(need)) {
  install.packages(need, lib = lib, dependencies = c("Depends", "Imports", "LinkingTo"))
}
RCODE
Rscript "$WORK/_install_deps.R" 2>&1 | tee -a "$LOG"

# --- 2. fetch source (multi-method with integrity verification) ----------------
say "STEP 2: fetching scTenifoldKnk v2.0.0 source (ref=$REF)"
rm -rf "$SRC"; mkdir -p "$SRC/R" "$SRC/man"

fetch_raw() {
  say "  trying raw.githubusercontent.com ..."
  # fast pre-probe: if the host is unreachable (as in the rbio network), bail
  # out immediately instead of paying the connect timeout once per file.
  curl -fsSL --connect-timeout 8 --max-time 20 -o /dev/null \
    "https://raw.githubusercontent.com/$REPO/$REF/DESCRIPTION" || return 1
  for f in "${FILES[@]}"; do
    mkdir -p "$SRC/$(dirname "$f")"
    curl -fsSL --retry 5 --retry-delay 2 --connect-timeout 10 --max-time 60 \
      -o "$SRC/$f" "https://raw.githubusercontent.com/$REPO/$REF/$f" || return 1
  done
}

fetch_api() {
  say "  trying GitHub REST contents API ..."
  export REPO REF SRC
  python3 - <<'PYEOF' 2>&1 | tee -a "$LOG"
import base64, json, os, sys, time, urllib.request, urllib.error
REPO = os.environ["REPO"]; REF = os.environ["REF"]; BASE = os.environ["SRC"]
FILES = ["DESCRIPTION","NAMESPACE",
 "R/dRegulation.R","R/heatKernel.R","R/perturbationMap.R","R/plotKO.R",
 "R/qFilter.R","R/restoreSeed.R","R/scQC.R","R/scTenifoldKnk.R","R/strictDirection.R",
 "man/dRegulation.Rd","man/heatKernel.Rd","man/hkManifoldAlignment.Rd",
 "man/knockoutDirection.Rd","man/perturbationMap.Rd","man/plotKO.Rd",
 "man/scQC.Rd","man/scTenifoldKnk.Rd"]
def get(url, tries=6):
    """GET with rate-limit awareness: on HTTP 403 + x-ratelimit-reset, wait it out."""
    last = None
    for _ in range(tries):
        try:
            req = urllib.request.Request(url, headers={
                "User-Agent": "curl/8", "Accept": "application/vnd.github+json"})
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            last = e
            if e.code in (403, 429):
                reset = e.headers.get("x-ratelimit-reset") if e.headers else None
                try:
                    wait = int(reset) - int(time.time()) + 5
                except (TypeError, ValueError):
                    wait = 60
                if wait > 0:
                    wait = min(wait, 900)
                    print(f"  API rate limited (HTTP {e.code}); sleeping {wait}s", flush=True)
                    time.sleep(wait)
                    continue
            time.sleep(3)
        except Exception as e:
            last = e; time.sleep(3)
    raise RuntimeError(str(last))
for path in FILES:
    d = json.loads(get(f"https://api.github.com/repos/{REPO}/contents/{path}?ref={REF}"))
    if d.get("encoding") == "base64" and "content" in d:
        raw = base64.b64decode(d["content"])
    else:
        raw = base64.b64decode(json.loads(get(d["url"]))["content"])
    dst = os.path.join(BASE, path)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with open(dst, "wb") as f: f.write(raw)
print("  API fetch complete")
PYEOF
}

fetch_tarball() {
  say "  trying codeload.github.com tarball (slow, large repo) ..."
  # -C - lets --retry RESUME instead of restarting and truncating the file;
  # without it a long transfer can loop forever (observed in the rbio network).
  for attempt in 1 2 3 4 5 6 7 8; do
    curl -fsSL --retry 3 --retry-delay 5 --connect-timeout 20 --max-time 1800 -C - \
      -o "$WORK/knk_src.tar.gz" "https://codeload.github.com/$REPO/tar.gz/$REF" && break
    say "    tarball attempt $attempt incomplete, resuming ..."
  done
  [ -s "$WORK/knk_src.tar.gz" ] || return 1
  rm -rf "$WORK/_untar"; mkdir -p "$WORK/_untar"
  tar -xzf "$WORK/knk_src.tar.gz" -C "$WORK/_untar" || return 1
  local top
  top="$(find "$WORK/_untar" -mindepth 1 -maxdepth 1 -type d | head -1)"
  [ -n "$top" ] || return 1
  for f in "${FILES[@]}"; do
    [ -f "$top/$f" ] || { echo "  tarball missing $f"; return 1; }
    mkdir -p "$SRC/$(dirname "$f")"
    cp "$top/$f" "$SRC/$f"
  done
}

METHOD=""
if fetch_raw && verify_manifest "$SRC" >>"$LOG" 2>&1; then
  METHOD="raw.githubusercontent.com"
elif fetch_api && verify_manifest "$SRC" >>"$LOG" 2>&1; then
  METHOD="GitHub REST contents API"
elif fetch_tarball && verify_manifest "$SRC" >>"$LOG" 2>&1; then
  METHOD="codeload tarball"
else
  say "FATAL: could not fetch scTenifoldKnk source by any method"
  exit 1
fi
say "  source fetched via: $METHOD"
verify_manifest "$SRC" 2>&1 | tee -a "$LOG"

say "STEP 2b: sanity check - DESCRIPTION must report Version: 2.0.0"
grep -E '^Version:' "$SRC/DESCRIPTION" | tee -a "$LOG"
grep -qE '^Version:[[:space:]]*2\.0\.0' "$SRC/DESCRIPTION" || { say "FATAL: wrong version in DESCRIPTION"; exit 1; }

# --- 3. install ----------------------------------------------------------------
say "STEP 3: R CMD INSTALL --library=$LIB $SRC"
R CMD INSTALL --library="$LIB" "$SRC" 2>&1 | tee -a "$LOG"

# --- 4. conflict check ---------------------------------------------------------
say "STEP 4: conflict check (core packages must be unchanged and loadable)"
cat > "$WORK/_conflict_check.R" <<'RCODE'
lib <- "/usr/local/lib/R/site-library"
.libPaths(c(lib, .libPaths()))
CORE <- c("Matrix", "igraph", "MASS", "Seurat", "cli", "reshape2")
ip <- installed.packages()
con <- file("/tmp/deploy/r_knk/after_versions.txt", "w")
for (p in CORE) cat(p, "=", as.character(ip[p, "Version"]), "\n", file = con)
close(con)
for (p in c("scTenifoldKnk", CORE)) {
  ok <- tryCatch({
    suppressWarnings(suppressPackageStartupMessages(loadNamespace(p)))
    TRUE
  }, error = function(e) {
    cat("LOAD FAIL", p, conditionMessage(e), "\n")
    FALSE
  })
  cat(sprintf("  %-16s load: %s\n", p, ok))
  if (!ok) quit(status = 2)
}
suppressPackageStartupMessages(suppressWarnings({
  library(Seurat); library(Matrix); library(igraph)
  library(MASS); library(cli); library(reshape2)
}))
cat("  full library() attach: OK\n")
b <- readLines("/tmp/deploy/r_knk/before_versions.txt")
a <- readLines("/tmp/deploy/r_knk/after_versions.txt")
same <- identical(b, a)
if (same) {
  cat("  versions IDENTICAL: no core package upgraded/downgraded\n")
} else {
  cat("  VERSIONS CHANGED:\n"); print(b); print(a); quit(status = 3)
}
for (p in c("scTenifoldNet", "enrichR", "scTenifoldKnk")) {
  cat(p, "=", as.character(ip[p, "Version"]), "\n")
}
RCODE
Rscript "$WORK/_conflict_check.R" 2>&1 | tee -a "$LOG"

# --- 5. functional verification ------------------------------------------------
say "STEP 5: functional verification"
cat > "$WORK/_verify.R" <<'RCODE'
suppressPackageStartupMessages({library(scTenifoldKnk); library(scTenifoldNet)})
v <- as.character(packageVersion("scTenifoldKnk"))
cat("VERSION:", v, "\n")
stopifnot(v == "2.0.0")
set.seed(1); nCells <- 300; nGenes <- 60
X <- matrix(rnbinom(nGenes * nCells, size = 20, prob = 0.9), nrow = nGenes) +
     matrix(rpois(nGenes * nCells, lambda = 20), nrow = nGenes)
rownames(X) <- paste0("G", seq_len(nGenes)); colnames(X) <- paste0("C", seq_len(nCells))
res <- scTenifoldKnk(X, gKO = "G5", qc_minLibSize = 100, qc_minPCT = 0.05,
                     nc_nComp = 5, nc_nCells = 100, nCores = 2, seed = 1)
dr <- res$diffRegulation
cat("dim:", dim(dr), "\n"); print(head(dr, 4))
stopifnot("direction" %in% colnames(dr), ncol(dr) == 8)
hk <- heatKernel(as.matrix(res$tensorNetworks$WT), t = 10)
cat("heatKernel dim:", dim(hk), "\n")
cat("OK: scTenifoldKnk v2.0.0 verified\n")
RCODE
Rscript "$WORK/_verify.R" 2>&1 | tee -a "$WORK/verify.log"

say "DEPLOY COMPLETE: scTenifoldKnk v2.0.0 installed into $LIB"
