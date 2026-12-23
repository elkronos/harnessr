# test-config-wiring.R: run configuration settings reach what they say they
# set. An overlay survives a profile; the client's model sizes a run with no
# model; an objective with no profile and thinking a client cannot send are
# recorded and warned about; guards.continue_truncated stops the retry; the
# context floor agrees with the code; improve.* reach the monitor and the
# patch drafter; the gate reads time stamps with their offsets; tools.extra
# is checked when the configuration is built.

# A stamp `secs` seconds from `t`, written in local time at `offset` hours
# east of UTC, as hr_experiment() writes `started`.
stamp_at <- function(t, secs, offset) {
  local <- t + secs + offset * 3600
  sign <- if (offset < 0) "-" else "+"
  mins <- abs(offset) * 60
  paste0(format(local, "%Y-%m-%dT%H:%M:%S", tz = "UTC"), sign,
         sprintf("%02d%02d", mins %/% 60, mins %% 60))
}

local_warned_reset <- function(env = parent.frame()) {
  st <- harnessr:::ag_state
  old <- list(st$warned_fallback, st$warned_thinking)
  st$warned_fallback <- NULL
  st$warned_thinking <- NULL
  withr::defer({
    st$warned_fallback <- old[[1]]
    st$warned_thinking <- old[[2]]
  }, envir = env)
}

test_that("a profile keeps what the overlay tightened, and its caps", {
  hr_register_profile("wiring-p", list(context.strategy = "clear_then_summary",
                                       tools.output_tokens = 900L),
                      objective = "cost", evidence = list(quality_loss = 0))
  withr::defer(hr_unregister_profile("wiring-p"))
  ov <- list(safety.command_allowlist = TRUE, safety.max_denials = 2L, budget.max_usd = 0.5,
             tools.output_tokens = 1200L)
  for (prof in c("laptop", "automated")) {
    cfg <- hr_config(prof, overlay = ov, repair.rounds = 1L)
    out <- hr_config_profile_apply(cfg, "wiring-p")
    expect_true(out$values$safety.command_allowlist, info = prof)
    expect_identical(out$values$safety.max_denials, 2L, info = prof)
    expect_identical(out$values$budget.max_usd, 0.5, info = prof)
    # The overlay lies over the profile, the person's own setting over both.
    expect_identical(out$values$tools.output_tokens, 1200L, info = prof)
    expect_identical(out$values$context.strategy, "clear_then_summary", info = prof)
    expect_identical(out$values$repair.rounds, 1L, info = prof)
    expect_identical(out$overlay, ov, info = prof)
  }
})

test_that("a profile may not loosen a tighten-only setting", {
  hr_register_profile("wiring-loose", list(context.restate_constraints = FALSE),
                      objective = "cost", evidence = list(quality_loss = 0))
  withr::defer(hr_unregister_profile("wiring-loose"))
  expect_error(hr_config_profile_apply(hr_config("laptop"), "wiring-loose"),
               class = "hr_loosened")
  # Where the person loosened it themselves, the profile changes nothing.
  cfg <- hr_config("laptop", context.restate_constraints = FALSE)
  expect_false(hr_config_profile_apply(cfg, "wiring-loose")$values$context.restate_constraints)
})

test_that("keeping the overlay leaves the hash as it was", {
  expect_null(hr_config()$overlay)
  expect_identical(hr_config_hash(hr_config("automated", overlay = list(repair.rounds = 1L))),
                   hr_config_hash(hr_config("automated", repair.rounds = 1L)))
  expect_identical(hr_config_hash(hr_config(overlay = list())), hr_config_hash(hr_config()))
})

test_that("a run with no model is sized and profiled for the client's model", {
  skip_if_no_agent()
  local_warned_reset()
  hr_register_model("wiring-small", context_window = 50000L, max_output = 4000L,
                    input_usd = 0, output_usd = 0)
  cl <- hr_script_client(ag_fix_script())
  cl$model <- "wiring-small"
  expect_identical(harnessr:::ag_client_model(cl), "wiring-small")
  expect_null(harnessr:::ag_client_model(list(model = "")))
  sb <- ag_sandbox(ag_toy_fix_repo())
  withr::defer(sb$dispose())
  ctx <- harnessr:::ag_loop_ctx(cl, sb, hr_trace(), model = NULL, max_context = Inf)
  expect_identical(ctx$context_tokens, 46000L)
  expect_identical(ctx$info_model, "wiring-small")
  hr_register_profile("wiring-small-cost", list(tools.output_tokens = 900L),
                      model = "wiring-small", objective = "cost",
                      evidence = list(quality_loss = 0))
  withr::defer(hr_unregister_profile("wiring-small-cost"))
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "testthat", id = "toy")
  res <- ag_run(task, cl, hr_config("automated", objective.goal = "cost"),
                run_dir = tempfile("ag-run-"))
  d <- hr_decisions(res$trace)
  expect_identical(d$choice[d$point == "profile"], "wiring-small-cost")
})

