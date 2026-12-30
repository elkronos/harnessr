# Fixes in the shared helpers and the store readers:
# - mask_secrets() (R/core-util-misc.R) on text with bytes that are not UTF-8;
# - the `since` argument of hr_store_runs() (R/core-store-read.R) given as an
#   ISO 8601 string, the form the store writes;
# - hr_signals() (R/core-signal-record.R) on a run read back from a store,
#   where a missing value or item_id was stored as JSON null.

fix_key <- paste0("sk-", "abcdefghijklmnopqrstuvwxyz123")
fix_bad <- rawToChar(as.raw(c(0x61, 0xff, 0x20)))

test_that("mask_secrets() masks a key and a literal value after an invalid byte", {
  txt <- paste0(fix_bad, fix_key, " myEnvSecretValue42")
  m <- expect_no_warning(mask_secrets(txt, values = "myEnvSecretValue42"))
  expect_identical(m$n, 2L)
  expect_false(grepl(fix_key, m$text, fixed = TRUE, useBytes = TRUE))
  expect_false(grepl("myEnvSecretValue42", m$text, fixed = TRUE, useBytes = TRUE))
  expect_true(validUTF8(m$text))
  # The stray byte is shown, not dropped.
  expect_match(m$text, "a<ff> <masked> <masked>", fixed = TRUE)
})

test_that("mask_secrets() masks a vector that mixes invalid and valid strings", {
  m <- expect_no_warning(mask_secrets(c(fix_bad, paste("second", fix_key), NA)))
  expect_identical(m$n, 1L)
  expect_identical(m$text[2], "second <masked>")
  expect_true(is.na(m$text[3]))
  expect_length(m$text, 3L)
})

test_that("mask_secrets() masks a literal value that itself holds an invalid byte", {
  val <- paste0("secret", rawToChar(as.raw(0xfe)), "value99")
  m <- expect_no_warning(mask_secrets(paste("x", val, "y"), values = val))
  expect_identical(m$n, 1L)
  expect_identical(m$text, "x <masked> y")
})

test_that("mask_secrets() masks text marked latin1", {
  x <- paste0("caf", rawToChar(as.raw(0xe9)), " ", fix_key)
  Encoding(x) <- "latin1"
  m <- expect_no_warning(mask_secrets(x))
  expect_identical(m$n, 1L)
  expect_identical(m$text, paste0("café ", "<masked>"))
})

test_that("mask_secrets() returns text with nothing to mask as it was given", {
  x <- c(a = fix_bad, b = "plain")
  m <- expect_no_warning(mask_secrets(x))
  expect_identical(m$n, 0L)
  expect_identical(m$text, x)
  expect_identical(mask_secrets("no key")$text, "no key")
})

test_that("a command step masks a key printed after a stray byte", {
  skip_on_os("windows")
  skip_if_not(file.exists("/bin/sh"))
  old <- hr_options(mask_secrets = TRUE)
  on.exit(hr_options(old), add = TRUE)
  cmd <- sprintf("printf '\\377 token %s\\n'", fix_key)
  res <- hr_step_command("leak", c("/bin/sh", "-c", cmd))(list(), list())
  expect_false(grepl(fix_key, res$check$stdout, fixed = TRUE, useBytes = TRUE))
  expect_match(res$check$stdout, "<masked>", fixed = TRUE)
})

test_that("store_since() reads the time of day of an ISO 8601 string", {
  at <- function(x) as.POSIXct(x, tz = "UTC", format = "%Y-%m-%d %H:%M:%OS")
  expect_equal(store_since("2026-11-30T10:00:00Z"), at("2026-11-30 10:00:00"))
  expect_equal(store_since("2026-11-30T10:00:00"), at("2026-11-30 10:00:00"))
  expect_equal(store_since("2026-11-30 10:00:00"), at("2026-11-30 10:00:00"))
  expect_equal(store_since("2026-11-30 10:00"), at("2026-11-30 10:00:00"))
  expect_equal(store_since("2026-11-30T10:00:00.250Z"), at("2026-11-30 10:00:00.250"))
  expect_equal(store_since("2026-11-30"), at("2026-11-30 00:00:00"))
  expect_equal(store_since("2026/11/30 10:00"), at("2026-11-30 10:00:00"))
  expect_identical(attr(store_since("2026-11-30T10:00:00Z"), "tzone"), "UTC")
})

test_that("store_since() applies a numeric offset", {
  ten <- as.POSIXct("2026-11-30 10:00:00", tz = "UTC")
  expect_equal(store_since("2026-11-30T12:00:00+02:00"), ten)
  expect_equal(store_since("2026-11-30T12:00:00+0200"), ten)
  expect_equal(store_since("2026-11-30T04:30:00-05:30"), ten)
  expect_equal(store_since("2026-11-30T10:00:00+00:00"), ten)
  expect_equal(store_since(" 2026-11-29T23:30:00-10:30 "), ten)
})

