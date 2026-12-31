# test-core-scores.R: hr_scores() and hr_scores_read() (R/core-bench-scores.R).
#
# The CSV files under fixtures/scores/ start with a byte order mark and end
# their lines with CRLF, as a spreadsheet saving "CSV UTF-8" writes them.
# export.csv reads cleanly; problems.csv holds a draft row, a repeated item
# and rater pair and a value off the scale; repeated.csv holds a pair scored
# twice, with completion times.
#
# The HMAC literal is test case 2 of RFC 4231 (key "Jefe"), computed apart
# from harnessr.

scores_fixture <- function(name) test_path("fixtures", "scores", name)

scores_bytes_hold <- function(obj, text) {
  length(grepRaw(text, serialize(obj, NULL), fixed = TRUE)) > 0L
}

test_that("the fixtures keep their byte order mark and CRLF line ends", {
  for (f in c("export.csv", "problems.csv", "repeated.csv")) {
    b <- readBin(scores_fixture(f), "raw", file.size(scores_fixture(f)))
    expect_identical(b[1:3], as.raw(c(0xEF, 0xBB, 0xBF)))
    expect_true(length(grepRaw("\r\n", b, fixed = TRUE, all = TRUE)) > 3L)
  }
})

test_that("hr_scores_read() reads a CSV with a BOM and CRLF into the long table", {
  s <- hr_scores_read(scores_fixture("export.csv"), scale = c("pass", "fail"),
                      status = "status", started = "started", completed = "completed",
                      seconds = "seconds")
  expect_s3_class(s, "hr_scores")
  expect_s3_class(s, "data.frame")
  expect_named(s, c("item_id", "rater_id", "value", "status", "started_utc",
                    "completed_utc", "seconds", "row"))
  expect_identical(s$item_id, c("q1", "q1", "q2", "q3"))
  expect_identical(s$rater_id, c("r1", "r2", "r2", "r2"))
  expect_identical(s$value, c("pass", "fail", "pass", "fail"))
  expect_identical(s$status, c("submitted", "Submitted", "approved", "completed"))
  # The header is row 1, the quoted comment with a line end inside is one row
  # and the blank line keeps its number.
  expect_identical(s$row, c(2L, 3L, 5L, 8L))
  expect_identical(attr(s, "dropped"), c(draft = 1L, skipped = 1L))
  expect_identical(attr(s, "duplicates_dropped"), 0L)
  expect_identical(attr(s, "status_column"), "status")
  expect_identical(attr(s, "source"), "export.csv")
  expect_identical(attr(s, "scale"), c("pass", "fail"))
  expect_null(attr(s, "rubric_sha256"))
  expect_false(attr(s, "rater_hmac"))
  expect_match(attr(s, "imported_utc"), "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:]{8}Z$")
  expect_identical(attr(s, "source_sha256"),
                   digest::digest(file = scores_fixture("export.csv"), algo = "sha256"))
  expect_identical(attr(s$started_utc, "tzone"), "UTC")
  expect_identical(format(s$started_utc[3], "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                   "2026-12-01T09:03:00Z")
  expect_identical(format(s$completed_utc, "%H:%M:%S", tz = "UTC"),
                   c("09:00:40", "09:02:00", "09:04:30", "09:06:00"))
  expect_identical(s$seconds, c(40, 60, 90, 60))
  expect_false(any(grepl("\r", unlist(lapply(s, as.character)), fixed = TRUE)))
})

test_that("a file with a draft, a repeated pair and a value off the scale lists each problem once", {
  e <- tryCatch(hr_scores_read(scores_fixture("problems.csv"), scale = c("pass", "fail"),
                               status = "status"),
                hr_bad_scores = function(e) e)
  expect_s3_class(e, "hr_bad_scores")
  p <- e$problems
  expect_named(p, c("row", "item", "rater", "value", "reason"))
  expect_identical(p$row, c(6L, 7L))
  expect_identical(p$item, c("q1", "q3"))
  expect_identical(p$rater, c("r1", "r1"))
  expect_identical(p$value, c("fail", "unsure"))
  expect_match(p$reason[1], "second score from this rater; the first is at row 2", fixed = TRUE)
  expect_match(p$reason[2], "'unsure' is not on the scale", fixed = TRUE)
  expect_false(anyDuplicated(paste(p$row, p$reason)) > 0L)
  # The draft's "maybe" is off the scale too, but a draft is not a score.
  expect_false("maybe" %in% p$value)
  expect_identical(e$dropped, c(draft = 1L))
  expect_match(conditionMessage(e), "^2 problems in the scores:")
  expect_match(conditionMessage(e), "row 7 (item 'q3', rater 'r1')", fixed = TRUE)
})

test_that("a pair scored three times gives two problems, and an empty id no duplicate", {
  d <- data.frame(item_id = c("a", "a", "a", NA, NA), rater_id = c("r", "r", "r", "r", "r"),
                  value = c("x", "y", "z", "x", "x"))
  e <- tryCatch(hr_scores(d), hr_bad_scores = function(e) e)
  expect_identical(e$problems$row, c(2L, 3L, 4L, 5L))
  expect_identical(sum(grepl("second score", e$problems$reason)), 2L)
  expect_identical(sum(grepl("`item_id` is empty", e$problems$reason, fixed = TRUE)), 2L)
})

test_that("every problem of every row is collected before the one abort", {
  d <- data.frame(item_id = c("a", "", "c"), rater_id = c("r", "r", ""),
                  value = c("9", "", "x"), done = c("2026-13-01", "soon", "2026-12-01"),
                  secs = c("-1", "ten", "5"))
  e <- tryCatch(hr_scores(d, scale = "numeric", completed = "done", seconds = "secs"),
                hr_bad_scores = function(e) e)
  p <- e$problems
  expect_identical(p$row, c(1L, 1L, 2L, 2L, 2L, 2L, 3L, 3L))
  expect_true(any(grepl("`done` '2026-13-01' is not a time", p$reason, fixed = TRUE)))
  expect_true(any(grepl("`secs` '-1' is not a number of seconds", p$reason, fixed = TRUE)))
  expect_true(any(grepl("`item_id` is empty", p$reason, fixed = TRUE)))
  expect_true(any(grepl("`value` is empty", p$reason, fixed = TRUE)))
  expect_true(any(grepl("`rater_id` is empty", p$reason, fixed = TRUE)))
  expect_true(any(grepl("'x' is not a number", p$reason, fixed = TRUE)))
  expect_match(conditionMessage(e), "^8 problems in the scores:")
})

test_that("rater_key replaces ids with an HMAC-SHA256, and neither key nor id stays", {
  key <- "Jefe"
  id <- "what do ya want for nothing?"
  d <- data.frame(item_id = c("q1", "q2", "q1"),
                  rater_id = factor(c(id, id, "Dana Example <dana@example.org>")),
                  value = c("pass", "fail", "pass"))
  s <- hr_scores(d, scale = c("pass", "fail"), rater_key = key, source = "keyed")
  expect_identical(s$rater_id[1:2], rep(paste0("5bdcc146bf60754e6a042426089575c75a003f089d27",
                                               "39839dec58b964ec3843"), 2))
  expect_match(s$rater_id[3], "^[0-9a-f]{64}$")
  expect_true(attr(s, "rater_hmac"))
  for (secret in c(key, id, "Dana Example", "dana@example.org")) {
    expect_false(scores_bytes_hold(s, secret), label = secret)
    expect_false(any(grepl(secret, capture.output(print(s)), fixed = TRUE)), label = secret)
  }
  # A raw key gives the same ids as the same string.
  raw_key <- hr_scores(d, rater_key = charToRaw(key))
  expect_identical(raw_key$rater_id, s$rater_id)
  # A refusal carries replaced ids too, and no key.
  d$value[3] <- "unsure"
  e <- tryCatch(hr_scores(d, scale = c("pass", "fail"), rater_key = key),
                hr_bad_scores = function(e) e)
  expect_identical(e$problems$rater, s$rater_id[3])
  for (secret in c(key, "Dana Example")) {
    expect_false(scores_bytes_hold(e, secret), label = secret)
    expect_false(grepl(secret, conditionMessage(e), fixed = TRUE))
  }
  expect_error(hr_scores(d, rater_key = ""), class = "gr_bad_setting")
  expect_error(hr_scores(d, rater_key = NA_character_), class = "gr_bad_setting")
})

test_that("rater_key reaches hr_scores_read() and keeps the file's ids out", {
  s <- hr_scores_read(scores_fixture("export.csv"), status = "status", rater_key = "k1")
  expect_true(all(grepl("^[0-9a-f]{64}$", s$rater_id)))
  expect_false(scores_bytes_hold(s, "k1"))
  expect_false(any(c("r1", "r2") %in% unlist(lapply(s, as.character))))
  again <- hr_scores_read(scores_fixture("export.csv"), status = "status", rater_key = "k1")
  expect_identical(again$rater_id, s$rater_id)
  other <- hr_scores_read(scores_fixture("export.csv"), status = "status", rater_key = "k2")
  expect_false(any(other$rater_id %in% s$rater_id))
})

test_that("free text is dropped unless named in keep", {
  s <- hr_scores_read(scores_fixture("export.csv"), status = "status")
  expect_false("comment" %in% names(s))
  expect_false(scores_bytes_hold(s, "Wrong year"))
  expect_false(scores_bytes_hold(s, "Looks right"))
  kept <- hr_scores_read(scores_fixture("export.csv"), status = "status", keep = "comment")
  expect_identical(names(kept)[9], "comment")
  expect_identical(kept$comment[1:2], c("Looks right, I think.", "Wrong year.\nCheck the table."))
  expect_identical(kept$comment[4], "Café owner said no")
  d <- data.frame(item_id = "a", rater_id = "r", value = "x", note = "private", stringsAsFactors = FALSE)
  expect_false("note" %in% names(hr_scores(d)))
  expect_identical(hr_scores(d, keep = "note")$note, "private")
  # keep cannot bring back a column read under a fixed name, or overwrite one.
  expect_error(hr_scores(d, keep = "rater_id"), class = "gr_bad_setting")
  expect_error(hr_scores(d, keep = "row"), class = "gr_bad_setting")
  expect_error(hr_scores(d, keep = "nope"), class = "hr_bad_scores")
})

test_that("duplicates = \"last\" needs completed and keeps the latest score", {
  f <- scores_fixture("repeated.csv")
  expect_error(hr_scores_read(f, duplicates = "last"), class = "gr_bad_setting")
  expect_error(hr_scores_read(f), class = "hr_bad_scores")
  s <- hr_scores_read(f, duplicates = "last", completed = "completed")
  expect_identical(nrow(s), 3L)
  # Row 2 was completed last, though row 4 comes later in the file.
  expect_identical(s$value[s$item_id == "q1" & s$rater_id == "r1"], "fail")
  expect_identical(s$row, c(2L, 3L, 5L))
  expect_identical(attr(s, "duplicates_dropped"), 1L)
  expect_output(print(s), "repeated scores: 1 dropped, the latest kept", fixed = TRUE)

  d <- data.frame(item_id = c("a", "a", "b", "b"), rater_id = "r", value = c("1", "2", "3", "4"),
                  done = c("2026-12-01T10:00:00Z", "", "2026-12-01T10:00:00Z",
                           "2026-12-01T11:00:00+01:00"))
  e <- tryCatch(hr_scores(d, duplicates = "last", completed = "done"),
                hr_bad_scores = function(e) e)
  expect_identical(e$problems$row, c(2L, 4L))
  expect_match(e$problems$reason[1], "`done` is empty", fixed = TRUE)
  expect_match(e$problems$reason[2], "the same as at row 3", fixed = TRUE)
})

test_that("a rubric scale accepts only its levels and records rubric_sha256", {
  r <- hr_rubric("How well does the summary keep the source's findings?",
                 levels = 5:1, scale = "ordinal", pass_levels = c(5, 4), id = "five")
  d <- data.frame(item_id = c("a", "b", "c"), rater_id = "r", value = c(5, 4, 1))
  s <- hr_scores(d, scale = r)
  expect_identical(s$value, c("5", "4", "1"))
  expect_identical(attr(s, "rubric_sha256"), r$rubric_sha256)
  expect_s3_class(attr(s, "scale"), "hr_rubric")
  expect_output(print(s), sprintf("rubric five, rubric_sha256 %s", substr(r$rubric_sha256, 1, 12)),
                fixed = TRUE)
  d$value <- c("5", "6", "4.0")
  e <- tryCatch(hr_scores(d, scale = r), hr_bad_scores = function(e) e)
  expect_identical(e$problems$value, c("6", "4.0"))
  expect_match(e$problems$reason, "is not a level of the rubric")
  pf <- hr_rubric("Right?")
  expect_error(hr_scores(data.frame(item_id = "a", rater_id = "r", value = "Pass"), scale = pf),
               class = "hr_bad_scores")
  changed <- r
  changed$levels <- c("5", "4", "3", "2", "1", "0")
  expect_error(hr_scores(d, scale = changed), class = "hr_rubric_hash_mismatch")
})

test_that("a character scale and \"numeric\" behave as documented", {
  d <- data.frame(item_id = c("a", "b", "c"), rater_id = "r", value = c(" 1", "5", "3"))
  s <- hr_scores(d, scale = 1:5)
  expect_identical(s$value, c("1", "5", "3"))
  expect_identical(attr(s, "scale"), c("1", "2", "3", "4", "5"))
  expect_error(hr_scores(d, scale = 1:3), class = "hr_bad_scores")
  expect_error(hr_scores(d, scale = c("a", "a")), class = "gr_bad_setting")
  expect_error(hr_scores(d, scale = c(1, 2.5)), class = "gr_bad_setting")
  expect_error(hr_scores(d, scale = list("a")), class = "gr_bad_setting")

  n <- hr_scores(data.frame(item_id = c("a", "b", "c"), rater_id = "r",
                            value = c("4.5", " 3 ", "-1e1")), scale = "numeric")
  expect_identical(n$value, c(4.5, 3, -10))
  expect_identical(attr(n, "scale"), "numeric")
  expect_output(print(n), "scale: numeric", fixed = TRUE)
  bad <- data.frame(item_id = letters[1:5], rater_id = "r",
                    value = c("high", "0x10", "Inf", "NaN", "1,5"))
  e <- tryCatch(hr_scores(bad, scale = "numeric"), hr_bad_scores = function(e) e)
  expect_identical(e$problems$value, bad$value)
  expect_true(all(grepl("is not a number", e$problems$reason)))
  num <- hr_scores(data.frame(item_id = c("a", "b"), rater_id = "r", value = c(1 / 3, 2)),
                   scale = "numeric")
  expect_identical(num$value, c(1 / 3, 2))
  expect_error(hr_scores(data.frame(item_id = "a", rater_id = "r", value = Inf), scale = "numeric"),
               class = "hr_bad_scores")

  any_text <- hr_scores(data.frame(item_id = c("a", "b"), rater_id = "r", value = c("odd", "even")))
  expect_identical(any_text$value, c("odd", "even"))
  expect_null(attr(any_text, "scale"))
  expect_output(print(any_text), "none given, any filled value", fixed = TRUE)
})

test_that("without a status column every row is kept, and print says so", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "r", value = "x", status = "draft")
  s <- hr_scores(d)
  expect_identical(nrow(s), 2L)
  expect_identical(s$status, c(NA_character_, NA_character_))
  expect_identical(attr(s, "dropped"), stats::setNames(integer(0), character(0)))
  expect_null(attr(s, "status_column"))
  expect_output(print(s), "status: no status column, so every row was kept", fixed = TRUE)
  st <- hr_scores(d, status = "status", keep_status = "DRAFT")
  expect_identical(nrow(st), 2L)
  none <- hr_scores(d, status = "status")
  expect_identical(nrow(none), 0L)
  expect_identical(attr(none, "dropped"), c(draft = 2L))
  expect_output(print(none), "0 scores from 0 raters on 0 items", fixed = TRUE)
  expect_output(print(none), "dropped 2 (draft 2)", fixed = TRUE)
  blank <- hr_scores(data.frame(item_id = "a", rater_id = "r", value = "x", status = ""),
                     status = "status")
  expect_identical(attr(blank, "dropped"), c("(empty)" = 1L))
})

