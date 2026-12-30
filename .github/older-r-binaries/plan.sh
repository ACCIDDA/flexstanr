#!/usr/bin/env bash
# Decides what this job builds and where the source package comes from.
#
# Usage: plan.sh <checkout of the Pages branch>, run from the package folder.
# Reads MODE from the environment:
#
#   check   The daily run. The target is the newest version there is: the one on CRAN, or
#           the one this repository already holds when that is at least as new. Each of
#           this platform's two folders is built only if it does not list the target yet.
#           That covers a new version on CRAN, and a new R release, which moves the two R
#           versions forward by one.
#   manual  A run started by hand. Builds the checked-out code for both R versions.
#
# Sets for the steps that follow: PACKAGE_SOURCE (cran, repo or checkout), TARGET_VERSION,
# BUILD_OLDREL_3, BUILD_OLDREL_2 and BUILD_ANY.
set -euo pipefail

pages=$1
pkg=flexstanr
repo="$pages/repo"

note() {
  echo "$*"
  echo "$*" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
}

if [ "$MODE" = "manual" ]; then
  {
    echo "PACKAGE_SOURCE=checkout"
    echo "BUILD_OLDREL_3=true"
    echo "BUILD_OLDREL_2=true"
    echo "BUILD_ANY=true"
  } >> "$GITHUB_ENV"
  note "- Run started by hand: building the checked-out code for both R versions."
  exit 0
fi

# The newest of the versions given.
newest() { printf '%s\n' "$@" | sort -V | tail -1; }

# The newest version of the package that the index files given list, or nothing.
listed() {
  local f
  for f in "$@"; do
    if [ -f "$f" ]; then tr -d '\r' < "$f"; fi
  done |
    awk -v pkg="$pkg" '$1 == "Package:" { p = $2 } $1 == "Version:" && p == pkg { print $2 }' |
    sort -V | tail -1
}

cran=$(curl -fsSL "https://cloud.r-project.org/web/packages/$pkg/DESCRIPTION" |
  tr -d '\r' | awk '$1 == "Version:" { print $2 }')
if [ -z "$cran" ]; then
  echo "::error::Could not read the version of $pkg on CRAN"
  exit 1
fi
ours=$(listed "$repo/src/contrib/PACKAGES")
if [ -n "$ours" ] && [ "$(newest "$ours" "$cran")" = "$ours" ]; then
  from=repo
  target=$ours
else
  from=cran
  target=$cran
fi
note "- CRAN has $pkg $cran, this repository has ${ours:-no version}: the target is $target."

case "$RUNNER_OS-$RUNNER_ARCH" in
  Windows-*) folders="bin/windows/contrib" ;;
  macOS-ARM64) folders="bin/macosx/*arm64/contrib" ;;
  macOS-X64) folders="bin/macosx/*x86_64/contrib" ;;
  *)
    echo "::error::No repository folder is known for $RUNNER_OS $RUNNER_ARCH"
    exit 1
    ;;
esac

any=false
for alias in oldrel-3 oldrel-2; do
  # The same service setup-r asks, so both agree on which R version an alias means.
  minor=$(curl -fsSL "https://api.r-hub.io/rversions/resolve/${alias/-//}/win" |
    sed -E 's/.*"version":"([0-9]+\.[0-9]+)\.[0-9]+".*/\1/')
  if ! [[ "$minor" =~ ^[0-9]+\.[0-9]+$ ]]; then
    echo "::error::Could not work out which R version $alias is"
    exit 1
  fi
  # Unquoted on purpose: the macOS folder name is a pattern.
  have=$(listed $repo/$folders/$minor/PACKAGES)
  if [ -n "$have" ] && [ "$(newest "$have" "$target")" = "$have" ]; then
    build=false
    note "- R $minor ($alias): lists $have, nothing to build."
  else
    build=true
    any=true
    note "- R $minor ($alias): lists ${have:-nothing}, building $target."
  fi
  echo "BUILD_$(echo "$alias" | tr 'a-z-' 'A-Z_')=$build" >> "$GITHUB_ENV"
done

{
  echo "PACKAGE_SOURCE=$from"
  echo "TARGET_VERSION=$target"
  echo "BUILD_ANY=$any"
} >> "$GITHUB_ENV"
