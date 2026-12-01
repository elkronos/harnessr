# gr_review_sheet(): blind sheets for the outputs a review sample chose,
# dealt out to reviewers.

# Two arms with names a sheet must never show, 12 items, 5 runs each. Arm
# "arm_alpha" answers right on every item; "arm_beta" on the even ones.
rsheet_bench <- function() {
  ids <- sprintf("q%02d", 1:12)
  ref <- hr_reference(items = stats::setNames(as.list(sprintf("What is %d plus %d?", 1:12, 1:12)),
                                              ids),
                      labels = as.character(2 * (1:12)), cluster = rep(letters[1:4], 3),
                      split = "test")
  cl <- hr_mock_client(function(messages, params) {
    txt <- messages[[1]]$content
    k <- as.integer(sub(".*What is ([0-9]+) plus.*", "\\1", txt))
    if (startsWith(txt, "alpha") || k %% 2 == 0) as.character(2 * k) else as.character(2 * k + 1)
  })
  alpha <- hr_arm("arm_alpha", function(item, ctx) ctx$call(paste("alpha", item))$text)
  beta <- hr_arm("arm_beta", function(item, ctx) ctx$call(paste("beta", item))$text)
  list(bench = hr_benchmark(list(alpha, beta), ref, runs = 5, client = cl), ref = ref)
}

rsheet_outputs <- function(b, queue) {
  out <- hr_bench_outputs(b$bench, queue)
  out$question <- unlist(b$ref$items)[out$item]
  out$reference <- unlist(b$ref$labels)[match(out$item, b$ref$ids)]
  out
}

rsheet_path <- function(name = "review.csv") {
  dir <- tempfile("rsheet-")
  dir.create(dir)
  file.path(dir, name)
}

rsheet_read <- function(file) {
  utils::read.csv(file, fileEncoding = "UTF-8-BOM", colClasses = "character",
                  check.names = FALSE, na.strings = "")
}

test_that("the sheet shows no arm, verdict, run or draw detail", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 24, strata = "arm", overlap = 0.25, unit = "run", seed = 11)
  out <- rsheet_outputs(b, q)
  # Columns a careless join would bring along.
  out$correct <- b$bench$correct[out$row]
  out$verdict <- "pass"
  out$judge <- "fail"
  out$stratum <- q$stratum
  out$inclusion_prob <- q$inclusion_prob
  r <- hr_rubric("Is the sum right?", id = "sum-right")
  path <- rsheet_path()
  sheet <- suppressMessages(gr_review_sheet(q, out, path, rubric = r, reviewers = c("r01", "r02")))

  expect_identical(names(sheet), c("item_id", "reviewer", "question", "candidate", "reference",
                                   "rubric_id", "rubric_sha256", "verdict", "note"))
  expect_true(all(is.na(sheet$verdict)))
  files <- attr(sheet, "paths")[1:2]
  guide <- attr(sheet, "paths")[3]
  text <- c(unlist(lapply(files, readLines, warn = FALSE)), readLines(guide))
  for (secret in c("arm_alpha", "arm_beta", "stratum", "inclusion_prob", "draw_seed",
                   "double_labelled", "ledger_id", "correct")) {
    expect_false(any(grepl(secret, text, fixed = TRUE)), info = secret)
  }
  for (id in q$ledger_id) expect_false(any(grepl(id, text, fixed = TRUE)), info = id)
  expect_true(all(grepl("^rv[0-9a-f]{12}$", sheet$item_id)))
  expect_true(any(grepl(r$rubric_sha256, readLines(guide), fixed = TRUE)))
  expect_true(any(grepl("verdict  one of: pass, fail", readLines(guide), fixed = TRUE)))
  # The assignment, kept from the reviewers, maps each id back to its run.
  a <- attr(sheet, "assignment")
  back <- a[match(sheet$item_id, a$item_id), ]
  expect_identical(sheet$candidate, out$output[match(back$ledger_id, out$ledger_id)])
  expect_setequal(a$ledger_id, q$ledger_id)
})

test_that("the order is shuffled by seed", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 30, unit = "run", seed = 5)
  out <- rsheet_outputs(b, q)
  write <- function(seed = NULL) {
    path <- rsheet_path()
    s <- suppressMessages(gr_review_sheet(q, out, path, reviewers = 1, seed = seed))
    a <- attr(s, "assignment")
    list(ledger = a$ledger_id, bytes = readBin(attr(s, "paths")[1], "raw", 1e6))
  }
  one <- write(9)
  again <- write(9)
  other <- write(10)
  expect_identical(one$bytes, again$bytes)
  expect_identical(one$ledger, again$ledger)
  expect_false(identical(one$ledger, other$ledger))
  expect_setequal(one$ledger, other$ledger)
  # Not the queue's own order, and the default seed is the queue's.
  expect_false(identical(one$ledger, q$ledger_id))
  expect_identical(write()$ledger, write(5)$ledger)
  # Your random state is left alone.
  set.seed(1)
  before <- .Random.seed
  write(3)
  expect_identical(.Random.seed, before)
})

