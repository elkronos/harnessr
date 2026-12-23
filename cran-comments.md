## Test environments

* macOS (Apple silicon), R 4.6.1, `R CMD check --as-cran`
* GitHub Actions, `--as-cran` with every suggested package: Ubuntu with
  R-devel on each change; Windows and macOS with R release every week
* GitHub Actions, `R CMD check` with the hard dependencies only: Ubuntu with
  R release, R oldrel-1 and R 4.1, Windows and macOS with R release

## R CMD check results

0 errors | 0 warnings | 1 note

* checking CRAN incoming feasibility ... NOTE

  This is a new submission: harnessr has not been on CRAN before.

## Notes for the reviewer

This package talks to language-model APIs. Nothing in the checked material makes
a network request:

* Examples that would call a paid API, or need Docker, are in `\dontrun{}`
  and say why on their first line. One that takes about ten seconds is in
  `\donttest{}`. All others run offline, against a client whose handler is an
  ordinary R function, a scripted client, or a recorded run.
* Examples of the coding agent need git and testthat, and run only where both
  are found. They work on a small repository made under `tempdir()`.
* The test suite needs no API key and sends nothing off the machine. The tests
  of the HTTP transport and of the ellmer adapter replace the request with a
  local fake. One test of the download size limit, skipped on CRAN, starts a
  server on 127.0.0.1 in a child R process and downloads from it.
* The guides (vignettes) send every model call to an offline client. Chunks
  that show a call to a real provider are not evaluated.

To fit the time limit, CRAN runs the test files in `tests/cran-tests.txt`, which
use every exported function, and rebuilds three long guides without running
their code. The guides in the tarball were built with all code run. The whole
suite and every guide run on GitHub for each change.

Examples, tests and guides write only under `tempdir()`. Functions that keep
a record ask the user for its folder. The response cache defaults to a folder
under `tempdir()`. One case writes to `tools::R_user_dir("harnessr", "cache")`:
a coding run in a Docker container makes its workspace there, because Docker on
macOS cannot see the temporary folder, and deletes it when the run ends.

The installed size is about 14 MB, most of it R code, guides and help pages.
