# test-fix2-core-context-observation.R: a tool output over its cap that holds
# a byte that is not valid UTF-8 is still cut on its lines, not replaced by
# "NA".

latin1_line <- function() rawToChar(as.raw(c(0x6c, 0x69, 0x6e, 0x65, 0x20, 0xe9, 0x20, 0x6f, 0x6b)))

test_that("an output over the cap with a Latin-1 byte keeps its lines", {
  bad <- paste(rep(latin1_line(), 800), collapse = "\n")
  expect_false(validUTF8(bad))
  expect_no_warning(out <- hr_observation_cap(bad, 100))
  txt <- as.character(out)
  expect_true(attr(out, "truncated"))
  expect_true(validUTF8(txt))
  expect_false(grepl("^NA\n", txt))
  lines <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  expect_identical(lines[1], "line é ok")
  expect_identical(lines[length(lines)], "line é ok")
  expect_gt(length(lines), 4L)
  expect_lte(hr_count_tokens(txt), 100)
  marker <- grep("^\\[\\.\\.\\.", lines, value = TRUE)
  expect_length(marker, 1L)
  cut <- as.integer(sub("^\\[\\.\\.\\. (\\d+) lines, about (\\d+) tokens.*$", "\\1", marker))
  tok <- as.integer(sub("^\\[\\.\\.\\. (\\d+) lines, about (\\d+) tokens.*$", "\\2", marker))
  expect_identical(cut, 800L - (length(lines) - 1L))
  expect_gt(tok, 1000L)
  expect_identical(attr(out, "tokens"), as.integer(hr_count_tokens(bad)))
})

test_that("a stray byte among valid lines does not lose the output", {
  rows <- sprintf("row %04d ok", 1:1200)
  rows[600] <- rawToChar(as.raw(c(0x62, 0x61, 0x64, 0x20, 0xff, 0x20, 0x62, 0x79, 0x74, 0x65)))
  bad <- paste(rows, collapse = "\n")
  expect_no_warning(out <- hr_observation_cap(bad, 150))
  lines <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
  expect_identical(lines[1], "row 0001 ok")
  expect_identical(lines[length(lines)], "row 1200 ok")
  expect_lte(hr_count_tokens(out), 150)
})

test_that("head, tail and the cut inside one line all survive a bad byte", {
  bad <- paste(rep(latin1_line(), 800), collapse = "\n")
  for (keep in c("head", "tail")) {
    expect_no_warning(out <- hr_observation_cap(bad, 100, keep = keep))
    lines <- strsplit(as.character(out), "\n", fixed = TRUE)[[1]]
    expect_true(validUTF8(as.character(out)))
    expect_gt(sum(lines == "line é ok"), 3L)
    expect_match(lines[if (keep == "head") length(lines) else 1L], "^\\[\\.\\.\\. \\d+ lines, about")
  }
  one <- paste(rep(latin1_line(), 800), collapse = " ")
  for (keep in c("both", "head", "tail")) {
    expect_no_warning(out <- hr_observation_cap(one, 100, keep = keep))
    txt <- as.character(out)
    expect_true(validUTF8(txt))
    expect_false(grepl("(^|\n)NA(\n|$)", txt))
    expect_match(txt, "line é ok", fixed = TRUE)
    expect_false(grepl("about 0 tokens", txt, fixed = TRUE))
  }
})

test_that("the spill file holds the bytes as they arrived", {
  dir <- withr::local_tempdir()
  bad <- paste(rep(latin1_line(), 800), collapse = "\n")
  out <- hr_observation_cap(bad, 100, dir = dir)
  spill <- attr(out, "spill")
  expect_true(file.exists(spill))
  expect_identical(readBin(spill, "raw", file.size(spill)), charToRaw(bad))
  expect_identical(basename(spill),
                   paste0("observation-", substr(hr_hash(bad), 1L, 16L), ".txt"))
  expect_match(as.character(out), spill, fixed = TRUE)
})

test_that("an output within the cap comes back unchanged, bad byte and all", {
  small <- paste(rep(latin1_line(), 3), collapse = "\n")
  out <- hr_observation_cap(small, 100)
  expect_false(attr(out, "truncated"))
  expect_identical(charToRaw(as.character(out)), charToRaw(small))
  expect_identical(charToRaw(as.character(hr_observation_cap(small, Inf))), charToRaw(small))
})

test_that("the coding agent's cap sends the model the output, not NA", {
  bad <- paste(rep(latin1_line(), 800), collapse = "\n")
  obs <- ag_cap_observation(ag_observation(bad), list(observation_cap = 100))
  expect_false(grepl("^NA\n", obs$text))
  # The agent may already have replaced the byte. Either way the lines are there.
  expect_match(obs$text, "^line . ok\nline . ok\n")
  expect_match(obs$text, "\\d+ lines, about \\d+ tokens, cut here")
  expect_true(validUTF8(obs$text))
})
