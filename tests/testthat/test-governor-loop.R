test_that("a governor without loop limits is what it was before them", {
  gov <- hr_governor(max_calls = 5)
  expect_null(gov$max_steps)
  expect_null(gov$max_wall_clock_s)
  expect_false(any(c("max_steps", "max_wall_clock_s") %in% names(gov)))
  expect_false(any(grepl("max_steps|wall_clock", capture.output(print(gov)))))
})

test_that("loop limits are checked, and Inf means no limit", {
  expect_null(hr_governor(max_steps = Inf)$max_steps)
  expect_null(hr_governor(max_wall_clock_s = Inf)$max_wall_clock_s)
  expect_identical(hr_governor(max_steps = 3)$max_steps, 3)
  expect_error(hr_governor(max_steps = 2.5), class = "gr_bad_setting")
  expect_error(hr_governor(max_steps = 0), class = "gr_bad_setting")
  expect_error(hr_governor(max_wall_clock_s = -1), class = "gr_bad_setting")
  expect_error(hr_governor(max_wall_clock_s = "60"), class = "gr_bad_setting")
  out <- capture.output(print(hr_governor(max_steps = 3, max_wall_clock_s = 60)))
  expect_true(any(grepl("max_steps: +3", out)))
  expect_true(any(grepl("max_wall_clock_s: +60", out)))
})

test_that("hr_governor_tick() counts steps and stops at the step limit", {
  expect_null(hr_governor_tick(NULL))
  expect_error(hr_governor_tick(list()), class = "gr_bad_setting")
  tr <- hr_trace(governor = hr_governor(max_steps = 2))
  expect_null(hr_governor_tick(tr))
  expect_null(hr_governor_tick(tr))
  seen <- NULL
  cnd <- withCallingHandlers(hr_governor_tick(tr, label = "edit"),
                             hr_budget_refused = function(c) seen <<- c)
  expect_s3_class(cnd, "hr_budget_refused")
  expect_identical(seen$limit, "steps")
  expect_identical(tr$loop_steps, 2)
  expect_true(tr$budget_stop)
  expect_identical(tr$stop_reason, "steps")
  expect_length(tr$refusals, 1L)
  expect_match(tr$refusals[[1]]$message, "step limit reached.*'edit'")
})

test_that("a run past its time limit takes no step and sends no request", {
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 0.01))  # checked: passed before the call
  Sys.sleep(0.05)
  cnd <- hr_governor_tick(tr)
  expect_identical(cnd$limit, "wall_clock")
  cl <- hr_mock_client(function(m, p) "ok")
  res <- hr_call(cl, "hi", trace = tr)
  expect_false(res$ok)
  expect_true(isTRUE(res$refused))
  expect_match(res$error, "time limit reached")
  expect_identical(tr$stop_reason, "wall_clock")
  expect_identical(tr$calls, 0L)
})

test_that("a run within its time limit runs as before", {
  tr <- hr_trace(governor = hr_governor(max_wall_clock_s = 3600))
  cl <- hr_mock_client(function(m, p) "ok")
  expect_true(hr_call(cl, "hi", trace = tr)$ok)
  expect_null(hr_governor_tick(tr))
})

test_that("hr_config_governor() carries the run configuration's caps", {
  gov <- hr_config_governor(hr_config())
  expect_s3_class(gov, "hr_governor")
  expect_identical(gov$max_calls, 120)
  expect_identical(gov$max_cost_usd, 3)
  expect_identical(gov$max_steps, 100)
  expect_identical(gov$max_wall_clock_s, 1800)
  off <- hr_config_governor(hr_config(budget.max_steps = Inf, budget.max_usd = Inf,
                                      budget.max_calls = Inf, budget.max_wall_clock_s = Inf))
  expect_null(off$max_steps)
  expect_null(off$max_wall_clock_s)
  expect_null(finite_limit(off$max_calls))
  expect_null(finite_limit(off$max_cost_usd))
  expect_error(hr_config_governor(list()), class = "gr_bad_setting")
})

test_that("a refused step appears in the decision log", {
  tr <- hr_trace(governor = hr_governor(max_steps = 1))
  hr_governor_tick(tr)
  hr_governor_tick(tr)
  d <- hr_decisions(tr)
  expect_identical(d$point, "cap")
  expect_identical(d$choice, "stop: steps")
  expect_identical(d$config_key, "budget.max_steps")
  expect_match(d$reason, "step limit reached")
})

test_that("loop limits survive saving and reading a trace", {
  tr <- hr_trace(governor = hr_governor(max_steps = 7, max_wall_clock_s = 90))
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path))
  hr_trace_save(tr, path)
  back <- hr_trace_read(path)
  expect_identical(back$governor$max_steps, 7)
  expect_identical(back$governor$max_wall_clock_s, 90)
})
