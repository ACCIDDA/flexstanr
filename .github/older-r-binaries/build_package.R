# Builds flexstanr for the R version that runs this script and places the build in a
# CRAN-style repository folder.
#
# Usage: Rscript build_package.R <work folder>, run from the package folder.
#
# The first call in a job also builds the source package; later calls reuse it.
# Everything is written under the work folder:
#   src/              the source package
#   lib-<R version>/  the packages the build needs, as prebuilt packages from the snapshot
#   repo/             the repository: src/contrib, and this platform's folder for this R
#
# For the steps that follow, it sets PKG_VERSION, CONTRIB_SUB (the platform folder, for
# example bin/windows/contrib/4.4) and LOCAL_REPO (the repository as a file:// address).

args <- commandArgs(trailingOnly = TRUE)
snapshot <- Sys.getenv("SNAPSHOT")
stopifnot(length(args) == 1L, nzchar(snapshot), file.exists("DESCRIPTION"))

dir.create(args[1], recursive = TRUE, showWarnings = FALSE)
work <- normalizePath(args[1], winslash = "/")
pkg_dir <- normalizePath(".", winslash = "/")
r_minor <- sub("[.][0-9]+$", "", as.character(getRversion()))

r_cmd <- function(args, dir) {
  owd <- setwd(dir)
  on.exit(setwd(owd))
  status <- system2(file.path(R.home("bin"), "R"), c("CMD", args))
  if (status != 0L) stop("R CMD ", paste(args, collapse = " "), " failed", call. = FALSE)
}

# The packages flexstanr needs at install time.
desc <- read.dcf("DESCRIPTION")
fields <- intersect(c("Depends", "Imports", "LinkingTo"), colnames(desc))
deps <- trimws(unlist(strsplit(desc[1, fields], ",")))
deps <- unique(sub("[[:space:]]*[(].*$", "", deps))
deps <- setdiff(deps, c("R", rownames(installed.packages(priority = "base"))))

src_dir <- file.path(work, "src")
dir.create(src_dir, showWarnings = FALSE)
find_tarball <- function() {
  list.files(src_dir, pattern = "^flexstanr_.*[.]tar[.]gz$", full.names = TRUE)
}
build_source <- length(find_tarball()) == 0L

# Building the source package also needs roxygen2 for man/ (untracked) and knitr and
# rmarkdown for the vignettes. Each R version gets its own library.
need <- c(deps, if (build_source) c("roxygen2", "knitr", "rmarkdown"))
lib <- file.path(work, paste0("lib-", r_minor))
dir.create(lib, showWarnings = FALSE)
install.packages(need, lib = lib, repos = snapshot, type = "binary")
stopifnot(all(need %in% rownames(installed.packages(lib.loc = lib))))
.libPaths(c(lib, .libPaths()))
Sys.setenv(R_LIBS = lib)

if (build_source) {
  roxygen2::roxygenise()
  r_cmd(c("build", shQuote(pkg_dir)), src_dir)
}
tarball <- find_tarball()
stopifnot(length(tarball) == 1L)

build_dir <- file.path(work, paste0("build-", r_minor))
dir.create(file.path(build_dir, "stage"), recursive = TRUE)
r_cmd(
  c("INSTALL", "--build", "--library=stage", file.path("..", "src", basename(tarball))),
  build_dir
)
built <- list.files(build_dir, pattern = "^flexstanr_.*[.](zip|tgz)$", full.names = TRUE)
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

version <- read.dcf("DESCRIPTION", fields = "Version")[1, 1]
cat(
  paste0("PKG_VERSION=", version),
  paste0("CONTRIB_SUB=", contrib_sub),
  paste0("LOCAL_REPO=file:///", sub("^/", "", repo)),
  file = Sys.getenv("GITHUB_ENV"), sep = "\n", append = TRUE
)
cat("Built", basename(built), "for", contrib_sub, "\n")
print(list.files(repo, recursive = TRUE))
