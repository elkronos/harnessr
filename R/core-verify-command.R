# core-verify-command.R: a step that runs a program the user names.
#
# hr_step_command() builds a step that runs one program with its arguments
# (a test file, a linter, a script) and reads its result as passed or
# failed. The user writes the command; the package never chooses one, never
# takes one from a model's reply and never isolates the program it runs. A
# command step sends no request, so it adds nothing to a run's cost, and a
# chain without one sends what it sent before.

#' The rule of a command step's `expect_pass`: NULL, or one whole number of
#' 1 or more, and only with parse = "testthat", which `params` holds by the
#' time it runs (the schema lists parse first). An exit code has no count to
#' match, so a count under "exit" is refused rather than ignored.
#' @noRd
command_expect_pass <- function(x, p, params) {
  if (is.null(x)) return(NULL)
  if (!is.numeric(x) || length(x) != 1L || is.na(x) || x < 1 || x != round(x) ||
      x > .Machine$integer.max) {
    gr_abort("`expect_pass` must be NULL or one whole number, 1 or more.",
             class = c("hr_bad_step", "gr_bad_setting"))
  }
  if (!identical(params$parse, "testthat")) {
    gr_abort(paste0("`expect_pass` needs parse = \"testthat\": it is matched against the PASS ",
                    "count of the summary line, and an exit code has none."),
             class = c("hr_expect_pass_exit", "hr_bad_step", "gr_bad_setting"))
  }
  as.integer(x)
}

#' The settings of a command step. The settings table reads the same
#' evidence from .gr_stage_evidence, and a test checks the two agree.
#' @noRd
.hr_command_schema <- hr_schema(
  hr_param("parse", "enum", default = "exit", choices = c("exit", "testthat"),
           help = "How the result is read: the exit code, or a testthat summary line.",
           cost_class = "local",
           evidence = ev_untested(paste0(
             "\"exit\" reads what every program reports; a choice, not a tuned value."))),
  hr_param("timeout", "number", default = 60, min = 1, max = 86400,
           help = "Seconds the program may run before it is stopped.",
           cost_class = "local", tier = "advanced",
           evidence = ev_untested(paste0(
             "A minute, enough for a small test file; set when the step was written, ",
             "not tuned."))),
  hr_param("held", "boolean", default = FALSE,
           help = "Whether the result is kept from the next step and left for the scorer.",
           cost_class = "none", tier = "advanced",
           evidence = ev_untested(paste0(
             "Off, so the result is visible to the steps after it; a choice for the ",
             "chain, not a tuned value."))),
  hr_param("expect_pass", "integer", default = NULL,
           help = "The exact PASS count a testthat run must report to pass, or NULL for none.",
           cost_class = "none", tier = "advanced",
           evidence = ev_untested(paste0(
             "NULL, so no count is read, as before the setting existed; an exact count stops ",
             "only a forger who does not know it.")),
           resolve = command_expect_pass))

#' The environment variables a command never sees, by name: a pattern list
#' matched without regard to case, and the names harnessr and the common
#' providers read in full. hr_options(command_hide_env =) adds patterns, and
#' a variable whose value is one of hr_options("api_headers") is hidden as
#' well (see command_hidden_env()).
#' @noRd
.hr_command_hidden_patterns <- c("_API_KEY$", "_TOKEN$", "_SECRET$", "_PASSWORD$", "_PAT$",
                                 "_SECRET_ACCESS_KEY$", "_SECRET_KEY$", "_PASSWD$",
                                 "_CREDENTIALS?$")

#' A value that holds a URL with a user and a password, such as
#' postgres://user:pass@host/db. Variables with such a value are hidden only
#' under hr_options(command_hide_url_credentials = TRUE).
#' @noRd
.hr_command_url_credentials <- "://[^/:@]+:[^@]+@"

#' @noRd
.hr_command_hidden_names <- c("OPENAI_API_KEY", "ANTHROPIC_API_KEY", "GOOGLE_API_KEY",
                              "GEMINI_API_KEY", "AZURE_OPENAI_API_KEY", "GITHUB_PAT",
                              "GITHUB_TOKEN", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN",
                              "HF_TOKEN")

#' The fewest characters an api_headers value needs before a variable that
#' holds it is hidden: the length mask_secrets() needs to mask a value.
#' @noRd
.hr_command_header_min <- 8L

#' The most of a command's output, in bytes, kept in its result.
#' @noRd
.hr_command_output_cap <- 65536L

#' The variables testthat reads to decide that it runs inside a coding agent,
#' when it prints a reporter without test names. A step that parses testthat
#' output unsets them for the call and puts them back after it.
#' @noRd
.hr_command_agent_markers <- c("AGENT", "CLAUDECODE", "GEMINI_CLI", "CURSOR_AGENT")

