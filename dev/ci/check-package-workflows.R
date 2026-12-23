# Run from the source root. Each platform must report its own check.
read_ci <- function(path) yaml::read_yaml(file.path(".github", path), eval.expr = FALSE)
linux <- read_ci("workflows/R-CMD-check.yaml")
mac <- read_ci("workflows/R-CMD-check-macos.yaml")
shared <- read_ci("actions/check-r-package/action.yaml")
stopifnot(identical(linux$name, "R-CMD-check"), identical(mac$name, "R-CMD-check-macos"),
          identical(mac$concurrency, linux$concurrency),
          identical(mac$concurrency$group,
                    "${{ github.workflow }}-${{ github.event.pull_request.number || github.sha }}"),
          identical(mac$concurrency[["cancel-in-progress"]],
                    "${{ github.event_name == 'pull_request' }}"))

check_job <- function(workflow, runs_on = "${{ matrix.config.os }}", os = runs_on) {
  # yaml reads the unquoted key 'on' as TRUE.
  triggers <- workflow[["on"]]
  if (is.null(triggers)) triggers <- workflow[["TRUE"]]
  branches <- list(branches = c("main", "master"))
  stopifnot(identical(triggers$push, branches), identical(triggers$pull_request, branches),
            setequal(names(triggers), c("push", "pull_request", "workflow_dispatch")),
            identical(workflow$permissions, list(contents = "read")),
            length(workflow$jobs) == 1L)
  j <- workflow$jobs[[1L]]
  stopifnot(is.null(j[["if"]]), is.null(j[["permissions"]]), is.null(j[["continue-on-error"]]),
            identical(j$env$OPENAI_API_KEY, ""),
            length(j$steps) == 2L, startsWith(j$steps[[1L]]$uses, "actions/checkout@"),
            identical(j$steps[[2L]]$uses, "./.github/actions/check-r-package"))
  stopifnot(identical(j[["runs-on"]], runs_on),
            identical(j$name, paste0(os, " (R ${{ matrix.config.r }})")),
            identical(j[["timeout-minutes"]], "${{ matrix.config.timeout }}"),
            identical(j$steps[[2L]]$with[["r-version"]], "${{ matrix.config.r }}"),
            identical(j$strategy[["fail-fast"]], FALSE))
  j
}
# The macOS check asks for an Intel Mac, and every second attempt for an
# Apple silicon one.
m <- check_job(mac, paste0("${{ contains(fromJSON('[\"2\", \"4\"]'), github.run_attempt) && ",
                           "'macos-latest' || matrix.config.os }}"), os = "macOS")
l <- check_job(linux)
stopifnot(identical(m$env, l$env),
          identical(m$strategy$matrix$config, list(
            list(os = "macos-26-intel", r = "release", timeout = 90L, id = "0"))),
          identical(l$strategy$matrix$config, list(
            list(os = "ubuntu-latest", r = "release", timeout = 75L, id = "1"),
            list(os = "ubuntu-latest", r = "oldrel-1", timeout = 75L, id = "2"))))

steps <- shared$runs$steps
stopifnot(identical(shared$runs$using, "composite"),
          isTRUE(shared$inputs[["r-version"]]$required),
          identical(steps[[1L]]$with[["r-version"]], "${{ inputs.r-version }}"),
          identical(sub("@.*", "", vapply(steps, "[[", "", "uses")),
                    paste0("r-lib/actions/", c("setup-r", "setup-pandoc",
                                               "setup-r-dependencies", "check-r-package"))),
          identical(steps[[3L]]$with$dependencies, '"hard"'),
          identical(strsplit(trimws(steps[[3L]]$with[["extra-packages"]]), "\n")[[1L]],
                    paste0("any::", c("testthat", "withr", "rcmdcheck", "knitr", "rmarkdown"))),
          isTRUE(steps[[4L]]$with[["upload-snapshots"]]),
          identical(steps[[4L]]$with$args, 'c("--no-manual")'),
          identical(steps[[4L]]$with[["error-on"]], '"warning"'),
          identical(steps[[4L]]$env, list(
            HARNESSR_TEST_RUNNER = "${{ github.workspace }}/dev/ci/parallel-tests.R")),
          file.exists("dev/ci/parallel-tests.R"),
          any(grepl('Sys.getenv("HARNESSR_TEST_RUNNER")', readLines("tests/testthat.R"), fixed = TRUE)))
# retry-macos.yaml reads the fourth step of the action as the check itself.
retry <- readLines(".github/workflows/retry-macos.yaml")
stopifnot(length(steps) == 4L, any(grepl("r-lib_actions_4;outcome=", retry, fixed = TRUE)))
for (step in c(m$steps, l$steps, steps)) {
  stopifnot(is.null(step[["if"]]), is.null(step[["continue-on-error"]]))
}
cat("Linux and macOS run the same package check in separate workflows.\n")
