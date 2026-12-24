# test-fix5-observation-cap.R: a short line next to a very long one no longer
# costs the output almost all of its room.

fix5_words <- function(k, tag = "tok") paste(sprintf("%s%04d", tag, seq_len(k)), collapse = " ")
fix5_kept <- function(x) sum(lengths(regmatches(x, gregexpr("tok[0-9]{4}", x))))

test_that("the room a short line leaves is filled from the long line", {
  long <- fix5_words(3000)
  texts <- list(last = paste0(long, "\nexit status 1"), first = paste0("$ npm test\n", long),
                both = paste0("start\n", long, "\nend"),
                two = paste0("a\n", long, "\n", fix5_words(3000), "\nb"))
  for (nm in names(texts)) for (keep in c("both", "head", "tail")) for (cap in c(200, 1000)) {
    info <- paste(nm, keep, cap)
    out <- hr_observation_cap(texts[[nm]], cap, keep = keep)
    used <- hr_count_tokens(as.character(out))
    expect_lte(used, cap)
    expect_gt(used, 0.75 * cap)
    lines <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
    expect_length(grep("cut here", lines, fixed = TRUE), 1L)
    # What is kept is the start and the end of the output, as it was.
    at <- grep("cut here", lines, fixed = TRUE)
    head <- paste(lines[seq_len(at - 1L)], collapse = "\n")
    tail <- paste(lines[-seq_len(at)], collapse = "\n")
    expect_true(startsWith(texts[[nm]], head), info = info)
    expect_true(endsWith(texts[[nm]], tail), info = info)
    expect_identical(nzchar(head), keep != "tail", info = info)
    expect_identical(nzchar(tail), keep != "head", info = info)
  }
})

test_that("the note counts what was cut, and only whole lines as lines", {
  mid <- fix5_words(3000)
  one <- hr_observation_cap(paste0("start\n", mid, "\nend"), 1000)
  expect_match(as.character(one), "\n[... about ", fixed = TRUE)
  said <- as.integer(sub("(?s).*about (\\d+) tokens, cut here.*", "\\1", one, perl = TRUE))
  words <- regmatches(one, gregexpr("tok[0-9]{4}", one))[[1]]
  gone <- setdiff(sprintf("tok%04d", 1:3000), words)
  expect_lt(abs(said - hr_count_tokens(paste(gone, collapse = " "))), 20)
  three <- hr_observation_cap(paste("start", mid, "middle", mid, "end", sep = "\n"), 1000)
  expect_match(as.character(three), "[... 1 lines, about ", fixed = TRUE)
})

test_that("an ordinary log is cut on its lines, as before", {
  log <- paste(sprintf("test %03d ... ok", 1:400), collapse = "\n")
  # Text recorded from the version before this change.
  note <- "[... 398 lines, about 2636 tokens, cut here. No full copy was kept.]"
  expect_identical(as.character(hr_observation_cap(log, 60)), paste("test 001 ... ok", note, "test 400 ... ok", sep = "\n"))
  expect_identical(as.character(hr_observation_cap(log, 60, keep = "head")), paste("test 001 ... ok", "test 002 ... ok", note, sep = "\n"))
  expect_identical(as.character(hr_observation_cap(log, 60, keep = "tail")), paste(note, "test 399 ... ok", "test 400 ... ok", sep = "\n"))
  # A side that used half of its room or more takes no part of a line.
  rows <- vapply(1:60, function(i) paste(rep(sprintf("w%02d", i), 5 + i %% 8), collapse = " "), "")
  for (keep in c("both", "head", "tail")) {
    out <- strsplit(hr_observation_cap(paste(rows, collapse = "\n"), 300, keep = keep), "\n")[[1]]
    expect_true(all(out[!grepl("cut here", out)] %in% rows))
  }
})
