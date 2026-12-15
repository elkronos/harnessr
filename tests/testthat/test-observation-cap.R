# test-observation-cap.R: a tool output over its cap keeps its start and end
# on line boundaries, the full output is spilled to a file, and the cut is
# never silent.

test_log <- function(n = 400) paste(sprintf("test %03d ... ok", seq_len(n)), collapse = "\n")

test_that("an output within the cap comes back whole", {
  out <- hr_observation_cap("all good", 100)
  expect_identical(as.character(out), "all good")
  expect_false(attr(out, "truncated"))
  expect_true(is.na(attr(out, "spill")))
  expect_false(attr(hr_observation_cap(test_log(), Inf), "truncated"))
})

test_that("head and tail are kept, on whole lines, within the cap", {
  dir <- withr::local_tempdir()
  out <- hr_observation_cap(test_log(), 200, dir = dir)
  expect_true(attr(out, "truncated"))
  lines <- strsplit(out, "\n", fixed = TRUE)[[1]]
  expect_identical(lines[1], "test 001 ... ok")
  expect_identical(lines[length(lines)], "test 400 ... ok")
  expect_true(all(grepl("^test \\d{3} \\.\\.\\. ok$", lines[!grepl("^\\[\\.\\.\\.", lines)])))
  expect_lte(hr_count_tokens(out), 200)
  expect_gt(length(lines), 4L)
  marker <- grep("^\\[\\.\\.\\.", lines, value = TRUE)
  expect_length(marker, 1L)
  expect_match(marker, "lines, about \\d+ tokens, cut here")
  expect_match(marker, attr(out, "spill"), fixed = TRUE)
})

test_that("the spill file holds the complete output, byte for byte", {
  dir <- withr::local_tempdir()
  txt <- paste0(test_log(), "\nlast line with é")
  out <- hr_observation_cap(txt, 50, dir = dir)
  got <- readBin(attr(out, "spill"), "raw", file.size(attr(out, "spill")))
  expect_identical(got, charToRaw(enc2utf8(txt)))
  expect_identical(attr(out, "tokens"), as.integer(hr_count_tokens(txt)))
  # The same output is written once.
  again <- hr_observation_cap(txt, 50, dir = dir)
  expect_identical(attr(again, "spill"), attr(out, "spill"))
  expect_length(list.files(dir), 1L)
})

test_that("without a folder the stub says no copy was kept", {
  out <- hr_observation_cap(test_log(), 60)
  expect_true(attr(out, "truncated"))
  expect_match(out, "No full copy was kept.", fixed = TRUE)
})

test_that("head and tail keep one end each", {
  h <- strsplit(hr_observation_cap(test_log(), 60, keep = "head"), "\n")[[1]]
  expect_identical(h[1], "test 001 ... ok")
  expect_match(h[length(h)], "^\\[\\.\\.\\.")
  t <- strsplit(hr_observation_cap(test_log(), 60, keep = "tail"), "\n")[[1]]
  expect_match(t[1], "^\\[\\.\\.\\.")
  expect_identical(t[length(t)], "test 400 ... ok")
})

test_that("one long line is cut inside, and still flagged", {
  one <- strrep("word ", 2000)
  out <- hr_observation_cap(one, 100)
  expect_true(attr(out, "truncated"))
  expect_match(out, "cut here", fixed = TRUE)
  expect_lte(hr_count_tokens(out), 140)
})

test_that("bad settings are refused", {
  expect_error(hr_observation_cap("x", 0), class = "gr_bad_setting")
  expect_error(hr_observation_cap("x", NA), class = "gr_bad_setting")
  expect_error(hr_observation_cap("x", 10, dir = ""), class = "gr_bad_setting")
  expect_error(hr_observation_cap("x", 10, keep = "middle"))
})
