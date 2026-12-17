# test-fix3-core-context-observation.R: when no whole line fits and the start
# and the end are both kept, the note that says what was cut sits between
# them, where the cut is, not after the end.

item_ids <- function(x) as.integer(sub("item", "", regmatches(x, gregexpr("item[0-9]{4}", x))[[1]]))

test_that("one long line cut in the middle has its note in the middle", {
  line <- paste(sprintf("item%04d", 1:3000), collapse = " ")
  out <- hr_observation_cap(line, 200)
  expect_true(attr(out, "truncated"))
  parts <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
  expect_length(parts, 3L)
  expect_match(parts[2], "^\\[\\.\\.\\. about \\d+ tokens, cut here\\. No full copy was kept\\.\\]$")
  head_ids <- item_ids(parts[1])
  tail_ids <- item_ids(parts[3])
  expect_identical(head_ids, seq_len(length(head_ids)))
  expect_identical(tail_ids, seq.int(3000L - length(tail_ids) + 1L, 3000L))
  expect_gt(length(head_ids), 3L)
  expect_gt(length(tail_ids), 3L)
  expect_lte(hr_count_tokens(out), 200)
  # The note counts what lies between the two kept parts.
  said <- as.integer(sub("^\\[\\.\\.\\. about (\\d+) tokens.*$", "\\1", parts[2]))
  gap <- paste(sprintf("item%04d", seq.int(length(head_ids) + 1L, 3000L - length(tail_ids))),
               collapse = " ")
  expect_lt(abs(said - hr_count_tokens(gap)), 5)
})

test_that("two long lines cut in the middle have one note between them", {
  text <- paste(paste(sprintf("A%04d", 1:2000), collapse = " "),
                paste(sprintf("B%04d", 1:2000), collapse = " "), sep = "\n")
  out <- hr_observation_cap(text, 200)
  parts <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
  at <- grep("cut here", parts, fixed = TRUE)
  expect_length(at, 1L)
  expect_gt(at, 1L)
  expect_lt(at, length(parts))
  expect_match(parts[1], "^A0001 ")
  expect_match(parts[length(parts)], " B2000$")
  expect_false(any(grepl("A", parts[seq.int(at + 1L, length(parts))], fixed = TRUE)))
  expect_false(any(grepl("B", parts[seq_len(at - 1L)], fixed = TRUE)))
})

test_that("the note names the spill file from the middle, and head and tail keep their place", {
  line <- paste(sprintf("item%04d", 1:3000), collapse = " ")
  dir <- withr::local_tempdir()
  out <- hr_observation_cap(line, 300, dir = dir)
  parts <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
  expect_length(parts, 3L)
  expect_match(parts[2], attr(out, "spill"), fixed = TRUE)
  expect_identical(readChar(attr(out, "spill"), nchar(line)), line)
  expect_lte(hr_count_tokens(out), 300)
  h <- strsplit(as.character(hr_observation_cap(line, 200, keep = "head")), "\n", fixed = TRUE)[[1]]
  expect_match(h[1], "^item0001 ")
  expect_match(h[length(h)], "cut here", fixed = TRUE)
  t <- strsplit(as.character(hr_observation_cap(line, 200, keep = "tail")), "\n", fixed = TRUE)[[1]]
  expect_match(t[1], "cut here", fixed = TRUE)
  expect_match(t[length(t)], " item3000$")
})

test_that("one word too long for the cap still marks its cut", {
  word <- strrep("x", 40000)
  out <- hr_observation_cap(word, 100)
  expect_true(attr(out, "truncated"))
  expect_match(as.character(out), "cut here", fixed = TRUE)
  expect_false(grepl("about 0 tokens", out, fixed = TRUE))
  expect_lte(hr_count_tokens(out), 100)
})