test_that("an objective with no profile falls back to the reference, said once", {
  skip_if_no_agent()
  local_warned_reset()
  run <- function() {
    ag_toy_run(ag_fix_script(), config = hr_config("automated", objective.goal = "speed"))
  }
  expect_warning(res <- run(), "reference settings", class = "ag_profile_fallback")
  d <- hr_decisions(res$trace)
  expect_identical(d$choice[d$point == "profile"], "none")
  expect_match(d$reason[d$point == "profile"], "objective \"speed\"", fixed = TRUE)
  expect_identical(res$status, "passed")
  # The same objective, model and family again: recorded, not warned.
  expect_no_warning(res2 <- run())
  expect_identical(hr_decisions(res2$trace)$choice[hr_decisions(res2$trace)$point == "profile"],
                   "none")
  # The reference objective falls back to nothing.
  expect_no_warning(ref <- ag_toy_run(ag_fix_script()))
  expect_false("profile" %in% hr_decisions(ref$trace)$point)
})

test_that("model.thinking on a client of another API is recorded and warned about once", {
  skip_if_no_agent()
  local_warned_reset()
  cfg <- hr_config("automated", model.thinking = "on")
  expect_warning(res <- ag_toy_run(ag_fix_script(), config = cfg), "Messages API",
                 class = "ag_thinking_dropped")
  ev <- hr_trace_events(res$trace)
  expect_true(any(grepl("thinking", ev$label) | grepl("thinking", ev$detail %||% "")))
  d <- hr_decisions(res$trace)
  expect_identical(d$choice[d$point == "guard: thinking"], "dropped")
  expect_no_warning(ag_toy_run(ag_fix_script(), config = cfg))
  # At the default nothing is recorded.
  d0 <- hr_decisions(ag_toy_run(ag_fix_script())$trace)
  expect_false("guard: thinking" %in% d0$point)
})

test_that("guards.continue_truncated = FALSE stops the retry with a larger cap", {
  skip_if_no_agent()
  cut <- function() {
    hr_mock_client(function(messages, params) {
      gr_result(FALSE, "", error = "Model returned no text content (finish reason: length).",
                finish_reason = "length", usage = list(input = 10L, output = 10L))
    })
  }
  on <- ag_toy_run(NULL, client = cut())
  d_on <- hr_decisions(on$trace)
  expect_true(any(d_on$point == "guard: truncated" &
                    d_on$choice %in% c("retried_larger", "split")))
  off <- ag_toy_run(NULL, client = cut(),
                    config = hr_config("automated", guards.continue_truncated = FALSE))
  expect_identical(off$status, "error")
  expect_identical(off$steps, 1L)
  d_off <- hr_decisions(off$trace)
  expect_false(any(d_off$choice %in% c("retried_larger", "split")))
  expect_true(any(d_off$point == "guard: truncated" & d_off$choice == "stopped"))
})

test_that("context.max_tokens takes no less than the loop uses", {
  expect_identical(harnessr:::config_schema()[["context.max_tokens"]]$min, 4000)
  expect_warning(cfg <- hr_config(context.max_tokens = 3000), class = "hr_param_clamped")
  expect_identical(cfg$values$context.max_tokens, 4000)
  expect_identical(hr_config()$values$context.max_tokens, 2.4e5)
})