test_that("times read with offsets, fractions and dates alone", {
  d <- data.frame(item_id = letters[1:5], rater_id = "r", value = "x",
                  t = c("2026-12-01T10:00:00Z", "2026-12-01 10:00", "2026-12-01",
                        "2026-12-01T10:00:00.5+01:00", "2026-12-01T10:00:00-0530"))
  s <- hr_scores(d, started = "t")
  expect_identical(format(s$started_utc, "%Y-%m-%d %H:%M:%OS1", tz = "UTC"),
                   c("2026-12-01 10:00:00.0", "2026-12-01 10:00:00.0", "2026-12-01 00:00:00.0",
                     "2026-12-01 09:00:00.5", "2026-12-01 15:30:00.0"))
  bad <- data.frame(item_id = letters[1:5], rater_id = "r", value = "x",
                    t = c("2026-02-31", "2026-12-01T24:00:00Z", "12/01/2026", "2026-12-01T10:00+15:00",
                          "1764583200"))
  e <- tryCatch(hr_scores(bad, started = "t"), hr_bad_scores = function(e) e)
  expect_identical(e$problems$row, 1:5)
  posix <- hr_scores(data.frame(item_id = "a", rater_id = "r", value = "x",
                                t = as.POSIXct("2026-12-01 10:00:00", tz = "America/Chicago")),
                     completed = "t")
  expect_identical(format(posix$completed_utc, "%H:%M", tz = "UTC"), "16:00")
})