#' A step that runs a program
#'
#' `hr_step_command()` builds a step that runs one program you name, such as
#' `Rscript` on a test file, and reads its result as `"passed"` or
#' `"failed"`. Put it in a chain after the step that writes what it checks,
#' so a benchmark can count how often a draft passes.
#'
#' The command runs through base [system2()] with your own privileges.
#' Each element of `argv` is one argument: they are quoted for the shell,
#' never split on spaces, so a `;` or a `$` in an argument reaches the
#' program as it is written. There is no default command, and a command is
#' never taken from a model's reply or a skill's text: write `argv` yourself.
#' Nothing isolates the program: it can read and write what you can. It
#' inherits the session's environment variables except the ones that look
#' like credentials (see "Credentials" below); R options never reach it. The
#' step ends a program at its time limit, but processes it started in the
#' background, or that ignore the signal, can keep running on any platform;
#' on Windows, any process it started can.
#'
#' `parse` sets how the step reads the result:
#' \describe{
#'   \item{`"exit"`}{`"passed"` when the program exits with 0, else
#'     `"failed"`.}
#'   \item{`"testthat"`}{The last `[ FAIL n | WARN n | SKIP n | PASS n ]`
#'     line the program printed: `"failed"` when `FAIL` is above 0,
#'     `"passed"` when it is 0 and the program exits with 0. With no such
#'     line, or a summary of no failures and a non-zero exit, the status is
#'     `"error"`. The exit code alone is not read, since
#'     [testthat::test_file()] exits with 0 when a test fails unless it is
#'     given `stop_on_failure = TRUE`. Use a reporter that prints the
#'     summary line, such as the default, `"progress"` or `"check"`: under
#'     `"summary"` no such line is printed and the status is `"error"`.
#'     `stop_on_failure = TRUE` makes the exit code agree with the result.
#'     With `expect_pass`, `"passed"` also needs `PASS` equal to
#'     `expect_pass` and `WARN` and `SKIP` both 0; any other count is
#'     `"failed"`.}
#' }
#' A program stopped at `timeout` seconds is `"timeout"`, with the
#' degradation `"command_timeout"`, and a program that cannot be found is
#' `"error"`, as is a command too long for the system to start (128 KB on
#' Linux, 32 KB on Windows); `stderr` then says so. No warning from [system2()] reaches the caller. Ctrl+C while the
#' program runs is an interrupt of the call, as it is anywhere else in R, and
#' not a result of the program (on Windows it can still read as one).
#'
#' With `held = FALSE` the step returns its input, a list, with the result
#' in `$check`, so the next step can read it (a revise step, say). With
#' `held = TRUE` the next step must not see it: the step returns its input
#' unchanged, records the status as the signal `"command.<step>"` (see
#' [hr_signal()]), and attaches the result to the output as
#' `attr(output, "hr_held")`, a list named by step, which a scorer from
#' [hr_scorer()] reads. A held step must come last: [hr_chain()] refuses a
#' step that is not held after one that is, with class `hr_held_not_last`.
#'
#' In a benchmark the step notes the run in the trace as a local step,
#' `"step.command"`, with hashes of `argv`, of stdout and of stderr, the
#' result's `fingerprint`, never the output itself, and `hidden_env`, the
#' number of variables hidden from the program (never their names or values).
#' It sends no request, so it costs nothing.
#'
#' @section Result:
#' The result is a list of class `hr_command_result` (see Value). Besides
#' the status and the output it holds:
#' \describe{
#'   \item{`failures`}{A data frame with the columns `test`, `location` and
#'     `message`, one row per failure or error header testthat printed on
#'     stdout, such as `Failure ('test-sum.R:2:3'): adds up`, with the first
#'     line after the header as the message. The parse reads the headers
#'     the default, `"progress"` and `"check"` reporters print. Another
#'     format gives zero rows unless it prints the same headers, as the
#'     `"stop"` reporter does; the `"summary"` reporter's numbered headers
#'     and `parse = "exit"` give zero rows.}
#'   \item{`fingerprint`}{A hash of the status, the counts and the failing
#'     tests' names under `"testthat"`, or of the status and the exit code
#'     under `"exit"`. Timings and temporary paths in the output do not
#'     change it, so two runs that fail the same tests share it.}
#'   \item{`stderr_hash`}{A hash of stderr as the program printed it, before
#'     any masking.}
#' }
#' `fingerprint` and `stderr_hash` are hashes of output that can hold a
#' secret, so keep them out of prompts. To send a result to a model, such as
#' in a revise step, use [hr_command_digest()]: it leaves both out, masks
#' secrets whatever `mask_secrets` says, and fits a limit you set.
#'
#' @section Forging:
#' Both rules read what the program reports, so code the program loads, such
#' as a draft it runs with [source()], can set the result. Under `"exit"` a
#' draft that calls `quit(status = 0)` reads as `"passed"`. Under
#' `"testthat"` so does a draft that prints a summary line with no failures
#' and quits before any test runs, even with `stop_on_failure = TRUE`. The
#' failure headers come from stdout as well, so a draft can print false ones
#' or none. A held check keeps its result from later steps and its tests out
#' of their prompts, and the same forgery passes it.
#'
#' `expect_pass` narrows the gap and does not close it. A draft that prints
#' a summary line with a large `PASS` count fails it, but the count of a
#' test file can be guessed or read from the file, and a draft that prints
#' the right count passes. A floor in place of an exact count would add
#' nothing, since a forger prints a count above any floor. The step keeps
#' `expect_pass` out of its result, so a revise step that reads `$check`
#' does not learn it. Treat a `"passed"` from a program that loaded model
#' code as advisory: see "A check the code under test can forge" in
#' `vignette("evaluate")`.
#'
#' @section Credentials:
#' The child process inherits the session's environment variables except the
#' ones that look like credentials, which are unset for the call and put back
#' after it. A variable is hidden when its name ends in `_API_KEY`, `_TOKEN`,
#' `_SECRET`, `_PASSWORD`, `_PAT`, `_SECRET_ACCESS_KEY`, `_SECRET_KEY`,
#' `_PASSWD`, `_CREDENTIAL` or `_CREDENTIALS` (in any case), when
#' it is one of the provider variables `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`,
#' `GOOGLE_API_KEY`, `GEMINI_API_KEY`, `AZURE_OPENAI_API_KEY`, `GITHUB_PAT`,
#' `GITHUB_TOKEN`, `AWS_SECRET_ACCESS_KEY`, `AWS_SESSION_TOKEN` and
#' `HF_TOKEN`, when its name matches a regular expression in
#' `hr_options(command_hide_env =)`, or when its value is 8 characters or
#' longer and is one of the values of `hr_options(api_headers =)` or the key
#' set with `options(harnessr.api_key =)`, such as a gateway key read with
#' [Sys.getenv()]; a shorter value, such as `"true"`, is no credential and
#' hides nothing. With `hr_options(command_hide_url_credentials = TRUE)` a
#' variable whose value is a URL with a user and a password, such as
#' `DATABASE_URL=postgres://user:pass@host/db`, is hidden too. That switch is
#' off by default because a program that connects to a database through
#' such a variable stops working when it is on. The ending `_CREDENTIALS`
#' also hides `GOOGLE_APPLICATION_CREDENTIALS`, the path to the key file that
#' gcloud and the Google client libraries need.
#' A program that needs one of these variables cannot read it; pass what it
#' needs another way, or name it in `hr_options(command_env_keep =)`.
#'
#' `hr_options(command_env_keep =)` turns the rule around: the program sees
#' only the variables the list keeps, and every other one is hidden for the
#' call and put back after it. Each entry is a regular expression matched
#' against the whole name, such as `"PATH"` or `"LC_.*"`, with regard to case
#' except on Windows. The list wins over the name endings above,
#' `command_hide_env` and `command_hide_url_credentials`: the program sees a
#' variable the list keeps even when one of those rules would hide it.
#' A provider variable, or one that holds an `api_headers` value or the
#' `harnessr.api_key` key, is shown only when an entry is its name itself.
#' [hr_options()] gives a starting list.
#'
#' When any variable is hidden, the program also gets `R_ENVIRON_USER` and
#' `R_PROFILE_USER` pointing at an empty file, so a child R does not read
#' `~/.Renviron` or `~/.Rprofile` and set a hidden variable again, and
#' `R_LIBS` set to this session's library paths, so it still finds the
#' packages an `R_LIBS_USER` in `~/.Renviron` pointed at. These three are
#' added even under `command_env_keep`. With `parse = "testthat"` the
#' variables testthat reads to detect a coding agent (`AGENT`, `CLAUDECODE`,
#' `GEMINI_CLI`, `CURSOR_AGENT`) are unset for the call, since under them
#' testthat prints failures without test names.
#'
#' With `hr_options(command_temp_home = TRUE)` the program gets `HOME` (and
#' `USERPROFILE` on Windows) set to an empty folder made for the call and
#' removed after it, whether or not the list keeps them, so it does not read
#' your configuration files and stored logins.
#'
#' Hiding goes by name and by value, so it misses a credential named another
#' way, such as `DB_PASS`; add a pattern to `command_hide_env` for it. A
#' variable that names a file holding a secret, such as
#' `DB_PASSWORD_FILE=/home/me/.db-pass`, holds a path, so no rule hides it,
#' and the program can read the file. `command_temp_home = TRUE` points `HOME`
#' at an empty folder, so a program that looks in `~` for configuration or
#' logins, such as `~/.pgpass`, finds nothing, but it can still read the files
#' under your real home by their full path.
#'
#' An element of `argv` that equals the value of a credential variable is
#' replaced with `<masked>` in the result's `argv`, and the
#' trace hashes it that way, whatever `mask_secrets` says. The program gets
#' the value as written. A credential inside a longer argument, such as
#' `--token=<value>`, is not replaced.
#'
#' With `hr_options(mask_secrets = TRUE)` the `stdout`, `stderr` and
#' `failures` kept in the result have key-shaped strings replaced with
#' `<masked>`, and the step records how many it replaced in stdout and stderr
#' in the trace as `masked`. The values of the credential variables are masked
#' as well, those `command_env_keep` shows to the program included, and each line of 8 characters or more of
#' a value that spans lines, such as a PEM key; a variable hidden only because
#' `command_env_keep` does not keep it, such as `HOME`, is not. The hashes of
#' the output, and the fingerprint, are taken before masking. Masking matches
#' the exact text of a
#' value or a key shape: a key the program prints changed, such as base64
#' encoded, URL encoded or split across lines, is not masked. The masked
#' output is what the step passes on in `$check`, so a later step that builds
#' a prompt from it sends the masked text. [hr_options()] lists the shapes
#' masked. Neither setting confines the program: it still runs with your
#' permissions and can read your files. Hiding and masking are not a security
#' boundary, and a check that loads model code in the process that reports
#' its result is advisory against a deliberate forger.
#'
#' @param name The step's name, one string.
#' @param argv The command: a character vector whose first element is the
#'   program and the rest its arguments, or a function of `(input, ctx)` that
#'   returns one, such as a vector that names a file the step before it
#'   wrote.
#' @param parse How the step reads the result: `"exit"` or `"testthat"`.
#' @param timeout Seconds the program may run before it is stopped, from 1
#'   to 86400.
#' @param held Whether the result is kept from the steps after this one and
#'   left for the scorer.
#' @param wd The folder the program runs in, or `NULL` for the current one.
#'   The step sets the working directory back afterwards.
#' @param expect_pass The exact `PASS` count a testthat run must report to
#'   pass, or `NULL` for none. Only with `parse = "testthat"`: under `"exit"`
#'   a count is refused with an error of class `hr_expect_pass_exit`.
#' @return A step (see [hr_step()]) of class
#'   `c("hr_step_command", "hr_step", "function")` with the settings
#'   `parse`, `timeout`, `held` and `expect_pass`, which [hr_set()] and
#'   [hr_sweep()] change
#'   by path, as `"check.timeout"`. The result it records is a list of class
#'   `hr_command_result`: `name`, `argv`, `status`, `exit` (the exit code, or
#'   `NA`), `seconds`, `degradation` (`NA` unless timed out), `counts` (for
#'   `"testthat"`: `fail`, `warn`, `skip` and `pass`, else `NULL`),
#'   `failures`, `stdout` and `stderr`, each cut to its last 64 KB,
#'   `stdout_cut` and `stderr_cut` (whether it was), `fingerprint` and
#'   `stderr_hash` (see "Result").
#' @seealso [hr_command_digest()] to send a result to a model, [hr_step()],
#'   [hr_chain()], [hr_scorer()],
#'   `vignette("evaluate")`, section "Checks that run a program"
#' @family harness
#' @export
#' @examples
#' rscript <- file.path(R.home("bin"), "Rscript")
#' check <- hr_step_command("check", c(rscript, "-e", "quit(status = 0)"))
#' check(list(draft = "x"), list())$check$status
#'
#' # The command can depend on the step's input.
#' f <- tempfile(fileext = ".R")
#' writeLines("stopifnot(1 + 1 == 2)", f)
#' run_file <- hr_step_command("run", function(input, ctx) c(rscript, input$file))
#' run_file(list(file = f), list())$check$status
#'
#' # Held back from later steps, for the scorer.
#' ref <- hr_reference(list(q1 = "f"), labels = "passed", cluster = "a", split = "test")
#' chain <- hr_chain(
#'   draft = hr_step("draft", function(input, ctx) list(item = input)),
#'   check = hr_step_command("check", c(rscript, "-e", "quit(status = 1)"),
#'                           held = TRUE),
#'   name = "held")
#' passes <- hr_scorer(function(item, output, label) {
#'   s <- attr(output, "hr_held")$check$status
#'   list(correct = identical(s, label), outcome = s, failure_kind = NA)
#' }, name = "passes")
#' bench <- hr_benchmark(chain, ref, runs = 5, client = NULL, scorer = passes)
#' table(bench$outcome)
#' unlink(f)
hr_step_command <- function(name, argv, parse = c("exit", "testthat"), timeout = 60,
                            held = FALSE, wd = NULL, expect_pass = NULL) {
  plain_args()
  if (missing(name) || !is_bench_string(name)) {
    gr_abort("`name` must be one non-blank string.", class = c("hr_bad_step", "gr_bad_setting"))
  }
  what <- sprintf("Command step '%s'", name)
  if (missing(argv)) {
    gr_abort(sprintf("%s needs `argv`: the program and its arguments. There is no default.",
                     what), class = c("hr_bad_step", "gr_bad_setting"))
  }
  if (!is.function(argv)) argv <- command_check_argv(argv, what)
  if (!is.null(wd) && !is_bench_string(wd)) {
    gr_abort(sprintf("%s: `wd` must be NULL or one folder.", what),
             class = c("hr_bad_step", "gr_bad_setting"))
  }
  params <- list()
  # The value the step uses is recorded, so `parse = c("exit", "testthat")`
  # is "exit" and "test" is "testthat"; a value that matches no choice is
  # left for the schema to refuse.
  if (!missing(parse)) params$parse <- tryCatch(match.arg(parse), error = function(e) parse)
  if (!missing(timeout)) params$timeout <- timeout
  if (!missing(held)) params$held <- held
  # Given as NULL is the default, and keeps the step's settings as they were.
  if (!is.null(expect_pass)) params$expect_pass <- expect_pass
  build <- command_build(name, argv, wd)
  step <- hr_step(name, build = build, params = params, schema = .hr_command_schema,
                  version = "0.1.0")
  class(step) <- c("hr_step_command", class(step))
  step
}