test_that("improve.mode and improve.propose_tools reach the monitor and the drafter", {
  runs <- data.frame(passed = c(rep(TRUE, 18), FALSE, FALSE, rep(c(TRUE, FALSE), 10)))
  expect_null(hr_monitor(runs, window = 20, config = hr_config()))
  m <- hr_monitor(runs, window = 20, config = hr_config(improve.mode = "propose"))
  expect_identical(m$mode, "propose")
  expect_identical(hr_monitor(runs, window = 20, config = hr_config(improve.mode = "report"))$mode,
                   "report")
  # An argument given wins; "apply" is still refused.
  expect_identical(hr_monitor(runs, window = 20, mode = "report",
                              config = hr_config(improve.mode = "propose"))$mode, "report")
  expect_error(hr_monitor(runs, mode = "apply", config = hr_config(improve.mode = "propose")),
               class = "gr_bad_setting")
  expect_error(hr_monitor(runs, config = list()), class = "gr_bad_setting")
  skip_if_not(nzchar(Sys.which("git")))
  repo <- withr::local_tempdir()
  writeLines("f <- function(x) x", file.path(repo, "f.R"))
  files <- list("R/tool.R" = "t <- function() 1\n",
                "tests/testthat/test-tool.R" = "test_that('t', expect_equal(t(), 1))\n")
  drafts <- withr::local_tempdir()
  expect_error(hr_draft_patch(files, repo, drafts, "t1", why = "A tool.", kind = "tool",
                              config = hr_config()), "improve.propose_tools")
  p <- hr_draft_patch(files, repo, drafts, "t2", why = "A tool.", kind = "tool",
                      config = hr_config(improve.propose_tools = TRUE))
  expect_true(file.exists(p))
  expect_error(hr_draft_patch(files, repo, drafts, "t3", why = "A tool.", kind = "tool",
                              allow_tools = FALSE,
                              config = hr_config(improve.propose_tools = TRUE)),
               "improve.propose_tools")
})

test_that("the gate reads run stamps with their UTC offsets", {
  parse <- harnessr:::improve_parse_time
  t0 <- as.POSIXct("2026-12-14 12:00:00", tz = "UTC")
  for (off in c(-6, -3.5, 0, 5.5, 9)) {
    expect_equal(as.numeric(parse(stamp_at(t0, 0, off))), as.numeric(t0), info = off)
  }
  expect_equal(as.numeric(parse("2026-12-14T17:30:00+05:30")), as.numeric(t0))
  expect_equal(as.numeric(parse("2026-12-14T12:00:00.250Z")), as.numeric(t0) + 0.25)
  expect_equal(as.numeric(parse("2026-12-14T12:00:00")), as.numeric(t0))
  expect_true(is.na(parse("not a time")))
  expect_equal(as.numeric(parse(t0)), as.numeric(t0))

  p <- hr_propose("wiring", hr_contrast("new", "ref", margin = 0.1),
                  change = list(x = 1), hypothesis = "As good.", max_usd = 5)
  reg <- parse(p$registered_at)
  runs <- function(stamps) {
    data.frame(arm = rep(c("new", "ref"), 40), task = rep(paste0("h", 1:40), each = 2),
               correct = TRUE, spent_usd = rep(c(0.01, 0.02), 40), started = stamps,
               stringsAsFactors = FALSE)
  }
  # West of UTC, runs a minute after registration are accepted.
  expect_identical(hr_gate(p, runs(stamp_at(reg, 60, -6)))$verdict, "pass")
  expect_identical(hr_gate(p, runs(stamp_at(reg, 60, -3.5)))$verdict, "pass")
  # East of UTC, runs a minute before registration are refused.
  expect_error(hr_gate(p, runs(stamp_at(reg, -60, 5.5))),
               class = "hr_registration_after_scoring")
  expect_error(hr_gate(p, runs(stamp_at(reg, -60, 9))), class = "hr_registration_after_scoring")
  expect_identical(hr_gate(p, runs(stamp_at(reg, 60, 9)))$verdict, "pass")
})

test_that("tools.extra names a registered tool when the configuration is built", {
  expect_error(hr_config("automated", tools.extra = "no-such-tool"),
               "no layer registered", class = "gr_unknown_method")
  expect_identical(hr_config(tools.extra = "view")$values$tools.extra, "view")
})

test_that("the scale profile's container is a starting value, not a floor", {
  expect_identical(hr_config("scale")$values$safety.sandbox, "container")
  expect_identical(hr_config("scale", safety.sandbox = "copy")$values$safety.sandbox, "copy")
  # A real model still needs the container.
  cl <- hr_client(model = "gpt-4o", api = "chat")
  expect_error(harnessr:::ag_preflight(cl, hr_config("scale", safety.sandbox = "copy")),
               class = "ag_unsafe")
})