test_that("a column the arguments name must be there, once", {
  d <- data.frame(item_id = "a", rater_id = "r", value = "x")
  e <- tryCatch(hr_scores(d, value = "grade", status = "state"), hr_bad_scores = function(e) e)
  expect_identical(e$problems$reason,
                   c("There is no column `grade`.", "There is no column `state`."))
  expect_identical(e$problems$row, c(NA_integer_, NA_integer_))
  twice <- data.frame(a = "a", b = "r", c = "x", c = "y", check.names = FALSE)
  expect_error(hr_scores(twice, item = "a", rater = "b", value = "c"), class = "hr_bad_scores")
  expect_error(hr_scores(list(item_id = "a")), class = "gr_bad_setting")
  expect_error(hr_scores(d, item = c("a", "b")), class = "gr_bad_setting")
  expect_error(hr_scores(d, duplicates = "first"), class = "gr_bad_setting")
  expect_error(hr_scores(d, source = 1), class = "gr_bad_setting")
})

test_that("source_sha256 covers the columns read, not the ones dropped", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "r", value = c("x", "y"),
                  note = c("one", "two"))
  h <- attr(hr_scores(d), "source_sha256")
  expect_match(h, "^[0-9a-f]{64}$")
  expect_identical(h, harnessr:::canonical_sha256(list(
    item_id = I(c("a", "b")), rater_id = I(c("r", "r")), value = I(c("x", "y")))))
  d2 <- d
  d2$note <- c("three", "four")
  expect_identical(attr(hr_scores(d2), "source_sha256"), h)
  d2$value[2] <- "z"
  expect_false(identical(attr(hr_scores(d2), "source_sha256"), h))
  expect_false(identical(attr(hr_scores(d, keep = "note"), "source_sha256"), h))
})