#' The `build` function of a command step: the step's function from its
#' settings, with the command and folder it was given.
#' @noRd
command_build <- function(name, argv, wd) {
  force(name)
  force(argv)
  force(wd)
  function(p) {
    force(p)
    function(input, ctx) {
      ctx <- if (is.list(ctx)) ctx else list()
      step <- if (is_bench_string(ctx[["step"]])) ctx[["step"]] else name
      what <- sprintf("Command step '%s'", step)
      args <- if (is.function(argv)) command_check_argv(argv(input, ctx), what) else argv
      res <- command_exec(step, args, p$parse, p$timeout, wd, p$expect_pass)
      trace <- ctx[["trace"]]
      note <- list(
        name = step, argv_hash = hr_hash(res$argv), exit = res$exit, status = res$status,
        seconds = res$seconds, degradation = res$degradation,
        stdout_hash = res$stdout_hash, stderr_hash = res$stderr_hash,
        fingerprint = res$fingerprint, hidden_env = res$hidden_env)
      if (!is.null(res$masked)) note$masked <- res$masked
      trace_note(trace, "step.command", note)
      res$stdout_hash <- NULL
      res$hidden_env <- NULL
      res$masked <- NULL
      if (isTRUE(p$held)) {
        if (is.null(input)) {
          gr_abort(sprintf("%s is held, so it passes its input on, but its input is NULL.",
                           what), class = "hr_bad_step")
        }
        hr_signal(paste0("command.", step), res$status, trace = trace,
                  item_id = as_chr1(ctx[["item_id"]], NA_character_))
        held <- attr(input, "hr_held", exact = TRUE)
        if (!is.list(held)) held <- list()
        held[[step]] <- res
        attr(input, "hr_held") <- held
        return(input)
      }
      if (!is.list(input)) {
        gr_abort(sprintf(paste0("%s returns its input with the result in `$check`, so its ",
                                "input must be a list; it is %s."), what, class(input)[1]),
                 class = "hr_bad_step")
      }
      input["check"] <- list(res)
      input
    }
  }
}