test_that("a smaller reply reservation lets a step fit the budget and appears in the trace", {
  skip_if_no_agent()
  local_registries()
  hr_register_model("large-reply", context_window = 500000L, max_output = 128000L,
                    input_usd = 3, output_usd = 75)
  expect_null(hr_config()$values[["model.initial_output_tokens"]])
  expect_error(hr_config(model.initial_output_tokens = 0))
  calls <- integer()
  cl <- hr_mock_client(function(messages, params) {
    calls <<- c(calls, params$max_output)
    "Done."
  })
  task <- ag_task(ag_toy_fix_repo(), "Make f add one.", test = "true")
  cfg <- hr_config("automated", model.initial_output_tokens = 1000L,
                   guards.empty_patch = FALSE, repair.rounds = 0L)
  res <- ag_run(task, cl, cfg, model = "large-reply", run_dir = withr::local_tempdir())
  expect_identical(calls, 1000L)
  d <- hr_decisions(res$trace)
  i <- which(d$config_key == "model.initial_output_tokens")
  expect_identical(d$choice[i], "model.initial_output_tokens = 1000")
  expect_identical(d$actor[i], "user")
})

test_that("sandbox sizes and the image reach a container, and an argument wins", {
  args <- function(..., given = list(), kind = "container") {
    harnessr:::ag_run_sandbox_args(kind, hr_config("laptop", ...)$values, given)
  }
  expect_identical(args(), list())
  expect_identical(args(safety.sandbox_image = "mine:1", safety.sandbox_memory = 2,
                        safety.sandbox_cpus = 1.5),
                   list(image = "mine:1", memory = "2048m", cpus = 1.5))
  expect_identical(args(safety.sandbox_memory = 2, given = list(memory = "8g")),
                   list(memory = "8g"))
  expect_identical(args(safety.sandbox_memory = 2, kind = "copy"), list())
  # An automated run may shrink the container and never grow it, and no model
  # may choose its image or its commands.
  expect_error(hr_config("automated", safety.sandbox_memory = 8), class = "hr_loosened")
  expect_identical(hr_config("automated", safety.sandbox_memory = 2)$values$safety.sandbox_memory, 2)
  expect_no_error(hr_config("automated", safety.sandbox_cpus = 2))
  expect_error(hr_config("laptop", overlay = list(safety.sandbox_image = "evil")),
               class = "hr_locked_setting")
  expect_error(hr_config("laptop", overlay = list(safety.allowlist_only = "ls")),
               class = "hr_locked_setting")
  expect_error(hr_register_profile("p-image", list(safety.sandbox_image = "x")),
               class = "gr_bad_setting")
})

test_that("safety.allowlist_only narrows the built-in list and never widens it", {
  list_of <- function(...) harnessr:::ag_run_allowlist(hr_config("laptop", ...)$values)
  expect_null(list_of())
  expect_identical(list_of(safety.command_allowlist = TRUE), ag_command_allowlist())
  expect_identical(list_of(safety.command_allowlist = TRUE, safety.allowlist_only = c("ls", "cat")),
                   c("ls", "cat"))
  expect_error(list_of(safety.command_allowlist = TRUE, safety.allowlist_only = c("ls", "curl")),
               "'curl'", class = "ag_unsafe")
  # Off, the narrower list would do nothing, so it is refused.
  expect_error(list_of(safety.allowlist_only = "ls"), class = "gr_bad_setting")
})

test_that("a registered sandbox runs only when the person passes it too", {
  hr_register("sandbox", "wired_box", function(repo, ref = "HEAD", dir = NULL) {
    ag_sandbox(repo, ref = ref, kind = "copy", dir = dir)
  }, isolates = TRUE)
  withr::defer({
    reg <- harnessr:::ag_state$sandboxes
    reg[["wired_box"]] <- NULL
    assign("sandboxes", reg, envir = harnessr:::ag_state)
  })
  cfg <- hr_config("laptop", safety.sandbox = "wired_box")
  expect_identical(cfg$values$safety.sandbox, "wired_box")
  expect_error(hr_config("laptop", safety.sandbox = "no_such_box"), class = "gr_bad_setting")
  # The kind claims to isolate. For a real model that claim is not enough.
  real <- hr_client(model = "gpt-4o", api = "chat", api_key = "sk-test")
  for (cl in list(real, hr_mock_client("Done."))) {
    expect_error(harnessr:::ag_preflight(cl, cfg, model = "gpt-4o"), "as well",
                 class = "ag_unsafe")
    expect_identical(harnessr:::ag_preflight(cl, cfg, "wired_box", model = "gpt-4o")$sandbox,
                     "wired_box")
  }
})