test_that("hr_scores_read() refuses files it cannot read as UTF-8 CSV", {
  f <- withr::local_tempfile(fileext = ".csv")
  writeBin(as.raw(c(0x69, 0x74, 0x65, 0x6d, 0x0a, 0xe9, 0x0a)), f)
  expect_error(hr_scores_read(f), class = "hr_bad_scores")
  writeBin(raw(0), f)
  expect_error(hr_scores_read(f), class = "hr_bad_scores")
  writeBin(as.raw(c(0xEF, 0xBB, 0xBF)), f)
  expect_error(hr_scores_read(f), class = "hr_bad_scores")
  expect_error(hr_scores_read(file.path(tempdir(), "no-such-scores.csv")), class = "gr_bad_setting")
  expect_error(hr_scores_read(scores_fixture("export.csv"), "status"), class = "gr_bad_setting")
  expect_error(hr_scores_read(scores_fixture("export.csv"), data = 1), class = "gr_bad_setting")
  expect_error(hr_scores_read(scores_fixture("export.csv"), status = "status", source = 2),
               class = "gr_bad_setting")
  # A row with a cell too many or too few is listed, not wrapped or shifted.
  writeLines(c("item_id,rater_id,value", "a,r,x", "b,r,x,extra", "c,r", "", "d,r,x"), f)
  e <- tryCatch(hr_scores_read(f), hr_bad_scores = function(e) e)
  expect_identical(e$problems$row, c(3L, 4L))
  expect_identical(e$problems$reason, c("The row has 4 cells; the header has 3.",
                                        "The row has 2 cells; the header has 3."))
  writeLines(c("item_id,rater_id", "a,r,x", "b,r,y"), f)
  expect_error(hr_scores_read(f, value = "rater_id"), class = "hr_bad_scores")
  writeLines(c("item_id,rater_id,value", "a,r,\"x", "b,r,y"), f)
  expect_error(hr_scores_read(f), "quote mark is left open", class = "hr_bad_scores")
  # A last line without a line end reads.
  writeBin(charToRaw("item_id,rater_id,value\na,r,x"), f)
  expect_identical(hr_scores_read(f)$value, "x")
  own <- hr_scores_read(scores_fixture("export.csv"), status = "status", source = "my export")
  expect_identical(attr(own, "source"), "my export")
})