#' Check a command: a character vector, at least one element, none NA or
#' empty.
#' @noRd
command_check_argv <- function(argv, what) {
  if (!is.character(argv) || !length(argv) || anyNA(argv) || !nzchar(argv[[1]])) {
    gr_abort(sprintf(paste0("%s: `argv` must be a character vector with the program first ",
                            "and no NA, or a function of (input, ctx) that returns one."), what),
             class = c("hr_bad_step", "gr_bad_setting"))
  }
  unname(argv)
}

#' Run a command and read its result. The variables that look like
#' credentials are unset for the call (and HOME pointed at an empty folder
#' when asked), the working directory set and put back, and system2()'s
#' warnings about a time limit or a failed start are turned into statuses.
#' @noRd
command_exec <- function(name, argv, parse, timeout, wd, expect_pass = NULL) {
  out <- tempfile("hr-cmd-out-")
  err <- tempfile("hr-cmd-err-")
  on.exit(unlink(c(out, err)), add = TRUE)
  started <- proc.time()[["elapsed"]]
  hidden <- command_hidden_env()
  # Every credential is masked, one the program may see too. A variable the
  # keep list hides, such as HOME, is no secret, and masking its value would
  # blank ordinary paths in the output.
  secrets <- unname(attr(hidden, "credentials"))
  mask_values <- command_mask_values(secrets)
  hidden <- c(hidden)
  mask <- isTRUE(hr_options("mask_secrets"))
  testthat <- identical(parse, "testthat")
  result <- function(status, exit, stdout = "", stderr = "", counts = NULL) {
    # The hashes are of what the program printed, before any masking, and so
    # are the failures the fingerprint reads.
    hash <- hr_hash(stdout)
    err_hash <- hr_hash(stderr)
    failures <- if (testthat) command_testthat_failures(stdout) else command_no_failures()
    fingerprint <- if (testthat) hr_hash(list(status, counts, failures$test))
                   else hr_hash(list(status, exit))
    masked <- NULL
    if (mask) {
      m_out <- mask_secrets(stdout, values = mask_values)
      m_err <- mask_secrets(stderr, values = mask_values)
      stdout <- m_out$text
      stderr <- m_err$text
      masked <- m_out$n + m_err$n
      for (col in names(failures)) {
        failures[[col]] <- mask_secrets(failures[[col]], values = mask_values)$text
      }
    }
    structure(list(
      name = name, argv = command_mask_argv(argv, secrets), status = status, exit = exit,
      seconds = round(proc.time()[["elapsed"]] - started, 3),
      degradation = if (identical(status, "timeout")) .hr_degradation_codes[["command_timeout"]]
                    else NA_character_,
      counts = counts, failures = failures,
      stdout = command_tail(stdout), stderr = command_tail(stderr),
      stdout_cut = command_over(stdout), stderr_cut = command_over(stderr),
      fingerprint = fingerprint, stderr_hash = err_hash,
      stdout_hash = hash, hidden_env = length(hidden), masked = masked),
      class = "hr_command_result")
  }
  if (!is.null(wd) && !dir.exists(wd)) {
    return(result("error", NA_integer_, stderr = sprintf("The folder '%s' does not exist.", wd)))
  }
  # The folder is set first, so a program named by a path relative to `wd`
  # (as "./run.sh") is looked up there.
  if (!is.null(wd)) {
    old <- setwd(wd)
    on.exit(setwd(old), add = TRUE)
  }
  if (!nzchar(find_program(argv[[1]]))) {
    return(result("error", NA_integer_,
                  stderr = sprintf("The program '%s' was not found.", argv[[1]])))
  }
  if (length(hidden)) {
    Sys.unsetenv(names(hidden))
    on.exit(do.call(Sys.setenv, as.list(hidden)), add = TRUE)
    # A child R reads ~/.Renviron and ~/.Rprofile at start-up, which can set
    # the very variables hidden above. Both point at an empty file for the
    # call; R_LIBS carries this session's library paths, since an
    # R_LIBS_USER set in ~/.Renviron would otherwise be lost.
    empty <- tempfile("hr-cmd-renviron-")
    file.create(empty)
    startup <- command_env_set(c(
      R_ENVIRON_USER = empty, R_PROFILE_USER = empty,
      R_LIBS = paste(.libPaths(), collapse = .Platform$path.sep)))
    # Run before the hidden variables are put back (after = FALSE): when
    # one of the three was hidden, `startup` has it unset, and putting the
    # hidden ones back first would have it unset again here.
    on.exit({
      command_env_restore(startup)
      unlink(empty)
    }, add = TRUE, after = FALSE)
  }
  if (testthat) {
    # testthat switches to a reporter without test names when it sees one of
    # these, as it does when the session runs inside a coding agent.
    markers <- command_env_set(unset = .hr_command_agent_markers)
    # after = FALSE for the same reason: a marker can be a hidden variable.
    on.exit(command_env_restore(markers), add = TRUE, after = FALSE)
  }
  if (isTRUE(hr_options("command_temp_home"))) {
    home <- tempfile("hr-cmd-home-")
    dir.create(home)
    vars <- command_home_vars()
    before <- Sys.getenv(vars, unset = NA, names = TRUE)
    do.call(Sys.setenv, as.list(stats::setNames(rep(home, length(vars)), vars)))
    # Run before the hidden variables are put back (after = FALSE): when the
    # keep list hid HOME, `before` has it unset, and putting HOME back first
    # would have it unset again here.
    on.exit({
      set <- before[!is.na(before)]
      if (length(set)) do.call(Sys.setenv, as.list(set))
      if (any(is.na(before))) Sys.unsetenv(names(before)[is.na(before)])
      unlink(home, recursive = TRUE)
    }, add = TRUE, after = FALSE)
  }
  timed_out <- FALSE
  # In a terminal the program is in the foreground while R waits for it, so
  # Ctrl+C reaches the program and not R. The shell that starts it notes one in
  # a file: the exit code cannot tell, since a program may itself exit with 2.
  run <- argv
  noted <- tempfile("hr-cmd-int-")
  on.exit(unlink(noted), add = TRUE)
  if (.Platform$OS.type == "unix") {
    run <- c("/bin/sh", "-c", "trap ': > \"$0\"' INT; \"$@\"; exit $?", noted, argv)
  }
  # system2() quotes the program itself; the arguments are quoted here, as
  # it passes them to the shell as they are.
  exit <- withCallingHandlers(
    tryCatch(run_program(run[[1]], shell_arg(run[-1]), stdout = out, stderr = err,
                     timeout = timeout),
             error = function(e) NA_integer_),
    warning = function(w) {
      if (grepl("timed out", conditionMessage(w), fixed = TRUE)) timed_out <<- TRUE
      invokeRestart("muffleWarning")
    })
  exit <- as.integer(exit)[1]
  # 127 is also what R gives for a command the system did not start. The shell
  # makes the output file as it starts, so without that file none did. Windows
  # has no shell there, and takes no line of more than 32767 characters.
  line <- sum(nchar(shQuote(run), "bytes") + 1)
  if (identical(exit, 127L) && !timed_out &&
      (if (.Platform$OS.type == "windows") line > 32767 else !file.exists(out))) {
    return(result("error", NA_integer_, stderr = sprintf(paste(
      "The command could not be started: it is %.0f bytes long, and a system takes only so much",
      "(Linux 128 KB, Windows 32 KB)."), line)))
  }
  # R ends a program at the limit with 124, and says so in the session's
  # language. A program may exit with it too, before the limit.
  over <- timed_out ||
    (identical(exit, 124L) && proc.time()[["elapsed"]] - started >= floor(timeout))
  # At the time limit R ends the program with the same signal.
  if (file.exists(noted) && !over) command_interrupt()
  stdout <- command_read(out)
  stderr <- command_read(err)
  if (over) {
    return(result("timeout", exit, stdout, stderr))
  }
  if (is.na(exit)) return(result("error", exit, stdout, stderr))
  if (identical(parse, "testthat")) {
    counts <- command_testthat_counts(stdout)
    status <- if (is.null(counts) || anyNA(unlist(counts))) "error"
              else if (counts[["fail"]] > 0L) "failed"
              else if (exit == 0L) "passed" else "error"
    # With a count to expect, a pass also needs exactly that many passing
    # expectations and nothing warned or skipped.
    if (identical(status, "passed") && !is.null(expect_pass) &&
        (counts[["pass"]] != expect_pass || counts[["warn"]] > 0L ||
         counts[["skip"]] > 0L)) {
      status <- "failed"
    }
    return(result(status, exit, stdout, stderr, counts = counts))
  }
  result(if (exit == 0L) "passed" else "failed", exit, stdout, stderr)
}

