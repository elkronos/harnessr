---
name: before-push
description: Checks a harnessr change for every mistake that has failed CI before, and blocks the push until none is left. Use before every git push or pull request in the harnessr repository, after each fix to a failing check, and when a CI check fails with something new.
---

# Before a push to harnessr

Do not push until every step passes. A step you could not run has not passed:
say which one, and why.

1. Turn on the hook, once in each clone: `git config core.hooksPath dev/hooks`.
   It refuses a commit that step 3 has not passed. Never go around it with
   `--no-verify`.
2. `git fetch origin main`, bring the branch up to date with it, and commit.
   Before the first run of step 3, go through "Before the long run" below.
3. Run `Rscript dev/ci/before-push.R origin/main HEAD`. For a pull request with
   the label `tests-reviewed`, put `PR_LABELS=tests-reviewed` before it. Set a
   label only when a person has given it.
4. When it fails, fix the cause, commit, and run it again from the start. Do not
   skip, weaken or delete a test, and do not mark a line `# checked:` unless you
   have read it and can say why it is right.
5. Take the causes in "Before every push" of `CONTRIBUTING.md` one at a time, and
   read the diff for each: does anything here do this in another form? The cases
   in the table are examples, not the limit. Look too at any line the script
   marks `look:`. Write down what you found for each cause.
6. Push. Tell the person what passed, and that the pull request's own round is the
   full test: it alone runs the whole suite, Windows and macOS.
7. If a check fails, wait until the Linux and Windows jobs have ended, about an hour.
   Fix all they found, look for each cause elsewhere, and push once.

The script fetches the base it is given, and the hook reads main. Each refuses a
branch that lacks the newest commit there.

## Before the long run

The script is meant to take about a quarter of an hour. Find what can be found
without its test runs. Step 3 stops before them when a quick check fails.

- Is the R here the one GitHub has? If not, unpack the newest release beside it, install
  the packages the tests need, and name its `Rscript` in `HARNESSR_R_NEWEST`. Do the same
  for the oldest R in `DESCRIPTION` (`HARNESSR_R_OLDEST`; conda-forge has it built).
- Are the packages of each of those R as new as on CRAN, and is the linear algebra library
  the reference one (`extSoftVersion()["BLAS"]`)? The script asks for the few that have failed
  tests here. When a file fails on one R only, run the same file of `origin/main` there first.
- One thing at a time: no other tests, installs or edits of files while the script runs.
- A branch with many changed test files: run each once on the newest and the oldest R in a copy
  before step 3, so that all faults show at once.
- A change to `dev/ci/` or a workflow: run `test-pr-checks.R` and try the script on
  one case that should pass and one that should fail, before any long run.
- For each new or changed test, ask what happens to it without the optional
  packages, with lines that end in CRLF, in a temporary folder with a space, `&`,
  `[` or an accent, in a C locale, in another time zone, and after another test file.
- When merged branches meet in one file, run that file with `full` as a third word in step 3.
- After a failure, look for its cause in every changed file, not only in the one that
  failed. Run each repaired file in the condition that failed before starting again.
- Say how long the run will take, from the number of files left, before you start it.

## Stacking a pull request on one still being checked

Do not wait for the lower one. Branch from it, use `origin/<lower branch>` in
place of `origin/main` in step 3, and open the pull request with the lower branch
as its base. With main as its base it would be checked on the lower one's changes
as well, and fail with it. After any new commit on the lower branch, merge that
branch in. When main has moved on, merge main into the lower branch and push it,
then merge the lower branch into the stacked one: main merged straight into the
stacked one would show in its changes. When the lower one has merged, run
`sh dev/ci/stack-update.sh <its last commit>` on the stacked branch, then the list
above with `origin/main`, and push. Check on GitHub that its base is now main.

## After every merge to main

A merge can put every other open pull request into conflict, above all one
built on the branch that was merged, because a squash merge gives main the same
changes under a new commit. GitHub then starts no check on it and does not say
why. So in the same sitting as the merge:

1. Run `sh dev/ci/open-prs.sh <owner/repo>`.
2. For each of your own pull requests it lists, merge main in, follow the list
   above and push. Tell the person about anyone else's.
3. Run it again until it lists none. The merge is not finished before that.

## When CI finds something new

1. Run `sh dev/ci/open-prs.sh <owner/repo>` first. A conflict explains a check
   that did not start, and a label that seemed to do nothing. A rerun repeats
   the old run with the labels it had then, so it proves nothing about a label
   added since. Do not tell the person a cause you have not read in the log or
   the pull request's state.
2. Read the log and find the cause. Make the failure happen here first, by
   copying the condition (line endings, file names, timing, versions).
3. Fix it, and look for the same mistake in the rest of the change.
4. In the same commit, name its cause in the table in `CONTRIBUTING.md`: a case of
   a cause already there, or a new one. Have `dev/ci/before-push.R` copy the
   condition rather than look for the one line that failed, and show that it
   finds the commit that failed.
5. Start again at step 1 of the list above.
