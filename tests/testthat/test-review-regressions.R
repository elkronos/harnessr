test_that("sparse screening agrees with an exhaustive window search", {
  for (bits in 0:63) {
    y <- as.integer(intToBits(bits)[1:6])
    p <- vapply(seq_along(y), function(t) {
      r <- sum(y[seq_len(t)])
      need <- floor(r / 0.8) + 1 - r
      if (need > 7 - t) return(0)
      m <- seq_len(t)
      k <- cumsum(rev(y[m]))
      min(stats::phyper(k, need + k, 7 - t + m - need - k, m))
    }, numeric(1))
    expect_equal(gr_stop_test(y, target = 0.8, n_total = 7)$steps$p_value, p)
  }
  expect_error(gr_stop_test(1, n_total = Inf), class = "gr_bad_setting")
})

test_that("unbounded numeric settings cannot use factor codes or flags", {
  schema <- hr_schema(hr_param("rate", "number", default = 1))
  expect_equal(hr_validate(schema, list(rate = "2"))$rate, 2)
  for (bad in list(TRUE, factor("9"))) {
    expect_error(hr_validate(schema, list(rate = bad)), class = "gr_bad_setting")
  }
})

test_that("the offline client repeats fixed replies", {
  client <- hr_mock_client("yes")
  expect_identical(hr_call(client, "first")$text, "yes")
  expect_identical(hr_call(client, "second")$text, "yes")
})

test_that("a blank tool argument list means an empty object", {
  run <- function(x) tool_loop_run(list(name = "count", arguments = x),
                                   list(count = function(args) as.character(length(args))), 100L)
  expect_identical(run(" ")$text, "0")
  expect_false(run("[]")$ok)
  expect_identical(run('{"a":1}')$text, "1")
})

test_that("ambiguous author marks and large sample sizes are handled", {
  expect_true(is.na(bib_one_name("Wallace RB 3rd")))
  expect_true(is.na(bib_one_name("Smith J1")))
  expect_output(print(hr_n_needed(1e-6, p_disc = 0.2)), "effective items")
})
