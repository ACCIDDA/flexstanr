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

- Every day, on a schedule. The run compares the version on CRAN and the
  version the repository holds with what each folder lists, and builds only
  what is behind. Most days that is nothing, and the run ends within a minute.
- By hand, from the Actions tab: choose `Older R binaries`, then
  `Run workflow`, and pick the branch or tag to build. Use this to publish a
  version before it is on CRAN.

The daily run covers two cases without anyone starting it:

- **A new version reaches CRAN.** The run builds that version from CRAN's
  source package.
- **A new R release.** The two R versions the workflow covers are counted back
  from the current release, so they move forward by one. The run builds the
  newest version the repository holds for the R version that has just come
  into range, from the source package already in the repository. Builds for
  the other R versions stay as they are.

The daily run never replaces a newer version with an older one. A version
published by hand ahead of CRAN stays until CRAN has a newer one.

GitHub switches scheduled workflows off in a public repository after 60 days
without repository activity. When that happens, turn `Older R binaries` back
on from the Actions tab.

### What a run does

There is one job per platform: Windows, Apple silicon Mac and Intel Mac. Each
job first decides what to build. For each of the two R versions that needs a
build, it then:

1. gets the source package (from CRAN, from the repository, or built from the
   checked-out code in a run started by hand) and builds it,
2. installs that build from a local folder, and stops if the install fails,
3. publishes the build to the `repo/` folder of the `gh-pages` branch,
4. installs from the published address with both commands from the README.

If it built anything, it then runs the install script on the two R versions
CRAN builds for, to confirm that the script sends those to CRAN.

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
