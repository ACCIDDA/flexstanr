# Contributing to flexstanr

Code conventions are in [AGENTS.md](AGENTS.md). This page covers how prebuilt
packages for older R versions are built and published.

## Prebuilt packages for older R versions

CRAN builds Windows and macOS packages for the current R release and the one
before it. The `Older R binaries` workflow
(`.github/workflows/older-r-binaries.yaml`) builds flexstanr for the two R
versions before those and publishes the builds, so that users on those versions
install a prebuilt package. The README shows the commands users run.

### When it runs

- When a GitHub release is published. Pre-releases do not start it.
- By hand, from the Actions tab: choose `Older R binaries`, then
  `Run workflow`, and pick the release tag to build.

Run it by hand after each new R release. The two R versions it covers are
counted back from the current release, so they move forward by one, and the
version CRAN has just stopped building for has no build until the next run.

### What a run does

There is one job per platform: Windows, Apple silicon Mac and Intel Mac. For
each of the two R versions, a job:

1. builds the package from the tag,
2. installs that build from a local folder, and stops if the install fails,
3. publishes the build to the `repo/` folder of the `gh-pages` branch,
4. installs from the published address with both commands from the README.

It then runs the install script on the two R versions CRAN builds for, to
confirm that the script sends those to CRAN.

### Where the builds are

The `gh-pages` branch also holds the documentation site, so the builds are
served at `https://accidda.github.io/flexstanr/repo`. The folder is laid out
the way CRAN is, which is what lets `install.packages()` read it:

```
repo/
  bin/windows/contrib/<R version>/
  bin/macosx/<macOS build>/contrib/<R version>/
  src/contrib/
  install_flexstanr.R
```

Each folder has the index files R reads (`PACKAGES`, `PACKAGES.gz` and
`PACKAGES.rds`). A run rewrites the index of every folder it builds for, and
the index lists the build from that run. Builds from earlier releases stay in
the folder at the same address, and the index no longer lists them, so
`install.packages()` installs the newest one.

### The Posit snapshot date

flexstanr's dependencies come from a dated Posit Public Package Manager
snapshot, because CRAN has no builds of them for these R versions either. The
date appears in three places: `SNAPSHOT` in the workflow, the install script
(`.github/older-r-binaries/install_flexstanr.R`) and the README. Change all
three together; a run stops at its first step if they differ. Move the date
forward when a release needs a newer version of a dependency.