#' Stop as R does on Ctrl+C: a handler for an interrupt takes it, and with
#' none the call ends at the top level.
#' @noRd
command_interrupt <- function() {
  signalCondition(structure(class = c("interrupt", "condition"),
                            list(message = "", call = NULL)))
  invokeRestart("abort")
}

#' The strings to mask for the hidden values: each value, and each line of a
#' value that spans lines, as printed and without its outer spaces. A failure
#' message holds only the first line of what a test printed, and a 64 KB cut
#' can start inside a value, so the whole value would not match there.
#' mask_secrets() skips any string under 8 characters.
#' @noRd
command_mask_values <- function(secrets) {
  secrets <- as.character(secrets)
  secrets <- secrets[!is.na(secrets) & nzchar(secrets)]
  multi <- secrets[grepl("[\r\n]", secrets, useBytes = TRUE)]
  if (!length(multi)) return(secrets)
  lines <- unlist(strsplit(multi, "\r\n|\r|\n", perl = TRUE, useBytes = TRUE),
                  use.names = FALSE)
  unique(c(secrets, lines, trimws(lines)))
}

#' A command with each argument that equals the value of a variable hidden
#' as a credential replaced with the marker, as the result and the trace
#' keep it. The program itself gets the arguments as written.
#' @noRd
command_mask_argv <- function(argv, secrets) {
  secrets <- secrets[!is.na(secrets) & nzchar(secrets)]
  if (length(secrets)) argv[argv %in% secrets] <- .hr_secret_marker
  argv
}