test_that("shared rows go to one fixed pair, the rest to one reviewer each", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 40, overlap = 0.25, unit = "run", seed = 21)
  expect_identical(sum(q$double_labelled), 10L)
  out <- rsheet_outputs(b, q)
  path <- rsheet_path()
  sheet <- suppressMessages(gr_review_sheet(q, out, path, reviewers = c("ana", "ben", "cy")))
  files <- attr(sheet, "paths")[1:3]
  expect_identical(basename(files), c("review_ana.csv", "review_ben.csv", "review_cy.csv"))
  a <- attr(sheet, "assignment")
  per_file <- lapply(files, function(f) {
    a$ledger_id[match(rsheet_read(f)$item_id, a$item_id)]
  })
  shared <- q$ledger_id[q$double_labelled]
  alone <- q$ledger_id[!q$double_labelled]
  # Each shared run is on the first two reviewers' sheets, once each, and
  # on no other.
  for (id in shared) {
    expect_identical(vapply(per_file, function(p) sum(p == id), integer(1)), c(1L, 1L, 0L))
  }
  # Every other run is on exactly one sheet.
  for (id in alone) {
    expect_identical(sum(vapply(per_file, function(p) sum(p == id), integer(1))), 1L)
  }
  # The work is about even: 10 shared + 30 alone over three people.
  expect_identical(lengths(per_file), c(17L, 17L, 16L))
  # Nothing on a sheet marks the shared rows.
  for (f in files) {
    expect_identical(names(rsheet_read(f)), c("item_id", "reviewer", "question", "candidate",
                                              "reference", "verdict", "note"))
  }
  expect_identical(sort(a$ledger_id[a$double_labelled]), sort(rep(shared, 2)))
})

test_that("double-labelled rows with one reviewer are refused", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 20, overlap = 0.2, unit = "run", seed = 3)
  out <- rsheet_outputs(b, q)
  expect_error(gr_review_sheet(q, out, rsheet_path(), reviewers = 1), class = "gr_review_overlap")
  expect_error(gr_review_sheet(q, out, rsheet_path(), reviewers = "solo"),
               class = "gr_review_overlap")
  # Two numbered reviewers are enough, with the files gr_label_sheet() names.
  s <- suppressMessages(gr_review_sheet(q, out, rsheet_path(), reviewers = 2))
  expect_identical(basename(attr(s, "paths")[1:2]), c("review_r1.csv", "review_r2.csv"))
  expect_setequal(unique(s$reviewer), c("1", "2"))
  # Without overlap one reviewer gets every row.
  q0 <- hr_review_sample(b$bench, 20, unit = "run", seed = 3)
  s0 <- suppressMessages(gr_review_sheet(q0, rsheet_outputs(b, q0), rsheet_path()))
  expect_identical(basename(attr(s0, "paths")[1]), "review.csv")
  expect_identical(nrow(s0), 20L)
  expect_identical(unique(s0$reviewer), "1")
})

test_that("blind = FALSE shows the arm, and only on a triage sample", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 10, unit = "run", seed = 2)
  out <- rsheet_outputs(b, q)
  expect_error(gr_review_sheet(q, out, rsheet_path(), blind = FALSE), class = "gr_bad_setting")
  tq <- hr_review_sample(b$bench, 10, purpose = "triage", priority = !b$bench$correct,
                         unit = "run", seed = 2)
  tout <- rsheet_outputs(b, tq)
  tout$judge_reason <- "looked fine"
  s <- suppressMessages(gr_review_sheet(tq, tout, rsheet_path(), blind = FALSE))
  expect_true(all(c("arm", "item", "run", "model_judge_reason") %in% names(s)))
  expect_false(any(c("stratum", "inclusion_prob", "draw_seed", "priority", "ledger_id",
                     "double_labelled") %in% names(s)))
  expect_setequal(s$arm, tq$arm)
})

test_that("settings and outputs are checked", {
  b <- rsheet_bench()
  q <- hr_review_sample(b$bench, 10, unit = "run", seed = 2)
  out <- rsheet_outputs(b, q)
  expect_error(gr_review_sheet(as.data.frame(q), out, rsheet_path()), class = "gr_bad_setting")
  expect_error(gr_review_sheet(q, out[-1, ], rsheet_path()), "has no row for run",
               class = "gr_bad_setting")
  expect_error(gr_review_sheet(q, out), class = "gr_bad_setting")
  expect_error(gr_review_sheet(q, out, rsheet_path(), seed = 1.5), class = "gr_bad_setting")
  expect_error(gr_review_sheet(q, out, rsheet_path(), reviewers = c("a", "A")),
               class = "gr_bad_setting")
  # A run with no reply is shown as such, to be graded.
  out$output[1] <- NA
  s <- suppressMessages(gr_review_sheet(q, out, rsheet_path()))
  a <- attr(s, "assignment")
  row1 <- s$candidate[s$item_id == a$item_id[a$ledger_id == out$ledger_id[1]]]
  expect_match(row1, "^\\(no reply")
})
