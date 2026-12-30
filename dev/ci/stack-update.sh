#!/bin/sh
# Brings main into a pull request stacked on one that was just merged.
#
#   sh dev/ci/stack-update.sh <last commit of the merged pull request>
#
# Run it on the stacked branch, right after the merge. A squash merge gives main
# the lower pull request's changes under a new commit, so an ordinary merge can
# conflict with the same changes here. When main holds exactly what this branch
# was built on, there is nothing to combine, and main is recorded as merged with
# this branch's files kept. In any other case it is an ordinary merge.
set -e
tip="${1:?Usage: sh dev/ci/stack-update.sh <last commit of the merged pull request>}"
[ -z "$(git status --porcelain)" ] || { echo "Commit or stash your changes first." >&2; exit 1; }
git fetch --quiet origin main
main="$(git rev-parse origin/main)"
if git merge-base --is-ancestor "$main" HEAD; then echo "Already holds main."; exit 0; fi
git merge-base --is-ancestor "$tip" HEAD || { echo "This branch is not built on $tip." >&2; exit 1; }
if [ "$(git rev-parse "$tip^{tree}")" = "$(git rev-parse "$main^{tree}")" ]; then
  git merge --quiet --no-verify -s ours -m "Merge main into $(git branch --show-current)" "$main"
  echo "Main holds the same files as $tip. Its commit is merged and no file changed."
else
  echo "Main holds more than $tip, so this is an ordinary merge."
  git merge --no-edit "$main"
fi