#' The environment variables a command is not shown, as a named character
#' vector of their values. A variable is a credential when its name matches
#' .hr_command_hidden_patterns or the patterns of
#' hr_options("command_hide_env"), when it is named in
#' .hr_command_hidden_names, when its value is one of hr_options("api_headers")
#' or the key set with options(harnessr.api_key) and at least
#' .hr_command_header_min bytes long, or, under
#' hr_options(command_hide_url_credentials = TRUE), when its value matches
#' .hr_command_url_credentials. With hr_options("command_env_keep") NULL the
#' credentials are hidden. With a keep list, every variable it does not keep
#' is hidden, and a kept variable is still hidden when it is one of
#' harnessr's own (a provider name or a key value) and the list does not
#' name it exactly. The attribute "secret" says which of the hidden values
#' are credentials, and "credentials" holds every credential, the ones a keep
#' list shows to the program included: those are masked in its output and
#' looked for in requests.
#' `windows` sets the case rule of the keep list: names are matched with
#' regard to case, except on Windows, where variable names ignore case.
#' @noRd
command_hidden_env <- function(windows = .Platform$OS.type == "windows") {
  env <- Sys.getenv()
  env <- stats::setNames(as.character(env), names(env))
  if (!length(env)) {
    return(structure(character(0), secret = logical(0), credentials = character(0)))
  }
  nm <- names(env)
  pats <- c(.hr_command_hidden_patterns, as.character(hr_options("command_hide_env")))
  by_pattern <- rep(FALSE, length(nm))
  for (p in pats) by_pattern <- by_pattern | grepl(p, nm, ignore.case = TRUE, perl = TRUE)
  if (isTRUE(hr_options("command_hide_url_credentials"))) {
    by_pattern <- by_pattern |
      grepl(.hr_command_url_credentials, env, perl = TRUE, useBytes = TRUE)
  }
  own <- nm %in% .hr_command_hidden_names
  headers <- unlist(hr_options("api_headers") %||% list(), use.names = FALSE)
  # The key harnessr sends, set from a variable of any name; OPENAI_API_KEY
  # is hidden by its name above.
  key <- tryCatch(trimws(as_chr1(getOption("harnessr.api_key", ""), "")),
                  error = function(e) "")
  values <- c(as.character(headers), key)
  # A short header value, such as "true" or a team name, is no credential,
  # and a variable that happens to hold it stays visible. Counted in bytes:
  # a value that is not valid UTF-8 has no count in characters.
  values <- values[!is.na(values) & nchar(values, type = "bytes") >= .hr_command_header_min]
  if (length(values)) own <- own | (env %in% values & nzchar(env))
  secret <- own | by_pattern
  keep <- hr_options("command_env_keep")
  hit <- if (is.null(keep)) {
    secret
  } else {
    kept <- command_env_kept(nm, keep, windows)
    exact <- if (windows) toupper(nm) %in% toupper(keep) else nm %in% keep
    !kept | (own & !exact)
  }
  structure(env[hit], secret = secret[hit], credentials = env[secret])
}

#' The variables command_temp_home points at the empty folder: HOME, and
#' USERPROFILE as well on Windows, where programs look there for the user's
#' folder.
#' @noRd
command_home_vars <- function(windows = .Platform$OS.type == "windows") {
  c("HOME", if (windows) "USERPROFILE")
}

#' Set and unset environment variables for a command, returning what they
#' were before, for command_env_restore().
#' @noRd
command_env_set <- function(set = character(0), unset = character(0)) {
  vars <- unique(c(names(set), unset))
  before <- Sys.getenv(vars, unset = NA, names = TRUE)
  if (length(unset)) Sys.unsetenv(unset)
  if (length(set)) do.call(Sys.setenv, as.list(set))
  before
}

#' Put back the variables command_env_set() changed: the ones that were set
#' get their old values, the others are unset again.
#' @noRd
command_env_restore <- function(before) {
  was <- before[!is.na(before)]
  if (length(was)) do.call(Sys.setenv, as.list(was))
  gone <- names(before)[is.na(before)]
  if (length(gone)) Sys.unsetenv(gone)
  invisible(NULL)
}

#' Which variable names a keep list keeps: each entry is a Perl regular
#' expression matched against the whole name, as if it began with ^ and
#' ended with $, with regard to case except on Windows.
#' @noRd
command_env_kept <- function(nm, keep, windows = .Platform$OS.type == "windows") {
  kept <- rep(FALSE, length(nm))
  for (k in keep) {
    kept <- kept | grepl(paste0("^(?:", k, ")$"), nm, perl = TRUE, ignore.case = windows)
  }
  kept
}

#' A file's text, or "" when it is missing; a nul byte is dropped. On Windows
#' a program ends its lines with a carriage return and a newline; the pair is
#' read as a newline, so the same output reads, parses and hashes alike there.
#' @noRd
command_read <- function(path, windows = .Platform$OS.type == "windows") {
  n <- file.size(path)
  if (is.na(n) || n == 0) return("")
  b <- readBin(path, "raw", n)
  if (windows) b <- b[!(b == as.raw(13L) & c(b[-1L], as.raw(0L)) == as.raw(10L))]
  # A command may print bytes that are not UTF-8 (a Latin-1 source file, a
  # binary); they are replaced, so the text can be saved as JSON and sent.
  repair_utf8(rawToChar(b[b != as.raw(0L)]))
}

#' Whether a command's output is longer than what a result keeps of it.
#' @noRd
command_over <- function(x) nchar(x, type = "bytes") > .hr_command_output_cap

#' The last 64 KB of a command's output.
#' @noRd
command_tail <- function(x) {
  if (!command_over(x)) return(x)
  x <- rawToChar(utils::tail(charToRaw(x), .hr_command_output_cap))
  iconv(x, "UTF-8", "UTF-8", sub = "")
}

#' Text as valid UTF-8 for the parsers and the digest. Text whose declared
#' encoding is latin1 is converted first, so its characters are kept: a
#' result built by hand or loaded from a file can carry one, and
#' repair_utf8() looks only at the bytes. Every other byte that is not UTF-8
#' is then replaced with U+FFFD. enc2utf8() is not used on unmarked text: in
#' a C locale it writes a bad byte out as the text "<e9>".
#' @noRd
command_utf8 <- function(x) {
  if (!is.character(x)) return(x)
  marked <- !is.na(x) & Encoding(x) == "latin1"
  if (any(marked)) x[marked] <- enc2utf8(x[marked])
  repair_utf8(x)
}

