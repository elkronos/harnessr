#!/bin/sh
# Lists the open pull requests of a repository that GitHub will not check:
#
#   sh dev/ci/open-prs.sh elkronos/harnessr
#
# GitHub starts no new check on a pull request that conflicts with its base, and
# says so nowhere in the checks: an added label or a push seems to do nothing,
# and a rerun repeats the old run with the old labels. Run this after every
# merge to main, and before looking for any other reason a check failed or did
# not start. It exits 1 when a pull request conflicts, is behind its base, or GitHub
# has not said. Needs the GitHub CLI, and changes nothing.
repo="${1:?Usage: sh dev/ci/open-prs.sh <owner/repo>}"
numbers="$(gh api --paginate "repos/$repo/pulls?state=open&per_page=100" --jq '.[].number')" || exit 1
bad=0
for n in $numbers; do
  # GitHub works this out after it is first asked, so ask again for a while.
  for wait in 2 4 8 16 0; do
    state="$(gh api "repos/$repo/pulls/$n" --jq '.mergeable | tostring')" || state=null
    [ "$state" = null ] || break
    sleep "$wait"
  done
  head="$(gh api "repos/$repo/pulls/$n" --jq .head.sha)" || exit 1
  base="$(gh api "repos/$repo/pulls/$n" --jq .base.ref)" || exit 1
  tip="$(gh api "repos/$repo/git/ref/heads/$base" --jq .object.sha)" || exit 1
  behind="$(gh api "repos/$repo/compare/$tip...$head" --jq .behind_by)" || exit 1
  case "$state" in
    false) echo "CONFLICT  $repo#$n: merge $base into it, or no check will start"; bad=1 ;;
    true)
      if [ "$behind" = 0 ]; then
        echo "ok        $repo#$n holds the newest $base"
      else
        echo "BEHIND    $repo#$n lacks $behind commit(s) of $base: merge $base into it"; bad=1
      fi ;;
    *) echo "UNKNOWN   $repo#$n: GitHub has not said whether it conflicts; run this again"; bad=1 ;;
  esac
done
exit "$bad"
