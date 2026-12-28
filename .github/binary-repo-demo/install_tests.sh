#!/usr/bin/env bash
# Runs the install checks for the R version on the PATH, against the published addresses.
#
# Usage: install_tests.sh published|cran, run from the package folder.
#   published  this job has published a build for this R: check every route to it
#   cran       CRAN builds for this R: the install script must use CRAN
#
# Every check runs even when an earlier one fails; the exit status reports any failure.
set -uo pipefail

check=.github/binary-repo-demo/install_check.R
script=.github/binary-repo-demo/install_flexstanr.R
status=0

# One job publishes the install script. Wait until the address serves this commit's copy.
for try in $(seq 1 90); do
  if curl -fsSL "$PAGES_REPO/install_flexstanr.R" 2>/dev/null | tr -d '\r' |
    cmp -s - <(tr -d '\r' < "$script"); then
    break
  fi
  if [ "$try" = 90 ]; then
    echo "::error::Pages did not serve this commit's install script within 15 minutes"
    exit 1
  fi
  sleep 10
done

run_script() {
  EXPECT_FROM=$1 INSTALL_COMMAND="source(\"$PAGES_REPO/install_flexstanr.R\")" \
    Rscript "$check" "Install script" "$2" || status=1
}

case "$1" in
  published)
    Rscript "$check" "Posit snapshot only" 0.2.0 "$SNAPSHOT" || status=1
    Rscript "$check" "GitHub Pages + Posit snapshot" "$PKG_VERSION" \
      "$PAGES_REPO" "$SNAPSHOT" || status=1
    Rscript "$check" "Pinned commit + Posit snapshot" "$PKG_VERSION" \
      "$PINNED_BASE/$PAGES_SHA/r-repo-demo" "$SNAPSHOT" || status=1
    run_script "$PAGES_REPO" "$PKG_VERSION"
    ;;
  cran)
    run_script https://cloud.r-project.org any
    ;;
  *)
    echo "Usage: install_tests.sh published|cran"
    exit 2
    ;;
esac
exit $status
