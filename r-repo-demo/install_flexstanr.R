## install_flexstanr.R
## Installs flexstanr from prebuilt packages only (no compiler needed) on Windows or macOS,
## choosing the package source that has a build for this machine's R, then checks that it loads.
## Usage: open a NEW R session and run
##   source("https://accidda.github.io/flexstanr/r-repo-demo/install_flexstanr.R")

PKG <- "flexstanr"
# Our builds, for the R versions that CRAN has stopped building for.
OURS <- Sys.getenv("FLEXSTANR_REPO", "https://accidda.github.io/flexstanr/r-repo-demo")
# Every other package those R versions need, as of one fixed date.
SNAPSHOT <- "https://packagemanager.posit.co/cran/2026-12-03"
CRAN <- "https://cloud.r-project.org"

say <- function(...) cat(..., "\n", sep = "")
fail <- function(kind, ...) {
  say("\nRESULT: ", kind)
  say(...)
  if (interactive()) {
    stop(PKG, " install stopped (", kind, ")", call. = FALSE)
  } else {
    quit(status = 1)
  }
}

read_index <- function(repo, pkg_type) {
  tryCatch(
    utils::available.packages(
      contriburl = utils::contrib.url(repo, pkg_type), type = pkg_type, filters = "duplicates"
    ),
    warning = function(w) structure(conditionMessage(w), class = "index_error"),
    error = function(e) structure(conditionMessage(e), class = "index_error")
  )
}

lists_pkg <- function(index) !inherits(index, "index_error") && PKG %in% rownames(index)

host_reachable <- function(repo) {
  f <- tempfile()
  on.exit(unlink(f))
  url <- paste0(repo, "/src/contrib/PACKAGES.gz")
  isTRUE(tryCatch(
    utils::download.file(url, f, quiet = TRUE, mode = "wb") == 0,
    warning = function(w) FALSE, error = function(e) FALSE
  ))
}

main <- function() {
  rmin <- paste(R.version$major, sub("\\..*", "", R.version$minor), sep = ".")
  os <- if (.Platform$OS.type == "windows") {
    "windows"
  } else if (Sys.info()[["sysname"]] == "Darwin") {
    "macos"
  } else {
    "other"
  }
  ptype <- .Platform$pkgType
  setup <- paste0("R ", rmin, " on ", os, " ", R.version$arch)
  say(PKG, " installer: ", setup, ", package type ", ptype)

  ## 1. Is this setup covered at all?
  if (os == "other") fail("NOT COVERED", "This script is for Windows and macOS only.")
  if (identical(ptype, "source")) {
    fail(
      "NOT COVERED", "This R cannot install prebuilt packages (for example Homebrew or conda R). ",
      "Use R installed from CRAN: https://cloud.r-project.org"
    )
  }
  if (PKG %in% loadedNamespaces()) {
    fail(
      "RESTART NEEDED", PKG, " is already loaded in this session. ",
      "Restart R (RStudio: Session > Restart R) and run this script again."
    )
  }

  ## 2. Choose the package source. Our repository holds builds only for the R versions CRAN has
  ##    stopped building for. If it lists a build for this machine, use it, with the dated snapshot
  ##    for every other package. Otherwise this R is one CRAN builds for, so use CRAN.
  repo <- if (lists_pkg(read_index(OURS, ptype))) c(OURS, SNAPSHOT) else CRAN
  say("Package sources: ", paste(repo, collapse = " + "))
  idx <- read_index(repo, ptype)
  if (!lists_pkg(idx)) {
    unreachable <- Filter(function(r) !host_reachable(r), unique(c(OURS, repo)))
    if (length(unreachable)) {
      fail(
        "NETWORK OR IT BLOCK", "Could not reach ", paste(unreachable, collapse = " or "), ".\n",
        "Ask IT to allow accidda.github.io, packagemanager.posit.co and cloud.r-project.org."
      )
    }
    fail("NOT COVERED", "No prebuilt ", PKG, " exists for ", setup, ".")
  }
  say("Found ", PKG, " ", idx[PKG, "Version"], " for this setup.")

  ## 3. Pick a library folder we can write to (managed machines often lock the system one).
  lib <- .libPaths()[1]
  if (file.access(lib, 2) != 0) {
    lib <- Sys.getenv("R_LIBS_USER")
    dir.create(lib, recursive = TRUE, showWarnings = FALSE)
    if (file.access(lib, 2) != 0) {
      fail("INSTALL FAILED", "No writable package folder found (tried ", lib, ").")
    }
    .libPaths(c(lib, .libPaths()))
  }
  say("Installing into: ", lib)

  ## 4. Install prebuilt packages only. Never compiles.
  options(install.packages.compile.from.source = "never")
  warns <- character()
  withCallingHandlers(
    utils::install.packages(PKG, lib = lib, repos = repo, type = ptype, dependencies = NA),
    warning = function(w) {
      warns <<- c(warns, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  bad <- grep("not available|non-zero exit|cannot|failed|unable", warns, value = TRUE)
  if (length(bad)) {
    fail(
      if (any(grepl("not available", bad))) "NOT COVERED" else "INSTALL FAILED",
      paste(bad, collapse = "\n"), "\nIf files were locked, restart R and rerun; antivirus or a ",
      "OneDrive-synced folder can also block installs."
    )
  }

  ## 5. Does it load and run?
  ok <- tryCatch(
    {
      suppressPackageStartupMessages(
        library(PKG, character.only = TRUE, lib.loc = c(lib, .libPaths()))
      )
      isTRUE(flexstanr::test_threaded(list(threads_per_chain = 4L)))
    },
    error = function(e) conditionMessage(e)
  )
  if (!isTRUE(ok)) fail("LOAD FAILED", as.character(ok))

  version <- as.character(utils::packageVersion(PKG, lib.loc = lib))
  say("\nRESULT: OK. ", PKG, " ", version, " is installed and working.")
  invisible(TRUE)
}

if (!identical(Sys.getenv("FLEXSTANR_INSTALL_NO_RUN"), "1")) main()