test_that("changed session options are listed without a secret, and kept in run.json", {
  old <- hr_options(safety_margin = 0.2, api_headers = c(`x-key` = "header-secret"),
                    api_base = "https://me:pw@gateway.example/v1?k=zz-query-key-zz", verbose = FALSE)
  withr::defer(hr_options(old))
  expect_identical(hr_options_changed()[c("api_base", "api_headers", "safety_margin")],
                   list(api_base = "gateway.example", api_headers = "x-key", safety_margin = "0.2"))
  expect_false("verbose" %in% names(hr_options_changed()))
  if (!nzchar(Sys.which("git"))) skip("git is not installed")
  dir <- file.path(withr::local_tempdir(), "run")
  task <- ag_task("Fix f.", repo = harnessr:::ag_toy_repo(list("R/a.R" = "f <- function(x) x\n")))
  ag_run(task, hr_mock_client("Done."), hr_config("laptop"), run_dir = dir)
  meta <- jsonlite::fromJSON(file.path(dir, "run.json"))
  expect_identical(meta$session_options$safety_margin, "0.2")
  expect_false(any(grepl("header-secret|zz-query-key-zz|me:pw", readLines(file.path(dir, "run.json")))))
})

test_that("transport settings are laid on the client, and the default leaves it alone", {
  cl <- hr_client(model = "claude-x", api = "messages", api_key = "sk-test", max_retries = 3,
                  timeout = 90, prompt_cache = "1h")
  on <- function(...) harnessr:::ag_client_transport(cl, hr_config("laptop", ...)$values)
  expect_identical(on(), cl)
  set <- on(transport.max_retries = 0, transport.timeout_s = 30, transport.cache_ttl = "none",
            transport.cache_marks = "prefix")
  expect_identical(unclass(set)[c("max_retries", "timeout", "prompt_cache", "cache_marks")],
                   list(max_retries = 0L, timeout = 30L, prompt_cache = "none",
                        cache_marks = "prefix"))
  expect_error(hr_config("laptop", transport.max_retries = 99), class = "gr_bad_setting")
})

# The strings and `$` names a function's code uses.
code_words <- function(f) {
  out <- character(0)
  walk <- function(x) {
    if (is.character(x)) out <<- c(out, x)
    else if (is.symbol(x)) out <<- c(out, as.character(x))
    else if (is.call(x) || is.pairlist(x) || is.expression(x)) for (i in seq_along(x)) {
      if (!identical(x[[i]], quote(expr = ))) walk(x[[i]])
    } else if (is.function(x)) { walk(formals(x)); walk(body(x)) }
  }
  walk(f)
  unique(out)
}

test_that("every setting is read somewhere, or is named here with the reason", {
  ns <- asNamespace("harnessr")
  # What only declares, describes or checks settings does not count.
  about <- grepl("^(config_|\\.hr_config)", ls(ns, all.names = TRUE))
  used <- unique(unlist(lapply(ls(ns, all.names = TRUE)[!about], function(n) {
    x <- get(n, envir = ns)
    if (is.function(x) && !is.primitive(x)) code_words(x)
  })))
  used <- c(used, harnessr:::.ag_ctx_settings)
  expect_identical(setdiff(names(hr_config("laptop")$values), used), character(0))
})

test_that("the loop takes each setting's default from the configuration", {
  map <- harnessr:::.ag_ctx_settings
  v <- hr_config("laptop")$values
  expect_true(all(map %in% names(v)))
  expect_true(all(names(map) %in% names(formals(harnessr:::ag_loop_ctx))))
  expect_false(anyDuplicated(map) > 0)
  got <- harnessr:::ag_ctx_settings(v)
  expect_identical(names(got), names(map))
  for (a in names(map)) expect_identical(got[[a]], v[[map[[a]]]], info = a)
  # A setting a saved configuration lacks: the default, except where the run
  # did something else before the setting existed.
  before <- harnessr:::.ag_settings_before
  expect_true(all(names(before) %in% names(v)))
  for (k in setdiff(names(v), names(before))) {
    expect_identical(harnessr:::ag_setting(list(), k), v[[k]], info = k)
  }
  expect_identical(harnessr:::ag_setting(list(), "context.max_tokens"), Inf)
  expect_identical(harnessr:::ag_setting(list(), "safety.ignored_files"), "flag")
  expect_identical(harnessr:::ag_setting(v, "safety.ignored_files"), "include")
})
