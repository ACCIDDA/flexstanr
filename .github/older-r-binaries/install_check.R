# Installs flexstanr the way a user would, into an empty library, and reports where
# each package was downloaded from.
#
# Usage: Rscript install_check.R <approach> <expected version> [<repository> ...]
#
# By default the command is install.packages("flexstanr", repos = c(<repositories>)) and
# flexstanr must come from the first repository. Set INSTALL_COMMAND to run another command
# (for example sourcing the install script) and EXPECT_FROM to the address flexstanr must
# come from. An expected version of "any" accepts whatever version that source holds.
# R reads a file:// repository straight from disk, so for one of those the check is that
# flexstanr was not downloaded from anywhere.
#
# The install runs in a separate R process started with --vanilla, so the only
# repositories it knows about are the ones passed here.

args <- commandArgs(trailingOnly = TRUE)
approach <- args[1]
expected <- args[2]
repos <- args[-(1:2)]

lib <- tempfile("library-")
dir.create(lib)
Sys.setenv(R_LIBS_USER = lib, R_LIBS = "")

rscript <- file.path(R.home("bin"), "Rscript")
run_r <- function(lines) {
  script <- tempfile(fileext = ".R")
  writeLines(lines, script)
  out <- suppressWarnings(
    system2(rscript, c("--vanilla", shQuote(script)), stdout = TRUE, stderr = TRUE)
  )
  status <- attr(out, "status")
  list(out = as.character(out), status = if (is.null(status)) 0L else status)
}

command <- Sys.getenv("INSTALL_COMMAND")
if (!nzchar(command)) {
  command <- sprintf(
    "install.packages(\"flexstanr\", repos = c(%s))",
    paste0("\"", repos, "\"", collapse = ", ")
  )
}
expect_from <- Sys.getenv("EXPECT_FROM")
if (!nzchar(expect_from)) expect_from <- repos[1]
from_disk <- startsWith(expect_from, "file:")
cat("==", approach, "on", R.version.string, "/", .Platform$pkgType, "==\n")
cat(">", command, "\n")
install <- run_r(command)
cat(install$out, sep = "\n")

urls <- sub("^trying URL '(.*)'$", "\\1", grep("^trying URL '", install$out, value = TRUE))
urls <- grep("[.](zip|tgz|tar[.]gz)$", urls, value = TRUE)
flexstanr_url <- grep("/flexstanr_[^/]*$", urls, value = TRUE)
from_source <- any(grepl("installing *source* package", install$out, fixed = TRUE))
installed <- tryCatch(
  as.character(utils::packageVersion("flexstanr", lib.loc = lib)),
  error = function(e) NA_character_
)

# Load it in a fresh process and call one exported function that needs no Stan backend.
load <- run_r(c(
  "library(flexstanr)",
  "stopifnot(isTRUE(test_threaded(list(threads_per_chain = 4L))))"
))

problems <- c(
  if (install$status != 0L) "the install command exited with an error",
  if (from_source) "a package was installed from source",
  if (is.na(installed)) "flexstanr is not installed",
  if (!is.na(installed) && !expected %in% c("any", installed)) {
    sprintf("flexstanr version is %s, expected %s", installed, expected)
  },
  if (from_disk && length(flexstanr_url)) {
    sprintf("flexstanr was downloaded from %s", flexstanr_url[1])
  },
  if (!from_disk && (length(flexstanr_url) != 1L || !startsWith(flexstanr_url, expect_from))) {
    sprintf("flexstanr was not downloaded from %s", expect_from)
  },
  if (load$status != 0L) paste(c("flexstanr did not load:", load$out), collapse = " ")
)

if (from_disk && !is.na(installed)) urls <- c(paste(expect_from, "(read from disk)"), urls)
cat("\nPackages downloaded:\n", paste0("  ", urls, "\n"), sep = "")
cat("flexstanr installed:", installed, "\n")
cat("Result:", if (length(problems)) paste("FAILED:", paste(problems, collapse = "; ")) else "OK", "\n")

summary_file <- Sys.getenv("GITHUB_STEP_SUMMARY")
if (nzchar(summary_file)) {
  header <- c(
    "| Approach | R | Package type | flexstanr | Downloaded from | Result |",
    "| --- | --- | --- | --- | --- | --- |"
  )
  row <- sprintf(
    "| %s | %s | %s | %s | %s | %s |",
    approach, getRversion(), .Platform$pkgType, installed,
    paste(sprintf("`%s`", urls), collapse = "<br>"),
    if (length(problems)) paste(problems, collapse = "; ") else "OK"
  )
  first <- !file.exists(summary_file) || file.size(summary_file) == 0
  cat(c(if (first) header, row), file = summary_file, sep = "\n", append = TRUE)
}

quit(status = if (length(problems)) 1L else 0L)