#' Text without the terminal's colour and style codes (ANSI escape
#' sequences). testthat colours its summary when the terminal or the
#' environment asks for colour, as on GitHub Actions, and "PASS" printed
#' between codes did not match the summary line, so a passing run read as
#' one that ended in an error. Bytes that are not UTF-8 are replaced first
#' (command_utf8()): a step repairs what it captures, but text from elsewhere,
#' such as a result saved by an earlier version, stopped gsub() with "input
#' string 1 is invalid UTF-8".
#' @noRd
strip_ansi <- function(text) {
  text <- command_utf8(text)
  text <- gsub("\033\\[[0-9;?]*[ -/]*[@-~]", "", text, perl = TRUE)
  # The bytes are UTF-8 by now. Said so, or a system that counts the characters
  # of unmarked text otherwise cuts a match out at the wrong place.
  if (is.character(text)) Encoding(text) <- "UTF-8"
  text
}

#' The counts on the last testthat summary line of a command's output, or
#' NULL when there is none.
#' @noRd
command_testthat_counts <- function(text) {
  text <- strip_ansi(text)
  pat <- "\\[ FAIL ([0-9]+) \\| WARN ([0-9]+) \\| SKIP ([0-9]+) \\| PASS ([0-9]+) \\]"
  hits <- regmatches(text, gregexpr(pat, text))[[1]]
  if (!length(hits)) return(NULL)
  # A count too large for an integer becomes NA, which the caller reads as
  # "error"; text a program prints never makes the step fail with an error.
  n <- suppressWarnings(as.integer(regmatches(hits[length(hits)],
                                              gregexpr("[0-9]+", hits[length(hits)]))[[1]]))
  list(fail = n[1], warn = n[2], skip = n[3], pass = n[4])
}

#' The failures a testthat run printed, as a data frame with the columns
#' `test`, `location` and `message`: one row per failure or error header,
#' such as "Failure ('test-x.R:2:3'): adds up", with the first line after it
#' as the message. The default, progress and check reporters print these
#' headers: the default and check reporters between rules of U+2500 (box
#' drawing), or of hyphens without UTF-8, and the progress reporter bare. The
#' progress reporter prints each failure twice, so when the output has a
#' "Failed tests" heading only the headers after the last one are read. The
#' stop reporter prints the same headers and parses to the same rows. Another
#' format, such as the summary reporter's numbered headers, gives zero rows.
#' The headers are text on stdout, so the program can print false ones.
#' testthat's reporter for coding agents prints "FAILURE: 'test-x.R:2:3'"
#' followed by hyphens, with no test name; those rows have `test` NA.
#' @noRd
command_testthat_failures <- function(text) {
  text <- strip_ansi(text)
  if (!is.character(text) || length(text) != 1L || is.na(text) || !nzchar(text)) {
    return(command_no_failures())
  }
  text <- iconv(text, "UTF-8", "UTF-8", sub = "")
  if (is.na(text)) return(command_no_failures())
  lines <- strsplit(text, "\r\n|\r|\n", perl = TRUE)[[1]]
  lines <- gsub("\033\\[[0-9;]*[A-Za-z]", "", lines, perl = TRUE)
  rule <- "(?:\u2500|\u2550|-|=)"
  section <- grep(paste0("^", rule, "{2} Failed tests"), lines, perl = TRUE)
  if (length(section)) lines <- lines[-seq_len(section[length(section)])]
  header <- "^(?:(\u2500\u2500|--) )?(?:Failure|Error) \\('([^']*)'\\): (.*)$"
  # A rule line, or a heading between rules such as "== Skipped tests ==".
  # A message that starts with two hyphens, as "-- note", is neither.
  ruled <- paste0("^", rule, "{3,}$|^", rule, "{2} .*", rule, "{3,}$")
  agent <- "^(?:FAILURE|ERROR): '([^']*)' -+$"
  at <- grep(header, lines, perl = TRUE)
  at_agent <- grep(agent, lines, perl = TRUE)
  if (!length(at) && !length(at_agent)) return(command_no_failures())
  parts <- regmatches(lines[at], regexec(header, lines[at], perl = TRUE))
  # Only a header that opens with a rule closes with one; the progress
  # reporter's bare header ends with the test name, which can end in " -".
  test <- vapply(parts, `[`, "", 4L)
  open <- nzchar(vapply(parts, `[`, "", 2L))
  test[open] <- sub(" (?:\u2500+|-+)$", "", test[open], perl = TRUE)
  location <- vapply(parts, `[`, "", 3L)
  if (length(at_agent)) {
    agent_parts <- regmatches(lines[at_agent], regexec(agent, lines[at_agent], perl = TRUE))
    test <- c(test, rep(NA_character_, length(at_agent)))
    location <- c(location, vapply(agent_parts, `[`, "", 2L))
    at <- c(at, at_agent)
    ord <- order(at)
    at <- at[ord]
    test <- test[ord]
    location <- location[ord]
  }
  is_header <- function(x) grepl(header, x, perl = TRUE) || grepl(agent, x, perl = TRUE)
  message <- vapply(at, function(i) {
    nxt <- lines[seq_len(length(lines) - i) + i]
    nxt <- nxt[nzchar(trimws(nxt))]
    if (!length(nxt) || is_header(nxt[1]) || grepl(ruled, nxt[1], perl = TRUE)) {
      return(NA_character_)
    }
    trimws(nxt[1])
  }, character(1))
  data.frame(test = test, location = location,
             message = message, stringsAsFactors = FALSE)
}

#' A failures table with no rows.
#' @noRd
command_no_failures <- function() {
  data.frame(test = character(0), location = character(0), message = character(0),
             stringsAsFactors = FALSE)
}