test_that("store_since() refuses text it cannot read in full", {
  for (bad in c("2026-11-30T10:00:00 garbage", "2026-11-30 garbage", "yesterday",
                "2026-13-45", "2026-11-30T25:00:00Z", "2026-11-30Z", "",
                "2026-11-30T10:00:00+25:00")) {
    expect_error(store_since(bad), class = "gr_bad_setting", info = bad)
  }
  expect_error(store_since(c("2026-11-30", "2026-12-01")), class = "gr_bad_setting")
  expect_null(store_since(NULL))
  expect_equal(store_since(as.Date("2026-11-30")), as.POSIXct("2026-11-30", tz = "UTC"))
})

test_that("hr_store_runs(since = ) gives the same rows for a string and a POSIXct", {
  s <- hr_store(tempfile("fix-store-"))
  on.exit(unlink(s$path, recursive = TRUE), add = TRUE)
  tr <- hr_trace()
  hr_signal("s", "a", trace = tr)
  hr_store_put(s, tr)
  started <- hr_store_runs(s)$started_utc
  expect_length(started, 1L)
  later <- started + 3600
  earlier <- started - 3600
  iso <- function(t) format(t, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  expect_identical(nrow(hr_store_runs(s, since = later)), 0L)
  expect_identical(nrow(hr_store_runs(s, since = iso(later))), 0L)
  expect_identical(nrow(hr_store_runs(s, since = earlier)), 1L)
  expect_identical(nrow(hr_store_runs(s, since = iso(earlier))), 1L)
})

test_that("hr_signals() keeps NA in value and item_id after a store round trip", {
  s <- hr_store(tempfile("fix-store-"))
  on.exit(unlink(s$path, recursive = TRUE), add = TRUE)
  tr <- hr_trace()
  hr_signal("s", c("a", NA), trace = tr, item_id = c("x", NA))
  hr_signal("one", NA_character_, trace = tr)
  hr_signal("allna", c(NA_character_, NA), trace = tr, item_id = c(NA, NA))
  hr_signal("num", c(1.5, 2), trace = tr, item_id = c(NA, "y"))
  hr_signal("flag", c(TRUE, FALSE), trace = tr)
  hr_signal("lit", "NULL", trace = tr, item_id = "NULL")
  before <- hr_signals(tr)
  after <- hr_signals(hr_store_get(s, hr_store_put(s, tr)))
  expect_identical(before$value, c("a", NA, NA, NA, NA, "1.5", "2", "TRUE", "FALSE", "NULL"))
  expect_identical(after$signal, before$signal)
  expect_identical(after$index, before$index)
  expect_identical(after$value, before$value)
  expect_identical(after$item_id, before$item_id)
  expect_identical(after$score, before$score)
  expect_false(any(after$value[1:5] %in% "NULL"))
})

test_that("mask_secrets() keeps valid UTF-8 bytes in a non-UTF-8 locale", {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  skip_if(!nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", "C"))), "no C locale")
  key <- paste0("sk-", strrep("a", 24))
  # Unmarked, as raw command output is.
  text <- rawToChar(c(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9, 0x20)), charToRaw(key)))
  expect_identical(Encoding(text), "unknown")
  out <- mask_secrets(text)
  expect_identical(out$n, 1L)
  expect_identical(charToRaw(out$text),
    c(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9, 0x20)), charToRaw(.hr_secret_marker)))
  # A stray byte beside valid UTF-8 is still shown as its hex code.
  bad <- rawToChar(c(as.raw(c(0xc3, 0xa9, 0xff, 0x20)), charToRaw(key)))
  out <- mask_secrets(bad)
  expect_identical(out$n, 1L)
  expect_false(grepl(key, out$text, fixed = TRUE, useBytes = TRUE))
  expect_true(grepl("<ff>", out$text, fixed = TRUE, useBytes = TRUE))
  # Text marked latin1 is still converted, not written as hex codes.
  lat <- paste0("caf\xe9 ", key)
  Encoding(lat) <- "latin1"
  out <- mask_secrets(lat)
  expect_identical(out$n, 1L)
  expect_identical(charToRaw(out$text),
    c(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9, 0x20)), charToRaw(.hr_secret_marker)))
})

test_that("mask_secrets() matches a value with a stray byte in its hex-code form", {
  val <- "secret\xfevalue99"
  expect_identical(mask_secrets("has secret<fe>value99 in it", val),
    list(text = "has <masked> in it", n = 1L))
})

test_that("mask_secrets() masks a value as JSON text writes it", {
  val <- "pa\"ss\\word-9x8y7z6w5v"
  json <- as.character(jsonlite::toJSON(list(note = val), auto_unbox = TRUE))
  expect_identical(mask_secrets(json, values = val), list(text = "{\"note\":\"<masked>\"}", n = 1L))
  expect_identical(mask_secrets(paste("x", val), values = val), list(text = "x <masked>", n = 1L))
})
