#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# fetch_source.R -- fetch scTenifoldKnk package source at a pinned commit.
#
# Why not the codeload tarball?
#   The upstream repo carries ~827 MB of manuscript/benchmark artefacts under
#   inst/, so https://codeload.github.com/<o>/<r>/tar.gz/<sha> is a 500 MB+
#   download.  Only DESCRIPTION/NAMESPACE/R/man/tests are needed to build the
#   package, so we pull them file-by-file.
#
# Transport order:
#   1. raw.githubusercontent.com/<repo>/<sha>/<path>   (unlimited, no rate cap)
#   2. api.github.com/repos/<repo>/git/blobs/<sha>     (60 req/h fallback)
#
# The git tree API is used once to enumerate files + expected sizes so every
# download can be size-checked (guards against truncated/proxy-mangled bodies).
# ---------------------------------------------------------------------------
suppressPackageStartupMessages(library(jsonlite))

REPO   <- Sys.getenv("KNK_REPO",   "cailab-tamu/scTenifoldKnk")
SHA    <- Sys.getenv("KNK_SHA",    "e003c72d3a153ec07512271c1ae0fbeeadc319ca")
OUTDIR <- commandArgs(trailingOnly = TRUE)[1]
if (is.na(OUTDIR) || !nzchar(OUTDIR)) stop("usage: fetch_source.R <outdir>")

API <- sprintf("https://api.github.com/repos/%s", REPO)
RAW <- sprintf("https://raw.githubusercontent.com/%s/%s", REPO, SHA)

# Files that make up the installable package (matches upstream .Rbuildignore,
# which excludes inst/manuscript, inst/benchmark, MATLAB, PYTHON, README.md,
# plotKO_FAQ* and .github).
WANT_DIRS  <- c("R", "man", "tests")
WANT_FILES <- c("DESCRIPTION", "NAMESPACE", "NEWS.md", ".Rbuildignore")

if (!dir.exists(OUTDIR)) dir.create(OUTDIR, recursive = TRUE, showWarnings = FALSE)

# ---- 1. enumerate tree (1 API call, cached on disk) -----------------------
tree_file <- file.path(dirname(OUTDIR), "tree.json")
if (!file.exists(tree_file) || file.size(tree_file) == 0) {
  message("GET tree ...")
  ok <- system2("curl", c("-fsSL", "--max-time", "90",
                          sprintf("%s/git/trees/%s?recursive=1", API, SHA),
                          "-o", shQuote(tree_file)))
  if (!identical(as.integer(ok), 0L)) stop("could not fetch git tree")
}
tree <- jsonlite::fromJSON(tree_file, simplifyVector = FALSE)$tree
blobs <- Filter(function(e) identical(e$type, "blob"), tree)
sizes <- setNames(vapply(blobs, function(e) as.numeric(e$size), numeric(1)),
                  vapply(blobs, function(e) e$path, character(1)))
shas  <- setNames(vapply(blobs, function(e) e$sha,       character(1)),
                  vapply(blobs, function(e) e$path, character(1)))

targets <- character(0)
for (d in WANT_DIRS) {
  p <- sizes[grepl(paste0("^", d, "/"), names(sizes))]
  targets <- c(targets, names(p))
}
targets <- c(targets, intersect(WANT_FILES, names(sizes)))
message(sprintf("target files: %d", length(targets)))

# ---- 2. download each file ------------------------------------------------
dl_one <- function(path, dest) {
  # (a) raw.githubusercontent.com
  rc <- system2("curl",
                c("-fsSL", "--retry", "3", "--retry-delay", "2", "--max-time", "120",
                  "-C", "-", "-o", shQuote(dest),
                  shQuote(paste0(RAW, "/", path))))
  if (identical(as.integer(rc), 0L) && file.exists(dest) &&
      file.size(dest) == sizes[[path]]) return(TRUE)

  # (b) GitHub blob API (raw media type)
  message("  raw failed/size-mismatch for ", path, " -> trying blob API")
  blob <- shas[[path]]
  rc2 <- system2("curl",
                 c("-fsSL", "--retry", "3", "--max-time", "120",
                   "-H", "Accept: application/vnd.github.raw",
                   "-o", shQuote(dest),
                   shQuote(sprintf("%s/git/blobs/%s", API, blob))))
  if (identical(as.integer(rc2), 0L) && file.exists(dest) &&
      file.size(dest) == sizes[[path]]) return(TRUE)
  return(FALSE)
}

failed <- character(0)
for (p in sort(targets)) {
  dest  <- file.path(OUTDIR, p)
  dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  if (file.exists(dest) && file.size(dest) == sizes[[p]]) {
    message("cached ", p); next
  }
  if (dl_one(p, dest)) {
    message("ok    ", p, " (", file.size(dest), " bytes)")
  } else {
    message("FAIL  ", p); failed <- c(failed, p)
    unlink(dest)
  }
}
if (length(failed)) stop("failed to download: ", paste(failed, collapse = ", "))

cat("\n=== fetched source tree ===\n")
f <- list.files(OUTDIR, recursive = TRUE, all.files = TRUE, no.. = TRUE)
for (p in sort(f)) cat(sprintf("%9d  %s\n", file.size(file.path(OUTDIR, p)), p))
cat("\nTOTAL ", length(f), " files, ",
    format(sum(vapply(f, function(p) file.size(file.path(OUTDIR, p)), numeric(1))), big.mark = ","),
    " bytes\n", sep = "")