#' A command result as text for a prompt
#'
#' `hr_command_digest()` turns the result of a step from [hr_step_command()]
#' into a short text a revise step can send to a model in place of the raw
#' output: the status, the testthat counts, one line per failure as
#' `test (location): message`, then the end of the output cut to fit
#' `max_chars`.
#'
#' The digest masks secrets whatever `hr_options(mask_secrets =)` says: the
#' values of the credential variables, of 8 characters or more and whether or
#' not `command_env_keep` shows them to a program, each line of 8 characters or more of a value that
#' spans lines, and the key shapes [hr_options()] lists are replaced with
#' `<masked>` before anything is cut, so a cut never leaves part of a secret
#' behind. If a step kept only the last 64 KB of a stream, the
#' digest drops that stream's first line, which the cut may have split. The
#' values are read from the session's environment variables when the digest
#' is made, so make it in the session that ran the step.
#'
#' The digest leaves out the result's `argv`, `fingerprint` and
#' `stderr_hash`, since a hash of output that held a secret is no
#' safer in a prompt than the output, and it never holds the step's
#' `expect_pass`. The output is stdout then stderr, joined with no label
#' between them, so R's error messages, which go to stderr, come last. Lines
#' that do not fit are dropped whole: failures past the limit are counted in
#' one line, and the output keeps its last lines, so stdout goes first. Its
#' content is what the program printed, so a draft under test can write the
#' failures and output it shows (see "Forging" in [hr_step_command()]).
#'
#' @param x A command result: `$check` of a visible step's output, or an
#'   element of `attr(output, "hr_held")`.
#' @param max_chars The most characters the digest may hold, a whole number
#'   of 100 or more.
#' @return One string of at most `max_chars` characters, its lines joined
#'   with `"\n"`.
#' @seealso [hr_step_command()],
#'   `vignette("core")`, section "A check that runs a program"
#' @family harness
#' @export
#' @examples
#' rscript <- file.path(R.home("bin"), "Rscript")
#' check <- hr_step_command("check", c(rscript, "-e",
#'   "cat(sprintf('quarter %d checked\\n', 1:4), sep = ''); stop('total is 44, not 45')"))
#' res <- check(list(draft = "x"), list())$check
#' cat(hr_command_digest(res))
#'
#' # A small limit keeps the status and the last lines of the output.
#' cat(hr_command_digest(res, max_chars = 100))
hr_command_digest <- function(x, max_chars = 2000) {
  plain_args()
  if (!inherits(x, "hr_command_result")) {
    gr_abort(paste0("`x` must be a command result, such as `$check` of a step from ",
                    "hr_step_command()."), class = "gr_bad_setting")
  }
  if (!is.numeric(max_chars) || length(max_chars) != 1L || is.na(max_chars) ||
      max_chars < 100 || max_chars != round(max_chars)) {
    gr_abort("`max_chars` must be one whole number, 100 or more.", class = "gr_bad_setting")
  }
  hidden <- command_hidden_env()
  secrets <- command_mask_values(unname(attr(hidden, "credentials")))
  clean <- function(t) {
    t <- as.character(t)
    t[is.na(t)] <- ""
    t <- command_utf8(t)
    mask_secrets(t, values = secrets)$text
  }
  status <- sprintf("status: %s", clean(as_chr1(x$status, "unknown")))
  if (!is.null(x$exit) && length(x$exit) == 1L && !is.na(x$exit)) {
    status <- sprintf("%s (exit code %d)", status, as.integer(x$exit))
  }
  head <- status
  n <- x$counts
  if (is.list(n) && all(c("fail", "warn", "skip", "pass") %in% names(n))) {
    head <- c(head, sprintf("counts: FAIL %s | WARN %s | SKIP %s | PASS %s",
                            n$fail, n$warn, n$skip, n$pass))
  }
  f <- x$failures
  fail_lines <- character(0)
  if (is.data.frame(f) && nrow(f) && all(c("test", "location", "message") %in% names(f))) {
    test <- clean(f$test)
    loc <- clean(f$location)
    msg <- clean(f$message)
    fail_lines <- paste0(test, ifelse(nzchar(loc), paste0(" (", loc, ")"), ""),
                         ifelse(nzchar(msg), paste0(": ", msg), ""))
  }
  used <- function(lines) sum(nchar(lines)) + max(length(lines) - 1L, 0L)
  out <- head
  if (used(out) > max_chars) return(substr(out[1], 1L, max_chars))
  if (length(fail_lines)) {
    out <- c(out, "failures:")
    kept <- 0L
    for (i in seq_along(fail_lines)) {
      rest <- length(fail_lines) - i
      more <- if (rest) sprintf("(%d more failures)", rest) else character(0)
      if (used(c(out, fail_lines[i], more)) > max_chars) break
      out <- c(out, fail_lines[i])
      kept <- i
    }
    if (kept < length(fail_lines)) {
      more <- sprintf("(%d more failures)", length(fail_lines) - kept)
      # With no failure under it the header is no use: the count goes in its
      # place when there is no room for both.
      tries <- list(c(out, more), if (kept) out else c(head, more), head)
      out <- Find(function(lines) used(lines) <= max_chars, tries)
    }
  }
  streams <- c(command_digest_stream(x$stdout, x$stdout_cut), command_digest_stream(x$stderr, x$stderr_cut))
  output <- paste(streams[nzchar(streams)], collapse = "
")
  output <- clean(output)
  room <- max_chars - used(c(out, "output:")) - 1L
  if (nzchar(output) && room > 0L) {
    lines <- strsplit(output, "
", fixed = TRUE)[[1]]
    keep <- character(0)
    for (ln in rev(lines)) {
      if (used(c(ln, keep)) > room) break
      keep <- c(ln, keep)
    }
    # A last line longer than the room left keeps its end. The output was
    # masked whole before this cut, so no part of a secret is left to show.
    if (!length(keep) && room > 3L) {
      last <- lines[length(lines)]
      keep <- paste0("...", substring(last, nchar(last) - (room - 3L) + 1L))
    }
    if (length(keep) && any(nzchar(keep))) out <- c(out, "output:", keep)
  }
  paste(out, collapse = "
")
}

#' One stream of a command result for the digest: "" when there is none,
#' without its first line when the step kept only its last 64 KB (the cut
#' may have split a secret there, which no mask can then recognise), and
#' without trailing blank lines. Bytes that are not UTF-8 are replaced, as a
#' step does when it captures output: a result built or saved elsewhere can
#' still hold them, and sub() stopped on them. `cut` is what the result says of
#' it; one of an earlier version says nothing, and is judged by its size.
#' @noRd
command_digest_stream <- function(x, cut = NULL) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x)) return("")
  x <- command_utf8(x)
  if (isTRUE(cut) || (!isFALSE(cut) && nchar(x, type = "bytes") >= .hr_command_output_cap - 3L)) {
    nl <- regexpr("\n", x, fixed = TRUE)
    x <- if (nl > 0L) substring(x, nl + 1L) else ""
  }
  sub("\n+$", "", x)
}

#' Whether a step is a held command step.
#' @noRd
step_held <- function(s) {
  inherits(s, "hr_step_command") && isTRUE(attr(s, "resolved", exact = TRUE)$held)
}