test_that("a CSV with LF line ends and no BOM reads the same", {
  lf <- withr::local_tempfile(fileext = ".csv")
  b <- readBin(scores_fixture("export.csv"), "raw", file.size(scores_fixture("export.csv")))
  txt <- gsub("\r\n", "\n", rawToChar(b[-(1:3)]), fixed = TRUE)
  writeBin(charToRaw(txt), lf)
  a <- hr_scores_read(scores_fixture("export.csv"), status = "status", keep = "comment")
  z <- hr_scores_read(lf, status = "status", keep = "comment")
  expect_identical(lapply(z, identity), lapply(a, identity))
  expect_false(identical(attr(z, "source_sha256"), attr(a, "source_sha256")))
})

test_that("print shows counts, scale, status, source and its hash", {
  s <- hr_scores_read(scores_fixture("export.csv"), scale = c("pass", "fail"),
                      status = "status", rater_key = "k")
  out <- capture.output(print(s))
  expect_identical(out[1], "<hr_scores> 4 scores from 2 raters on 3 items")
  expect_identical(out[2], "  scale: one of \"pass\", \"fail\"")
  expect_match(out[3], "status: column `status`, kept submitted, complete, completed, approved; dropped 2 (draft 1, skipped 1)",
               fixed = TRUE)
  expect_true("  rater ids: HMAC-SHA256 under a key not stored" %in% out)
  expect_true(any(grepl(sprintf("source: \"export.csv\", source_sha256 %s",
                                substr(attr(s, "source_sha256"), 1, 12)), out, fixed = TRUE)))
  capture.output(shown <- withVisible(print(s)))
  expect_false(shown$visible)
  expect_identical(shown$value, s)
})

