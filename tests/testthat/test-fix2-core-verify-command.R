# Output that holds a byte that is not UTF-8 (a Latin-1 e acute here) must
# not stop a command step, its parsers or the digest.

bad_byte <- rawToChar(as.raw(0xe9))

test_that("a step with the default parse reads output that is not UTF-8", {
  skip_on_os("windows")
  r <- hr_step_command("c", c("printf", "caf\\351 ok\\n"))(list(), list())$check
  expect_identical(r$status, "passed")
  expect_true(validUTF8(r$stdout))
  expect_match(r$stdout, "caf� ok", fixed = TRUE)
  d <- hr_command_digest(r)
  expect_true(validUTF8(d))
  expect_match(d, "status: passed", fixed = TRUE)
  expect_match(d, "caf� ok", fixed = TRUE)
})

test_that("a testthat step reads its counts and failures past such a byte", {
  skip_on_os("windows")
  ok <- hr_step_command("c", c("printf",
    "caf\\351 [ FAIL 0 | WARN 0 | SKIP 0 | PASS 5 ]\\n"),
    parse = "testthat")(list(), list())$check
  expect_identical(ok$status, "passed")
  expect_identical(ok$counts$pass, 5L)
  ko <- hr_step_command("c", c("printf", paste0(
    "Failure ('test-x.R:2:3'): adds caf\\351\\nboom \\351\\n",
    "[ FAIL 1 | WARN 0 | SKIP 0 | PASS 4 ]\\n")),
    parse = "testthat")(list(), list())$check
  expect_identical(ko$status, "failed")
  expect_identical(nrow(ko$failures), 1L)
  expect_identical(ko$failures$location, "test-x.R:2:3")
  expect_identical(ko$failures$message, "boom �")
  d <- hr_command_digest(ko)
  expect_true(validUTF8(d))
  expect_match(d, "counts: FAIL 1 | WARN 0 | SKIP 0 | PASS 4", fixed = TRUE)
  expect_match(d, "(test-x.R:2:3): boom", fixed = TRUE)
})

test_that("the parsers take text that was never repaired", {
  counts <- command_testthat_counts(
    paste0("caf", bad_byte, " [ FAIL 0 | WARN 2 | SKIP 0 | PASS 5 ]"))
  expect_identical(counts, list(fail = 0L, warn = 2L, skip = 0L, pass = 5L))
  f <- command_testthat_failures(
    paste0("caf", bad_byte, "\nError ('test-y.R:9:1'): reads\nboom ", bad_byte, "\n"))
  expect_identical(f$test, "reads")
  expect_identical(f$location, "test-y.R:9:1")
  expect_identical(f$message, "boom �")
  expect_identical(strip_ansi(paste0("\033[32mok ", bad_byte, "\033[39m")), "ok �")
  # Text that is valid comes back as it was.
  expect_identical(strip_ansi("\033[1mcafé\033[22m"), "café")
})

test_that("the digest takes a result whose fields hold such a byte", {
  r <- structure(list(
    name = "c", status = "failed", exit = 1L, counts = NULL,
    failures = data.frame(test = paste0("t", bad_byte), location = "a.R:1:1",
                          message = paste0("m", bad_byte), stringsAsFactors = FALSE),
    stdout = paste0("caf", bad_byte, " ok\n"),
    stderr = paste0("err ", bad_byte, "\n\n")),
    class = "hr_command_result")
  d <- hr_command_digest(r)
  expect_true(validUTF8(d))
  expect_identical(d, paste(c("status: failed (exit code 1)", "failures:",
                              "t� (a.R:1:1): m�", "output:",
                              "caf� ok", "err �"), collapse = "\n"))
  expect_identical(command_digest_stream(paste0("x", bad_byte, "\n\n")), "x�")
  # A stream at the 64 KB cap still loses its first line.
  big <- paste0("first ", bad_byte, "\n", strrep("a", .hr_command_output_cap), "\nlast\n")
  expect_false(grepl("first", command_digest_stream(big), fixed = TRUE))
  expect_match(command_digest_stream(big), "last$")
})

test_that("text declared latin1 is converted, not marked as a bad byte", {
  # "@" stands for the e acute byte; the whole string is marked latin1.
  l <- function(s) {
    s <- gsub("@", bad_byte, s, fixed = TRUE, useBytes = TRUE)
    Encoding(s) <- "latin1"
    s
  }
  cafe <- "caf\u00e9"
  ansi <- l("\033[32mcaf@ ok\033[39m")
  out <- l("caf@ ok\n\n")
  expect_identical(Encoding(c(ansi, out)), c("latin1", "latin1"))
  expect_identical(strip_ansi(ansi), paste0(cafe, " ok"))
  expect_identical(command_digest_stream(out), paste0(cafe, " ok"))
  r <- structure(list(
    name = "c", status = "failed", exit = 1L, counts = NULL,
    failures = data.frame(test = l("caf@"), location = "a.R:1:1",
                          message = l("m caf@"), stringsAsFactors = FALSE),
    stdout = out, stderr = l("err caf@\n")),
    class = "hr_command_result")
  d <- hr_command_digest(r)
  expect_true(validUTF8(d))
  expect_identical(d, paste(c("status: failed (exit code 1)", "failures:",
                              paste0(cafe, " (a.R:1:1): m ", cafe), "output:",
                              paste0(cafe, " ok"), paste0("err ", cafe)),
                            collapse = "\n"))
  f <- command_testthat_failures(l("Error ('test-y.R:9:1'): caf@\nboom caf@\n"))
  expect_identical(f$test, cafe)
  expect_identical(f$message, paste0("boom ", cafe))
  # The same byte with no declared encoding, or marked as bytes, is still
  # replaced; NA and valid text are left alone.
  b <- paste0("caf", bad_byte)
  Encoding(b) <- "bytes"
  expect_identical(command_utf8(c(paste0("caf", bad_byte), b, NA, cafe)),
                   c("caf\ufffd", "caf\ufffd", NA, cafe))
})
