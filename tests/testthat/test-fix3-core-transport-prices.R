# The age of a price is computed without parsing a date from text, and
# today's date is read once per clock minute, not on every priced request.

test_that("price_age_days() agrees with date arithmetic for every month", {
  today <- as.Date("2026-12-16")
  for (y in c(0, 1, 100, 400, 1582, 1900, 1969:1972, 1999:2001, 2023:2030, 2100, 2400, 9999)) {
    for (m in 1:12) {
      as_of <- sprintf("%04d-%02d", y, m)
      expect_identical(harnessr:::price_age_days(as_of, today),
                       as.numeric(today - as.Date(paste0(as_of, "-01"))), info = as_of)
    }
  }
  expect_identical(harnessr:::price_age_days("2026-12", as.Date("2026-12-01")), 0)
  expect_identical(harnessr:::price_age_days("2027-01", as.Date("2026-12-31")), -1)
  expect_identical(harnessr:::price_age_days("2026-13", today), NA_real_)
  expect_identical(harnessr:::price_age_days("2026-1", today), NA_real_)
  expect_identical(harnessr:::price_age_days(NULL, today), NA_real_)
  expect_identical(harnessr:::price_age_days(NA, today), NA_real_)
})

test_that("price_today() is today's date and keeps it for the clock minute", {
  st <- harnessr:::hr_state
  old <- st$price_today
  withr::defer(st$price_today <- old)
  st$price_today <- NULL
  expect_identical(harnessr:::price_today(), Sys.Date())
  # A kept date of this minute is returned as it is: no second lookup.
  minute <- unclass(Sys.time()) %/% 60
  st$price_today <- list(minute = minute, date = as.Date("2001-02-03"))
  got <- harnessr:::price_today()
  # The clock may have passed into the next minute between the two lines.
  if (identical(unclass(Sys.time()) %/% 60, minute)) {
    expect_identical(got, as.Date("2001-02-03"))
  }
  # A date kept in an earlier minute is read again.
  st$price_today <- list(minute = minute - 1, date = as.Date("2001-02-03"))
  expect_identical(harnessr:::price_today(), Sys.Date())
  expect_identical(st$price_today$date, Sys.Date())
})

test_that("a model already warned about is not aged again", {
  local_price_warnings()
  calls <- 0L
  testthat::local_mocked_bindings(
    price_today = function() { calls <<- calls + 1L; as.Date("2026-12-16") },
    .package = "harnessr")
  skip_if(is.null(hr_options("price_max_age_days")), "no price age limit in force")
  info <- list(input_usd = 1, output_usd = 2, as_of = "2020-01")
  expect_warning(harnessr:::warn_stale_price("fix3-old-model", info), class = "hr_stale_price")
  expect_identical(calls, 1L)
  for (i in 1:5) expect_no_warning(harnessr:::warn_stale_price("fix3-old-model", info))
  expect_identical(calls, 1L)
  # Another model with the same old price is still warned about, once.
  expect_warning(harnessr:::warn_stale_price("fix3-other-model", info), class = "hr_stale_price")
  # A current price is never warned about, however often it is asked.
  fresh <- list(input_usd = 1, output_usd = 2, as_of = "2026-12")
  for (i in 1:3) expect_no_warning(harnessr:::warn_stale_price("fix3-new-model", fresh))
})

test_that("the stale price warning still reports the age in days", {
  local_price_warnings()
  testthat::local_mocked_bindings(price_today = function() as.Date("2026-12-16"),
                                  .package = "harnessr")
  skip_if(is.null(hr_options("price_max_age_days")), "no price age limit in force")
  w <- tryCatch(harnessr:::warn_stale_price("fix3-aged", list(input_usd = 1, as_of = "2020-01")),
                hr_stale_price = function(w) w)
  expect_s3_class(w, "hr_stale_price")
  days <- as.numeric(as.Date("2026-12-16") - as.Date("2020-01-01"))
  expect_match(conditionMessage(w), paste0(", ", days, " days ago"), fixed = TRUE)
})