test_that("without source, the source attribute is NA and print says not given", {
  # attr() matches a name by prefix when no attribute has the exact name, so
  # a missing `source` would return `source_sha256`.
  s <- hr_scores(data.frame(item_id = "a", rater_id = "r", value = "x"))
  expect_identical(attr(s, "source"), NA_character_)
  expect_identical(attr(s, "source", exact = TRUE), NA_character_)
  out <- capture.output(print(s))
  expect_true(any(grepl(sprintf("  source: not given, source_sha256 %s",
                                substr(attr(s, "source_sha256"), 1, 12)), out, fixed = TRUE)))
  # A table whose source attribute was removed prints the same.
  attr(s, "source") <- NULL
  expect_true(any(grepl("  source: not given, ", capture.output(print(s)), fixed = TRUE)))
})

test_that("with rater_key, source_sha256 of a data frame cannot confirm a guessed id", {
  d <- data.frame(item_id = c("q1", "q2"), rater_id = "ana.secret@example.org",
                  value = c("pass", "fail"))
  s <- hr_scores(d, rater_key = "k", scale = c("pass", "fail"))
  h <- attr(s, "source_sha256")
  guess <- function(id) {
    harnessr:::canonical_sha256(list(item_id = I(s$item_id), rater_id = I(rep(id, 2)),
                                     value = I(s$value)))
  }
  for (id in c("bob@example.org", "ana.secret@example.org")) {
    expect_false(identical(guess(id), h), label = id)
  }
  # The hash covers the ids that replace the originals, so the key holder
  # can recompute it, and another key gives another hash.
  expect_identical(h, guess(s$rater_id[1]))
  expect_false(identical(attr(hr_scores(d, rater_key = "k2"), "source_sha256"), h))
  # Without a key the hash is over the columns as given.
  expect_identical(attr(hr_scores(d), "source_sha256"), guess("ana.secret@example.org"))
})

