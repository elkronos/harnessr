# agent-cli.R: run a coding-agent task from a file, for scripts and CI.
#
# A run file is JSON: the task, the profile and settings of its run
# configuration, the client and the sandbox. ag_run_file() reads it, checks
# it, and runs the task with ag_run(). The script inst/scripts/harnessr-agent
# calls it and turns the result into an exit status. A run file cannot
# switch a cap off: allow_uncapped is an argument of ag_run(), for a person
# to pass in R, and the run file has no field for it.

#' The fields a run file may have.
#' @noRd
.ag_run_file_fields <- c("repo", "prompt", "test", "test_parse", "ref", "id", "profile", "settings",
                         "client", "offline", "sandbox", "run_dir")

#' The `test` field of a run file, as ag_task() takes it. JSON has no
#' character vector: a command is an array of strings, which is read as a
#' list. One string stays one string.
#' @noRd
ag_run_file_test <- function(test) {
  if (is.null(test)) return(NULL)
  ok <- if (is.list(test)) {
    length(test) > 0L && is.null(names(test)) &&
      all(vapply(test, function(v) is.character(v) && length(v) == 1L && !is.na(v), logical(1)))
  } else {
    is.character(test) && length(test) > 0L && !anyNA(test)
  }
  if (!ok) {
    ag_abort(paste0("The run file's `test` must be \"testthat\" or a command: one string, or ",
                    "an array of strings such as [\"Rscript\", \"run-tests.R\"]."),
             "gr_bad_setting")
  }
  as.character(unlist(test, use.names = FALSE))
}

#' The `settings` of a run file, as hr_config() takes them. JSON has no
#' vector: an array is read as a list. An array becomes a vector, at the
#' top level and one level down, inside an object such as
#' `params.model_bounds`. An empty array is an empty character vector where
#' the setting holds text (`"instructions.files": []` reads no instruction
#' files), as character(0) is in R.
#' @noRd
ag_run_file_settings <- function(settings) {
  flat <- function(v) if (is.list(v) && is.null(names(v))) unlist(v, use.names = FALSE) else v
  defaults <- NULL
  for (n in names(settings)) {
    v <- settings[[n]]
    if (!is.list(v)) next
    if (!is.null(names(v))) {
      v <- lapply(v, flat)
    } else if (length(v)) {
      v <- flat(v)
    } else {
      if (is.null(defaults)) defaults <- hr_config()$values
      v <- if (is.character(defaults[[n]])) character(0)
    }
    settings[n] <- list(v)
  }
  settings
}

