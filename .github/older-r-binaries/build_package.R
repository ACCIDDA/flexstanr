# Builds flexstanr for the R version that runs this script and places the build in a
# CRAN-style repository folder.
#
# Usage: Rscript build_package.R <work folder> <checkout of the Pages branch>, run from the
# package folder.
#
# The first call in a job also gets the source package; later calls reuse it. PACKAGE_SOURCE
# says where it comes from:
#   checkout  built from the checked-out code (a run started by hand)
#   cran      TARGET_VERSION, downloaded from CRAN
#   repo      TARGET_VERSION, copied from the repository on the Pages branch
#
# Everything is written under the work folder:
#   src/              the source package
#   lib-<R version>/  the packages the build needs, as prebuilt packages from the snapshot
#   repo/             the repository: src/contrib, and this platform's folder for this R
#
# For the steps that follow, it sets PKG_VERSION, CONTRIB_SUB (the platform folder, for
# example bin/windows/contrib/4.4) and LOCAL_REPO (the repository as a file:// address).

args <- commandArgs(trailingOnly = TRUE)
snapshot <- Sys.getenv("SNAPSHOT")
from <- Sys.getenv("PACKAGE_SOURCE", "checkout")
target <- Sys.getenv("TARGET_VERSION")
stopifnot(
  length(args) == 2L, nzchar(snapshot), file.exists("DESCRIPTION"),
  from %in% c("checkout", "cran", "repo")
)

pkg <- "flexstanr"
cran <- "https://cloud.r-project.org"
dir.create(args[1], recursive = TRUE, showWarnings = FALSE)
work <- normalizePath(args[1], winslash = "/")
pages <- normalizePath(args[2], winslash = "/")
pkg_dir <- normalizePath(".", winslash = "/")
r_minor <- sub("[.][0-9]+$", "", as.character(getRversion()))

r_cmd <- function(args, dir) {
  owd <- setwd(dir)
  on.exit(setwd(owd))
  status <- system2(file.path(R.home("bin"), "R"), c("CMD", args))
  if (status != 0L) stop("R CMD ", paste(args, collapse = " "), " failed", call. = FALSE)
}

# Each R version gets its own library, filled with prebuilt packages from the snapshot.
lib <- file.path(work, paste0("lib-", r_minor))
dir.create(lib, showWarnings = FALSE)
.libPaths(c(lib, .libPaths()))
Sys.setenv(R_LIBS = lib)
ensure <- function(pkgs) {
  missing <- setdiff(pkgs, rownames(installed.packages(lib.loc = lib)))
  if (length(missing)) install.packages(missing, lib = lib, repos = snapshot, type = "binary")
  stopifnot(all(pkgs %in% rownames(installed.packages(lib.loc = lib))))
}

# The packages a DESCRIPTION file says the package needs at install time.
hard_deps <- function(desc_file) {
  desc <- read.dcf(desc_file)
  fields <- intersect(c("Depends", "Imports", "LinkingTo"), colnames(desc))
  deps <- trimws(unlist(strsplit(desc[1, fields], ",")))
  deps <- unique(sub("[[:space:]]*[(].*$", "", deps))
  setdiff(deps, c("R", rownames(installed.packages(priority = "base"))))
}

src_dir <- file.path(work, "src")
dir.create(src_dir, showWarnings = FALSE)
find_tarball <- function() {
  list.files(src_dir, pattern = sprintf("^%s_.*[.]tar[.]gz$", pkg), full.names = TRUE)
}
if (length(find_tarball()) == 0L) {
  if (from == "checkout") {
    # roxygen2 for man/ (untracked), knitr and rmarkdown for the vignettes.
    ensure(c(hard_deps("DESCRIPTION"), "roxygen2", "knitr", "rmarkdown"))
    roxygen2::roxygenise()
    r_cmd(c("build", shQuote(pkg_dir)), src_dir)
  } else if (from == "cran") {
    utils::download.packages(pkg, destdir = src_dir, repos = cran, type = "source")
  } else {
    published <- file.path(pages, "repo", "src", "contrib", sprintf("%s_%s.tar.gz", pkg, target))
    stopifnot(file.copy(published, src_dir))
  }
}
tarball <- find_tarball()
stopifnot(length(tarball) == 1L)

utils::untar(tarball, files = paste0(pkg, "/DESCRIPTION"), exdir = tempdir())
desc_file <- file.path(tempdir(), pkg, "DESCRIPTION")
version <- unname(read.dcf(desc_file, fields = "Version")[1, 1])
if (from != "checkout") stopifnot(identical(version, target))
ensure(hard_deps(desc_file))

build_dir <- file.path(work, paste0("build-", r_minor))
dir.create(file.path(build_dir, "stage"), recursive = TRUE)
r_cmd(
  c("INSTALL", "--build", "--library=stage", file.path("..", "src", basename(tarball))),
  build_dir
)
built <- list.files(
  build_dir, pattern = sprintf("^%s_.*[.](zip|tgz)$", pkg), full.names = TRUE
)
stopifnot(length(built) == 1L)

# contrib.url() gives the folder R looks in for this platform and R version.
repo <- file.path(work, "repo")
contrib_sub <- sub("^REPO/", "", contrib.url("REPO", type = .Platform$pkgType))
bin_dir <- file.path(repo, contrib_sub)
dir.create(bin_dir, recursive = TRUE)
file.copy(built, bin_dir)
type <- if (.Platform$OS.type == "windows") "win.binary" else "mac.binary"
stopifnot(tools::write_PACKAGES(bin_dir, type = type) == 1L)
# The publish step polls for this marker to know when the Pages site serves this build.
writeLines(Sys.getenv("BUILD_ID"), file.path(bin_dir, "BUILD"))

src_contrib <- file.path(repo, "src", "contrib")
if (!dir.exists(src_contrib)) {
  dir.create(src_contrib, recursive = TRUE)
  file.copy(tarball, src_contrib)
  stopifnot(tools::write_PACKAGES(src_contrib, type = "source") == 1L)
}

cat(
  paste0("PKG_VERSION=", version),
  paste0("CONTRIB_SUB=", contrib_sub),
  paste0("LOCAL_REPO=file:///", sub("^/", "", repo)),
  file = Sys.getenv("GITHUB_ENV"), sep = "\n", append = TRUE
)
cat("Built", basename(built), "for", contrib_sub, "\n")
print(list.files(repo, recursive = TRUE))