test_that("a quote mark inside a cell is refused, not read as the start of a quoted part", {
  f <- withr::local_tempfile(fileext = ".csv")
  # read.csv() alone reads `x"y,z"` as the one cell `xy,z`.
  writeBin(charToRaw("item_id,rater_id,value\na,r,x\"y,z\"\nb,r,ok\nc,r,\"u\"v\n"), f)
  e <- tryCatch(hr_scores_read(f), hr_bad_scores = function(e) e)
  expect_s3_class(e, "hr_bad_scores")
  expect_identical(e$problems$row, c(2L, 4L))
  expect_match(e$problems$reason, "A quote mark is inside a cell", fixed = TRUE)
  # Quoted cells that follow the rules still read: a comma, a doubled quote
  # mark, a line end, an empty quoted cell, and CRLF line ends.
  writeBin(charToRaw(paste0("item_id,rater_id,value,note\r\n",
                            "\"a,1\",r,\"say \"\"hi\"\"\",\"two\nlines\"\r\n",
                            "b,\"r\",ok,\"\"\r\n",
                            "c,r,\"x\"\"y\",\r\n")), f)
  s <- hr_scores_read(f, keep = "note")
  expect_identical(s$item_id, c("a,1", "b", "c"))
  expect_identical(s$value, c("say \"hi\"", "ok", "x\"y"))
  expect_identical(s$note, c("two\nlines", NA, NA))
  expect_identical(s$row, 2:4)
})

test_that("two column arguments may not name the same column", {
  d <- data.frame(a = c("q", "r"), v = c("1", "2"))
  expect_error(hr_scores(d, item = "a", rater = "a", value = "v"),
               "`item` and `rater` name the same column, `a`.", fixed = TRUE,
               class = "gr_bad_setting")
  expect_error(hr_scores(d, item = "a", rater = "v", value = "v"),
               "`rater` and `value` name the same column, `v`.", fixed = TRUE,
               class = "gr_bad_setting")
  d$t <- "2026-12-01"
  expect_error(hr_scores(d, item = "a", rater = "v", value = "t", started = "t",
                         completed = "t"),
               "`value`, `started` and `completed` name the same column, `t`.",
               fixed = TRUE, class = "gr_bad_setting")
  # The defaults count too: a rater column named like the item column.
  expect_error(hr_scores(data.frame(item_id = "q", value = "1"), rater = "item_id"),
               class = "gr_bad_setting")
})

test_that("a line of spaces is skipped as an empty row, and a short row names its cells", {
  f <- withr::local_tempfile(fileext = ".csv")
  writeBin(charToRaw("item_id,rater_id,value\r\nq1,r1,1\r\n   \r\n\t\r\n , ,\r\nq2,r1,2\r\n"), f)
  s <- hr_scores_read(f)
  expect_identical(s$item_id, c("q1", "q2"))
  expect_identical(s$row, c(2L, 6L))
  writeLines(c("item_id,rater_id,value", "q1", "q2,r1,2"), f)
  e <- tryCatch(hr_scores_read(f), hr_bad_scores = function(e) e)
  expect_identical(e$problems$reason, "The row has 1 cell; the header has 3.")
})

test_that("a column with no encoding mark is hashed the same in a C locale", {
  bare <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  d <- data.frame(a = bare, stringsAsFactors = FALSE)
  got <- withr::with_locale(c(LC_CTYPE = "C"), harnessr:::scores_hashed_columns(d, "a"))
  expect_identical(hr_hash(got), hr_hash(harnessr:::scores_hashed_columns(d, "a")))
})