#' Run a coding-agent task from a run file
#'
#' `ag_run_file()` reads a run file, a JSON object that describes one task
#' and how to run it, and runs it with [ag_run()]. It is what the
#' `harnessr-agent` script, in `system.file("scripts", package =
#' "harnessr")`, calls: `Rscript harnessr-agent run.json` exits with status
#' 0 when the run passed or was submitted, 1 when it ended any other way,
#' and 2 when the file could not be read or the run could not start.
#'
#' The fields:
#' \describe{
#'   \item{`repo`}{The repository, relative to the run file's folder.}
#'   \item{`prompt`}{The task, in words.}
#'   \item{`test`, `test_parse`, `ref`, `id`}{As in [ag_task()]. Optional.
#'     `"test_parse": "exit"` judges a test command by its exit code, for
#'     tests that are not testthat's (pytest, make). A test command is an array of strings, such as
#'     `["Rscript", "run-tests.R"]`.}
#'   \item{`profile`}{The run configuration's profile: `"laptop"`,
#'     `"automated"` (the default) or `"scale"`.}
#'   \item{`settings`}{An object of run configuration settings, such as
#'     `{"budget.max_usd": 2}`, given to [hr_config()]. They are checked as
#'     a person's own settings would be; a profile's tighten-only floors
#'     hold. An array is a vector: `{"instructions.files": []}` reads no
#'     instruction files, and a pair of bounds is
#'     `{"params.model_bounds": {"context.trigger_fraction": [0.5, 0.8]}}`.}
#'   \item{`client`}{An object of arguments for [hr_client()], such as
#'     `{"model": "claude-sonnet-5-5", "api": "messages"}`. Name the `model`
#'     here, or as `model.actor` in `settings`. Without one the run asks for
#'     the session's default model, which is an OpenAI model unless you changed
#'     it. A model with no registered price is refused (class `ag_unsafe`): see
#'     [hr_register_model()].}
#'   \item{`offline`}{`true` to run with an offline client that answers
#'     at once, to check the file and the repository without a model.
#'     Instead of `client`.}
#'   \item{`run_dir`}{The run folder, as in [ag_run()]. Required. A relative
#'     path is taken from the run file's folder.}
#'   \item{`sandbox`}{As in [ag_run()]. Optional.}
#' }
#'
#' A run file cannot switch a cap off: `settings` may not hold `caps` or
#' `overlay`, a configuration with any cap off is refused, [ag_run()]'s
#' `allow_uncapped` is for a person to pass in R, and a run file with an
#' unknown field is refused.
#'
#' @param path The run file.
#' @return The [ag_run()] result. A run whose sandbox, instruction files,
#'   prepare step or baseline failed does not stop with an error: the result
#'   has status `"error"`, no steps, and `error_kind` naming the stage.
#' @seealso [ag_run()], [hr_config()],
#'   `vignette("agent")`, section "The command-line runner"
#' @family agent
#' @export
#' @examples
#' \dontrun{
#' # Not run: a run file names a real provider, which needs a key and costs money.
#' # Register the model's price first: harnessr ships none. Use your provider's figures.
#' hr_register_model("claude-sonnet-5-5", input_usd = 3, output_usd = 15)
#' writeLines('{"repo": ".", "prompt": "Fix the failing test.", "test": "testthat",
#'   "settings": {"budget.max_usd": 2},
#'   "client": {"model": "claude-sonnet-5-5", "api": "messages"},
#'   "run_dir": "runs/first"}', "run.json")
#' ag_run_file("run.json")
#' }
ag_run_file <- function(path) {
  if (!ag_is_string(path) || !file.exists(path) || dir.exists(path)) {
    ag_abort("`path` must be a run file.", "gr_bad_setting")
  }
  # Fields are read by their whole name: `$` would give `test_parse` for a
  # `test` that is absent.
  spec <- tryCatch(jsonlite::read_json(path, simplifyVector = FALSE),
                   error = function(e) ag_abort(sprintf("The run file is not JSON: %s",
                                                        conditionMessage(e)), "gr_bad_setting"))
  if (!is.list(spec) || is.null(names(spec))) {
    ag_abort("A run file must be a JSON object.", "gr_bad_setting")
  }
  unknown <- setdiff(names(spec), .ag_run_file_fields)
  if (length(unknown)) {
    ag_abort(sprintf("The run file has field(s) it may not: %s. The fields: %s.",
                     paste(unknown, collapse = ", "), paste(.ag_run_file_fields, collapse = ", ")),
             "gr_bad_setting")
  }
  if (anyDuplicated(names(spec))) {
    ag_abort(sprintf("The run file gives %s more than once.",
                     paste(unique(names(spec)[duplicated(names(spec))]), collapse = ", ")),
             "gr_bad_setting")
  }
  for (f in c("repo", "prompt")) {
    if (!ag_is_string(spec[[f]])) ag_abort(sprintf("The run file needs `%s`.", f), "gr_bad_setting")
  }
  home <- dirname(normalizePath(path))
  # Two backslashes start a Windows network path.
  here <- function(p) {
    if (grepl("^(/|~|[A-Za-z]:|\\\\\\\\)", p)) path.expand(p) else file.path(home, p)
  }
  offline <- isTRUE(spec[["offline"]])
  if (offline && !is.null(spec[["client"]])) {
    ag_abort("A run file gives `client` or `offline`, not both.", "gr_bad_setting")
  }
  if (!offline && !is.list(spec[["client"]])) {
    ag_abort("The run file needs `client`, an object of hr_client() arguments, or `offline`.",
             "gr_bad_setting")
  }
  settings <- spec[["settings"]] %ag||% list()
  if (!is.list(settings) || (length(settings) && is.null(names(settings)))) {
    ag_abort("`settings` must be an object of run configuration settings.", "gr_bad_setting")
  }
  settings <- ag_run_file_settings(settings)
  profile <- spec[["profile"]] %ag||% "automated"
  # `caps` and `overlay` are hr_config() arguments, not settings: through
  # them a file could switch a cap off, which only a person in R may do.
  args <- intersect(names(settings), c("caps", "overlay", "profile"))
  if (length(args)) {
    ag_abort(sprintf(paste0("`settings` may not hold %s: a run file sets run configuration ",
                            "settings by name only."),
                     paste(sprintf("\"%s\"", args), collapse = ", ")), "gr_bad_setting")
  }
  config <- do.call(hr_config, c(list(profile = profile), settings))
  if (length(config$caps_off)) {
    ag_abort(sprintf(paste0("A run file cannot switch a cap off (%s). A person may, in R, with ",
                            "hr_config() and ag_run(allow_uncapped = TRUE)."),
                     paste(config$caps_off, collapse = ", ")), "gr_bad_setting")
  }
  test <- ag_run_file_test(spec[["test"]])
  if (!ag_is_string(spec[["run_dir"]])) {
    ag_abort("The run file needs `run_dir`, one folder path for the run's record.",
             "gr_bad_setting")
  }
  task <- ag_task(here(spec[["repo"]]), spec[["prompt"]], test = test,
                  ref = spec[["ref"]] %ag||% "HEAD", id = spec[["id"]],
                  test_parse = spec[["test_parse"]] %ag||% "testthat")
  client <- if (offline) {
    hr_mock_client(function(messages, params) "The task needs no change I can make here.")
  } else {
    do.call(hr_client, spec[["client"]])
  }
  ag_run(task, client, config, run_dir = here(spec[["run_dir"]]), sandbox = spec[["sandbox"]])
}
