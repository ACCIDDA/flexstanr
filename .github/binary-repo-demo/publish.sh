#!/usr/bin/env bash
# Publishes one platform folder of the repository to r-repo-demo/ on the Pages branch, then
# waits until the Pages site serves it.
#
# Usage: publish.sh <work folder> <checkout of the Pages branch>, run from the package folder.
# Reads CONTRIB_SUB (for example bin/windows/contrib/4.4), BUILD_ID, PAGES_REPO and
# PUBLISH_SHARED from the environment. With PUBLISH_SHARED=true it also publishes the files
# the platforms share: the source package and the install script.
#
# The platform jobs publish at the same time and each writes only its own folder. When a
# push is rejected because another job got there first, this starts again from the new tip
# of the branch. Files already in the folder stay, as with the pkgdown deployment.
set -euo pipefail

work=$1
pages=$2
target=r-repo-demo
published=false

for attempt in 1 2 3 4 5 6; do
  git -C "$pages" fetch --quiet --depth 1 origin gh-pages
  git -C "$pages" reset --quiet --hard FETCH_HEAD

  mkdir -p "$pages/$target/$CONTRIB_SUB"
  cp "$work/repo/$CONTRIB_SUB/"* "$pages/$target/$CONTRIB_SUB/"
  git -C "$pages" add -A "$target/$CONTRIB_SUB"
  if [ "${PUBLISH_SHARED:-false}" = "true" ]; then
    mkdir -p "$pages/$target/src/contrib"
    cp "$work/repo/src/contrib/"* "$pages/$target/src/contrib/"
    cp .github/binary-repo-demo/install_flexstanr.R "$pages/$target/"
    git -C "$pages" add -A "$target/src/contrib" "$target/install_flexstanr.R"
  fi

  git -C "$pages" \
    -c user.name="github-actions[bot]" \
    -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit --quiet -m "Publish demonstration builds: $CONTRIB_SUB"
  if git -C "$pages" push --quiet origin HEAD:gh-pages; then
    sha=$(git -C "$pages" rev-parse HEAD)
    echo "Published $CONTRIB_SUB at commit $sha (attempt $attempt)"
    echo "PAGES_SHA=$sha" >> "$GITHUB_ENV"
    published=true
    break
  fi
  echo "Push rejected, starting again from the new tip of the branch (attempt $attempt)"
  sleep $((attempt * 3))
done

if [ "$published" != "true" ]; then
  echo "::error::Could not publish $CONTRIB_SUB after 6 attempts"
  exit 1
fi

for try in $(seq 1 90); do
  served=$(curl -fsSL "$PAGES_REPO/$CONTRIB_SUB/BUILD" 2>/dev/null | tr -d '[:space:]' || true)
  if [ "$served" = "$BUILD_ID" ]; then
    echo "Pages serves $CONTRIB_SUB from build $BUILD_ID (try $try)"
    exit 0
  fi
  sleep 10
done
echo "::error::Pages did not serve $CONTRIB_SUB from build $BUILD_ID within 15 minutes"
exit 1