test_that("64-bit integer columns are read as their values", {
  d <- data.frame(q = c(1, 1, 100000), r = c(7, 8, 7), v = c(5, 4, 1), s = c(30, 60, 90))
  wide <- d
  wide[] <- lapply(d, as_int64)
  read <- function(d, ...) hr_scores(d, item = "q", rater = "r", value = "v", seconds = "s", ...)
  for (scale in list(1:5, "numeric", NULL)) {
    want <- read(d, scale = scale)
    got <- read(wide, scale = scale)
    expect_identical(as.list(got)[1:8], as.list(want)[1:8])
    expect_identical(attr(got, "source_sha256"), attr(want, "source_sha256"))
  }
  # Every digit of a long id is kept, where a double may round it.
  wide$q <- as_int64(c("9007199254740993", "9007199254740992", "-5"))
  expect_identical(read(wide)$item_id, c("9007199254740993", "9007199254740992", "-5"))
  wide$v[2] <- as_int64(NA)
  expect_error(read(wide), "`v` is empty", class = "hr_bad_scores")
  # A kept column stays as it was given.
  wide <- data.frame(item_id = "a", rater_id = c("x", "y"), value = 1)
  wide$n <- as_int64(c(3, 4))
  expect_identical(hr_scores(wide, keep = "n")$n, as_int64(c(3, 4)))
})

test_that("a time difference in `seconds` is read in its own unit", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "r", value = 1)
  start <- as.POSIXct("2026-12-01 10:00:00", tz = "UTC")
  d$took <- (start + c(300, 600)) - start
  expect_identical(units(d$took), "mins")
  expect_equal(hr_scores(d, seconds = "took")$seconds, c(300, 600))
  d$took <- as.difftime(c(0.5, 2), units = "hours")
  expect_equal(hr_scores(d, seconds = "took")$seconds, c(1800, 7200))
  d$took <- as.difftime(c(30, NA), units = "secs")
  expect_equal(hr_scores(d, seconds = "took")$seconds, c(30, NA))
  d$took <- as.difftime(c(-1, 2), units = "mins")
  expect_error(hr_scores(d, seconds = "took"), "'-60' is not a number of seconds", class = "hr_bad_scores")
})

test_that("a scale in 64-bit integers is read as its values", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "r", value = c(1, 3))
  # All but the time each table was made at, which the clock may tick between.
  make <- function(scale) {
    s <- hr_scores(d, scale = scale)
    expect_false(is.null(attr(s, "imported_utc")))
    attr(s, "imported_utc") <- NULL
    s
  }
  expect_identical(make(as_int64(1:3)), make(1:3))
})

test_that("a status that differs in the case of an accented letter is kept in a C locale", {
  d <- data.frame(item_id = c("a", "b"), rater_id = "r", value = c("1", "2"),
                  state = c("VALID\u00c9", "brouillon"), stringsAsFactors = FALSE)
  got <- function() hr_scores(d, status = "state", keep_status = "valid\u00e9")$item_id
  expect_identical(got(), "a")
  expect_identical(withr::with_locale(c(LC_CTYPE = "C"), got()), "a")
})

test_that("hr_scores_read() reads UTF-8 in a C locale as in any other", {
  f <- withr::local_tempfile(fileext = ".csv")
  txt <- enc2utf8(paste0("\"item_id\",\"rater_id\",value,\"not\u00e9, b\"\r\n",
                         "\"caf\u00e9, \"\"x\"\"\",r1,\u00e9,\u00fc\r\n\"two\nlines\",r1,b,\r\n"))
  read <- function() {
    s <- hr_scores_read(f, scale = c("\u00e9", "b"), keep = "not\u00e9, b", source = "x")
    list(names(s), s$item_id, s$value, s[["not\u00e9, b"]], s$row, attr(s, "source_sha256"),
         attr(hr_scores_consensus(s), "scores_sha256"))
  }
  for (mark in list(raw(0), as.raw(c(0xEF, 0xBB, 0xBF)))) {
    writeBin(c(mark, charToRaw(txt)), f)
    here <- read()
    in_c <- withr::with_locale(c(LC_CTYPE = "C"), read())
    expect_identical(in_c, here)
    expect_identical(lapply(in_c[[2]], charToRaw),
                     lapply(enc2utf8(c("caf\u00e9, \"x\"", "two\nlines")), charToRaw))
    expect_identical(in_c[[1]][9], "not\u00e9, b")
    expect_identical(in_c[[6]], harnessr:::sha256_hex(c(mark, charToRaw(txt))))
  }
})
