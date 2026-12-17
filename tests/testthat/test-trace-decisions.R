# test-trace-decisions.R: the decision log (trace_decision(), trace_config()
# and hr_decisions()).

test_that("a decision is written to the trace and read back with its reason", {
  tr <- hr_trace()
  harnessr:::trace_decision(tr, "compaction", "clear_tool_outputs",
                            reason = "context at 72% of the window",
                            options = c("none", "clear_tool_outputs"),
                            config_key = "context.strategy")
  harnessr:::trace_decision(tr, "policy", "deny", reason = "write to tests/ is protected",
                            actor = "harness", config_key = "safety.max_denials")
  d <- hr_decisions(tr)
  expect_identical(nrow(d), 2L)
  expect_identical(d$point, c("compaction", "policy"))
  expect_identical(d$choice, c("clear_tool_outputs", "deny"))
  expect_identical(d$options[1], "none, clear_tool_outputs")
  expect_true(is.na(d$options[2]))
  expect_identical(d$config_key, c("context.strategy", "safety.max_denials"))
  expect_identical(d$actor, c("harness", "harness"))
  expect_true(all(d$step >= 1L))
})

test_that("a decision needs a point, a reason and a known actor; no trace does nothing", {
  tr <- hr_trace()
  expect_error(harnessr:::trace_decision(tr, "", "x", reason = "r"), class = "gr_bad_setting")
  expect_error(harnessr:::trace_decision(tr, "p", "x", reason = ""), class = "gr_bad_setting")
  expect_error(harnessr:::trace_decision(tr, "p", "x", reason = "r", actor = "robot"),
               class = "gr_bad_setting")
  expect_null(harnessr:::trace_decision(NULL, "p", "x", reason = "r"))
  expect_identical(nrow(hr_decisions(hr_trace())), 0L)
  expect_identical(nrow(hr_decisions(NULL)), 0L)
  expect_identical(names(hr_decisions(NULL)),
                   c("step", "at", "point", "choice", "options", "reason", "actor", "config_key"))
})

test_that("decisions and the config note survive saving and reading the trace", {
  tr <- hr_trace()
  harnessr:::trace_config(tr, hr_config(budget.max_steps = Inf))
  harnessr:::trace_decision(tr, "cap", "stop", reason = "budget.max_usd reached")
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  hr_trace_save(tr, f)
  back <- hr_trace_read(f)
  d <- hr_decisions(back)
  expect_identical(d$point, "cap")
  expect_identical(d$reason, "budget.max_usd reached")
  cfg <- Filter(function(s) isTRUE(s$detail$config), back$steps)
  expect_length(cfg, 1L)
  expect_identical(cfg[[1]]$detail$hash, hr_config_hash(hr_config(budget.max_steps = Inf)))
})

test_that("effort raises appear among the decisions", {
  pol <- hr_effort_escalate()
  cl <- hr_mock_client(function(m, p) {
    if (identical(p$effort, "low") && grepl("first", m[[1]]$content)) {
      return(gr_result(TRUE, "Partial", finish_reason = "length"))
    }
    "done"
  })
  tr <- hr_trace()
  hr_call(cl, "first", model = "gpt-5.6-luna", trace = tr, label = "plan.draft", effort = pol)
  hr_call(cl, "second", model = "gpt-5.6-luna", trace = tr, label = "plan.final", effort = pol)
  d <- hr_decisions(tr)
  expect_identical(d$point, "effort_escalate")
  expect_identical(d$choice, "high")
  expect_match(d$reason, "truncated", fixed = TRUE)
})

test_that("an agent run's typed events that are choices appear in hr_decisions()", {
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "view", call_id = "c1", status = "ok")
  hr_trace_event(tr, "policy", action = "bash", decision = "allow", rule = "default_allow")
  hr_trace_event(tr, "policy", action = "bash", decision = "deny", rule = "network")
  hr_trace_event(tr, "compaction", strategy = "clear_tool_outputs", tokens_before = 9000,
                 tokens_after = 4000)
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "nudged")
  hr_trace_event(tr, "guard", guard = "something_new", outcome = "fired",
                 reason = "a reason given", actor = "model", config_key = "x.y")
  hr_trace_event(tr, "cap", limit = "stop_file", value = "STOP")
  d <- hr_decisions(tr)
  expect_identical(d$point, c("policy", "compaction", "guard: repeat", "guard: something_new",
                              "cap"))
  expect_identical(d$choice[1], "deny: bash")
  expect_identical(d$config_key[2:3], c("context.strategy", "guards.repeat_threshold"))
  expect_identical(d$reason[4], "a reason given")
  expect_identical(d$actor[4], "model")
  expect_identical(d$config_key[4], "x.y")
  expect_true(all(diff(d$step) > 0))
})

test_that("only valid local choices join decisions in step order", {
  tr <- hr_trace()
  note <- function(...) harnessr:::trace_note(tr, "auto_recipe", list(...))
  harnessr:::trace_note(tr, "other", list(chose = "fast"))
  harnessr:::trace_note(tr, "auto_recipe", "legacy")
  note()
  note(chose = "other")
  note(chose = c("fast", "thorough"))
  note(chose = list("fast"))
  note(chosen = "fast")
  note(chose = NA_character_)
  expect_identical(nrow(hr_decisions(tr)), 0L)
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "nudged")
  note(chose = "thorough", tokens = Inf, limit = c(1, 2))
  note(chose = "fast", decision = TRUE, point = "manual", choice = "fixed")
  hr_trace_event(tr, "guard", guard = "repeat", outcome = "stopped")
  d <- hr_decisions(tr)
  expect_identical(d$point, c("guard: repeat", "auto_recipe", "manual", "guard: repeat"))
  expect_identical(d$choice[2:3], c("thorough", "fixed"))
  expect_false(grepl("Inf|[0-9]", d$reason[2]))
  expect_true(all(diff(d$step) > 0))
})
