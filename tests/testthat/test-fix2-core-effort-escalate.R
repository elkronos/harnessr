# hr_effort_escalate(): a limit on raises that is not an integer.

fix2_escalate_model <- function() {
  hr_register_model("fix2-esc", context_window = 100000, max_output = 4000,
                    input_usd = 1, output_usd = 1, reasoning = TRUE)
  "fix2-esc"
}

test_that("max_escalations = Inf is kept as no limit, never as NA", {
  expect_no_warning(pol <- hr_effort_escalate(max_escalations = Inf))
  expect_identical(pol$max_escalations, Inf)
  expect_false(is.na(pol$max_escalations))
  out <- capture.output(print(pol))
  expect_true(any(grepl("no limit on raises", out, fixed = TRUE)))
})

test_that("a whole number above the integer range is kept, never as NA", {
  expect_no_warning(pol <- hr_effort_escalate(max_escalations = 1e10))
  expect_identical(pol$max_escalations, 1e10)
  out <- capture.output(print(pol))
  expect_true(any(grepl("at most 10000000000 time(s) a run", out, fixed = TRUE)))
})

test_that("a limit in the integer range is stored and printed as before", {
  pol <- hr_effort_escalate(max_escalations = 2)
  expect_identical(pol$max_escalations, 2L)
  expect_identical(hr_effort_escalate()$max_escalations, 1L)
  expect_identical(hr_effort_escalate(max_escalations = 0)$max_escalations, 0L)
  expect_identical(hr_effort_escalate(max_escalations = .Machine$integer.max)$max_escalations,
                   .Machine$integer.max)
  out <- capture.output(print(pol))
  expect_true(any(grepl("at most 2 time(s) a run", out, fixed = TRUE)))
})

test_that("limits that are not a count are still refused", {
  for (bad in list(-Inf, NaN, NA_real_, NA_integer_, 1.5, -1, c(1, 2), "1", NULL, TRUE)) {
    expect_error(hr_effort_escalate(max_escalations = bad), class = "gr_bad_setting")
  }
})

test_that("with no limit every stage after a trigger is raised, without an error", {
  model <- fix2_escalate_model()
  efforts <- character(0)
  cut <- hr_mock_client(function(m, p) {
    efforts <<- c(efforts, p$effort %||% NA_character_)
    gr_result(TRUE, text = "x", finish_reason = "length")
  })
  pol <- hr_effort_escalate(max_escalations = Inf)
  tr <- hr_trace()
  labels <- c("extract.a", "merge.a", "check.a", "final.a")
  for (lab in labels) {
    r <- hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
    expect_true(r$ok)
  }
  expect_identical(efforts, c("low", "high", "high", "high"))
  log <- hr_effort_log(tr)
  expect_identical(nrow(log), 3L)
  expect_identical(log$stage, labels[-1])
  expect_identical(log$resolved, c(FALSE, FALSE, FALSE))
})

test_that("the default limit of one raise still goes back to base", {
  model <- fix2_escalate_model()
  efforts <- character(0)
  cut <- hr_mock_client(function(m, p) {
    efforts <<- c(efforts, p$effort %||% NA_character_)
    gr_result(TRUE, text = "x", finish_reason = "length")
  })
  pol <- hr_effort_escalate()
  tr <- hr_trace()
  for (lab in c("extract.a", "merge.a", "check.a")) {
    hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
  }
  expect_identical(efforts, c("low", "high", "low"))
  expect_identical(nrow(hr_effort_log(tr)), 1L)
})

test_that("a trace under a policy with no limit saves and reads back", {
  model <- fix2_escalate_model()
  cut <- hr_mock_client(function(m, p) gr_result(TRUE, text = "x", finish_reason = "length"))
  pol <- hr_effort_escalate(max_escalations = Inf)
  tr <- hr_trace()
  for (lab in c("extract.a", "merge.a", "check.a")) {
    hr_call(cut, "hi", model = model, trace = tr, label = lab, effort = pol)
  }
  path <- tempfile(fileext = ".json")
  on.exit(unlink(path), add = TRUE)
  hr_trace_save(tr, path)
  back <- hr_trace_read(path)
  expect_identical(hr_effort_log(back)$stage, hr_effort_log(tr)$stage)
})
