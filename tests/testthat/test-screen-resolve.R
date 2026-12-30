# test-screen-resolve.R: unclear records settled by rule or by a second model,
# and screening that stops by rule. Offline: every reply is scripted.

sr_reply <- function(decision, reason = "Said so.") {
  sprintf('{"decision":"%s","reason":"%s","criterion":%s,"quote":null}', decision, reason,
          if (decision == "exclude") '"Not randomised"' else "null")
}
sr_files <- function(n, env = parent.frame()) {
  dir <- withr::local_tempdir(.local_envir = env)
  f <- file.path(dir, sprintf("s%03d.txt", seq_len(n)))
  for (i in seq_len(n)) writeLines(sprintf("Study number %d compared two groups of adults.", i), f[i])
  f
}
# Replies by study number and how many times that study was asked about.
sr_client <- function(fun) {
  asked <- new.env()
  hr_mock_client(function(messages, params) {
    txt <- paste(unlist(messages), collapse = " ")
    id <- sub(".*Study number ([0-9]+).*", "\\1", txt)
    k <- (if (is.null(asked[[id]])) 0L else asked[[id]]) + 1L
    assign(id, k, envir = asked)
    fun(as.integer(id), k, params$model)
  })
}
sr_screen <- function(f, client, ...) {
  suppressMessages(gr_screen(f, question = "Does it work?", include = "Randomised",
                             exclude = "Not randomised", client = client, ...))
}
# 1 is clear; 2 comes back include twice, 3 exclude twice, 4 splits.
sr_draws <- function(id, k, model) {
  if (k == 1L) return(sr_reply(if (id == 1L) "include" else "unclear"))
  sr_reply(switch(id, "include", "include", "exclude", if (k == 2L) "include" else "exclude"))
}

test_that("by default an unclear record waits for a person, and nothing is asked twice", {
  f <- sr_files(4)
  cl <- sr_client(sr_draws)
  s <- sr_screen(f, cl)
  expect_identical(s$table$decision, c("include", "unclear", "unclear", "unclear"))
  expect_length(cl$calls(), 4L)
  expect_null(s$second_look)
  expect_null(s$stopping)
  expect_null(s$table[["resolved_by"]])
})

test_that("redraw settles only the records two fresh draws agree on, and says a rule did", {
  f <- sr_files(4)
  cl <- sr_client(sr_draws)
  outer <- hr_trace()
  s <- sr_screen(f, cl, unclear = "redraw", trace = outer)
  expect_identical(s$table$decision, c("include", "include", "exclude", "unclear"))
  expect_identical(s$table$screener_decision, c("include", "unclear", "unclear", "unclear"))
  expect_identical(s$table$resolved_kind, c(NA, "rule", "rule", NA))
  expect_length(cl$calls(), 4L + 2L * 3L)
  expect_identical(s$second_look$tried, 3L)
  expect_identical(s$second_look$settled, 2L)
  expect_identical(basename(s$included), c("s001.txt", "s002.txt"))
  expect_identical(basename(s$deferred), "s004.txt")
  # Its calls are in the run's own trace and in the caller's, once each.
  expect_identical(as.integer(s$trace$calls), 10L)
  expect_identical(as.integer(outer$calls), 10L)
  fl <- gr_flow(s)
  expect_identical(as.integer(fl$n[trimws(fl$stage) == "resolved by a rule"]), 2L)
  expect_identical(as.integer(fl$n[trimws(fl$stage) == "resolved by a person"]), 0L)

  # A calibration scores what the run decided without a person.
  ref <- data.frame(document = basename(f), human_decision = c("include", "include", "exclude", "include"))
  cal <- suppressWarnings(suppressMessages(gr_calibrate(s, ref)))
  one <- suppressWarnings(suppressMessages(gr_calibrate(sr_screen(f, sr_client(sr_draws)), ref)))
  expect_false(identical(cal$table, one$table) && identical(cal$agreement, one$agreement))
})

test_that("a cache does not answer a redraw with the first look, nor a benchmark's draws", {
  f <- sr_files(2)
  cl <- sr_client(function(id, k, model) sr_reply(if (k == 1L) "unclear" else "include"))
  s <- sr_screen(f, hr_cache_client(cl, hr_cache(withr::local_tempdir())), unclear = "redraw")
  expect_identical(s$table$decision, c("include", "include"))
  expect_length(cl$calls(), 6L)
})

test_that("a second model is asked once about each unclear record, and named", {
  f <- sr_files(3)
  first <- sr_client(function(id, k, model) sr_reply(if (id == 1L) "include" else "unclear"))
  other <- sr_client(function(id, k, model) sr_reply(if (id == 2L) "exclude" else "unclear"))
  s <- sr_screen(f, first, unclear = "second_model", model = "gpt-4o-mini",
                 second_model = list(model = "gpt-4o", client = other))
  expect_identical(s$table$decision, c("include", "exclude", "unclear"))
  expect_identical(s$table$resolved_by[2], "gpt-4o")
  expect_identical(s$table$resolved_kind[2], "model")
  expect_length(first$calls(), 3L)
  expect_length(other$calls(), 2L)
  expect_true(all(vapply(other$calls(), function(x) identical(x$params$model, "gpt-4o"), NA)))

  expect_error(sr_screen(f, first, unclear = "second_model"), "needs `second_model`",
               class = "gr_bad_setting")
  expect_error(sr_screen(f, first, second_model = list(model = "m")), class = "gr_bad_setting")
})

test_that("a second look is held to what the first left of the run's limits", {
  f <- sr_files(4)
  cl <- sr_client(function(id, k, model) sr_reply("unclear"))
  expect_warning(s <- sr_screen(f, cl, unclear = "redraw", max_total_calls = 4),
                 class = "gr_second_look_skipped")
  expect_length(cl$calls(), 4L)
  expect_identical(s$second_look$tried, 0L)
  expect_identical(s$table$decision, rep("unclear", 4))
})

test_that("a second look that fails leaves the record with a person", {
  f <- sr_files(2)
  cl <- sr_client(function(id, k, model) if (k == 1L) sr_reply("unclear") else "not JSON")
  s <- suppressWarnings(sr_screen(f, cl, unclear = "redraw"))
  expect_identical(s$table$decision, c("unclear", "unclear"))
  expect_identical(s$second_look$settled, 0L)
})

test_that("stop_rule = \"act\" stops where gr_stop_test() says it may, and not before", {
  n <- 60L
  f <- sr_files(n)
  rel <- function(id) id <= 10L
  cl <- sr_client(function(id, k, model) sr_reply(if (rel(id)) "include" else "exclude"))
  at <- gr_stop_test(rel(seq_len(n)), target = 0.8, alpha = 0.1)$stop_at
  expect_true(at < n)
  s <- sr_screen(f, cl, stop_rule = "act", stop_target = 0.8, stop_alpha = 0.1)
  expect_length(cl$calls(), at)
  expect_identical(s$table$status, rep(c("ok", "skipped"), c(at, n - at)))
  expect_match(s$table$error[n], "^not screened: the stopping rule held after")
  expect_true(all(is.na(s$table$decision[(at + 1):n])))
  expect_identical(s$stopping$not_screened, n - at)
  expect_output(print(s), "not screened: the stopping rule held first")
  fl <- gr_flow(s)
  get <- function(what) as.integer(fl$n[trimws(fl$stage) == what])
  expect_identical(get("not screened"), n - at)
  expect_identical(get("could not be read"), 0L)

  # An unclear record never brings the stop nearer: the test must hold however
  # many of them are relevant, not only when all are. `worst` is the largest
  # p-value after `m` records over how many of the unclear ones are relevant.
  cl2 <- sr_client(function(id, k, model) sr_reply(if (rel(id)) "include" else "unclear"))
  s2 <- sr_screen(f, cl2, stop_rule = "act", stop_target = 0.8, stop_alpha = 0.1)
  worst <- function(m) {
    max(vapply(0:(m - 10L), function(j) {
      seen <- rep(c(1, 0, 1), c(10L, m - 10L - j, j))
      gr_stop_test(seen, target = 0.8, alpha = 0.1, n_total = n)$steps$p_value[m]
    }, numeric(1)))
  }
  holds <- 9L + which(vapply(10:n, worst, numeric(1)) < 0.1)[1]
  expect_length(cl2$calls(), holds)
  all_kept <- gr_stop_test(rep(1, n), target = 0.8, alpha = 0.1)$stop_at
  expect_gte(holds, all_kept)
  expect_gt(length(cl2$calls()), at)
  expect_error(sr_screen(f, cl, stop_rule = "act", stop_target = 1), class = "gr_bad_setting")
})

# The rule after each record of `labels`, one per record, out of `n` records.
sr_rule_stop <- function(labels, n, target, alpha) {
  rule <- harnessr:::screen_stop_when(target, alpha)
  docs <- paste0("d", seq_along(labels))
  rows <- lapply(seq_along(labels), function(i) {
    list(document = docs[i], duplicate_of = NA_character_,
         status = if (labels[i] == "failed") "failed" else "ok")
  })
  answers <- lapply(labels, function(l) {
    list(notes = list(decision = if (l != "failed") l))
  })
  names(answers) <- docs
  for (i in seq_along(labels)) if (!is.null(rule(rows[seq_len(i)], answers, n))) return(i)
  NA_integer_
}

test_that("unclear and failed records never bring the stop nearer, whatever they are", {
  # Every way of labelling the open records, each with a p-value worked out
  # from binomial coefficients over every window.
  p_value <- function(y, n, target) {
    t <- length(y)
    r <- sum(y)
    need <- floor(r / target + 1e-9) + 1
    if (need - r > n - t) return(0)
    min(vapply(seq_len(t), function(m) {
      k <- sum(y[(t - m + 1):t])
      white <- need - r + k
      urn <- n - t + m
      sum(choose(white, 0:k) * choose(urn - white, m - 0:k)) / choose(urn, m)
    }, numeric(1)))
  }
  by_hand <- function(labels, n, target, alpha) {
    for (t in seq_along(labels)) {
      l <- labels[seq_len(t)]
      open <- which(l %in% c("unclear", "failed"))
      ways <- as.matrix(expand.grid(rep(list(0:1), length(open))))
      p <- vapply(seq_len(max(1L, nrow(ways))), function(w) {
        y <- as.integer(l == "include")
        if (length(open)) y[open] <- ways[w, ]
        p_value(y, n, target)
      }, numeric(1))
      if (max(p) < alpha) return(t)
    }
    NA_integer_
  }
  withr::local_seed(20)
  stops <- 0L
  for (i in 1:60) {
    n <- sample(15:40, 1)
    labels <- sample(c("include", "exclude", "unclear", "failed"), n, TRUE,
                     c(0.12, 0.7, 0.1, 0.08))
    if (sum(labels %in% c("unclear", "failed")) > 6) next
    # 0.151 and 0.301, not 0.15 and 0.3: no p-value falls on them exactly.
    target <- sample(c(0.7, 0.8, 0.9), 1)
    alpha <- sample(c(0.151, 0.301), 1)
    at <- by_hand(labels, n, target, alpha)
    stops <- stops + !is.na(at)
    expect_identical(sr_rule_stop(labels, n, target, alpha), at)
  }
  expect_gt(stops, 10L)

  # 20 relevant, 60 unclear, then none: counted as relevant, the unclear ones
  # stopped it at 179, where the test on their true labels holds at 238.
  labels <- rep(c("include", "unclear", "exclude"), c(20, 60, 220))
  expect_gte(sr_rule_stop(labels, 300, 0.95, 0.05),
             gr_stop_test(labels == "include")$stop_at)
  labels[labels == "unclear"] <- "failed"
  expect_gte(sr_rule_stop(labels, 300, 0.95, 0.05),
             gr_stop_test(labels == "include")$stop_at)
})

test_that("a stopped screening counts what is left after a person settles some", {
  n <- 60L
  f <- sr_files(n)
  cl <- sr_client(function(id, k, model) sr_reply(if (id <= 10L) "include" else "exclude"))
  s <- sr_screen(f, cl, stop_rule = "act", stop_target = 0.8, stop_alpha = 0.1)
  left <- s$stopping$not_screened
  s <- gr_resolve(s, basename(f[n - 0:1]), "exclude", by = "A. Reviewer")
  out <- paste(utils::capture.output(print(s)), collapse = "\n")
  expect_match(out, sprintf("  %d not screened: ", left - 2L), fixed = TRUE)
  expect_no_match(out, "could not be read")
})

test_that("a person's correction does not hide a wrong exclusion from gr_calibrate()", {
  f <- sr_files(6)
  cl <- sr_client(function(id, k, model) {
    sr_reply(if (id <= 2L) "include" else if (k == 1L && id <= 4L) "unclear" else "exclude")
  })
  s <- sr_screen(f, cl, unclear = "redraw")
  expect_identical(s$table$resolved_kind[3:4], c("rule", "rule"))
  expect_null(s$table[["automatic_decision"]])
  ref <- data.frame(document = basename(f), human_decision = rep(c("include", "exclude"), c(4, 2)))
  score <- function(x) suppressWarnings(suppressMessages(gr_calibrate(x, ref)))$metrics
  before <- score(s)
  expect_equal(before$estimate[1], 0.5)
  r <- gr_resolve(s, basename(f[3:4]), "include", by = "A. Reviewer")
  expect_identical(r$table$automatic_decision, c(NA, NA, "exclude", "exclude", NA, NA))
  expect_identical(score(r), before)
  expect_match(paste(harnessr:::audit_screening(r), collapse = ""), "automatic_decision", fixed = TRUE)
  # A second person changes nothing, and nor does a trip through a file.
  r <- gr_resolve(r, basename(f[3]), "exclude", by = "B. Reviewer")
  expect_identical(score(r), before)
  csv <- withr::local_tempfile(fileext = ".csv")
  utils::write.csv(r$table, csv, row.names = FALSE, na = "")
  expect_identical(score(utils::read.csv(csv)), before)
  # A record only a person settled counts by the screener's own answer.
  p <- gr_resolve(sr_screen(f, sr_client(function(id, k, model) sr_reply("unclear"))),
                  basename(f[1]), "exclude", by = "A. Reviewer")
  expect_null(p$table[["automatic_decision"]])
})

test_that("a duplicate keeps the automatic decision its first copy had", {
  f <- sr_files(2)
  dup <- file.path(dirname(f[1]), "t001.txt")
  file.copy(f[1], dup)
  cl <- sr_client(function(id, k, model) sr_reply(if (k == 1L) "unclear" else "exclude"))
  s <- sr_screen(c(f, dup), cl, unclear = "redraw")
  expect_identical(s$table$duplicate_of[3], basename(f[1]))
  r <- gr_resolve(s, basename(f[1]), "include", by = "A. Reviewer")
  expect_identical(r$table$decision, c("include", "exclude", "include"))
  expect_identical(r$table$automatic_decision, c("exclude", NA, "exclude"))
})

test_that("a rule's decision in a table of factors is read by its label", {
  tab <- data.frame(document = c("a", "b", "c", "d"),
                    decision = factor(c("exclude", "include", "include", "exclude")),
                    screener_decision = factor(c("unclear", "include", "include", "unclear")),
                    resolved_by = c("rule", NA, NA, "A. Reviewer"),
                    resolved_kind = c("rule", NA, NA, "person"),
                    automatic_decision = factor(c(NA, NA, NA, "include")))
  expect_identical(harnessr:::as_screening_table(tab)$decision,
                   c("exclude", "include", "include", "include"))
})

test_that("a document_id two records share names neither", {
  f <- withr::local_tempfile(fileext = ".ris")
  writeLines(c("TY  - JOUR", "AU  - Smith, J.", "TI  - Editorial", "DO  - 10.1000/aaaa1", "ER  - ",
               "TY  - JOUR", "AU  - Lee, B.", "TI  - Editorial", "DO  - 10.1000/bbbb2", "ER  - ",
               "TY  - JOUR", "AU  - Kim, B.", "TI  - Another trial of spacing", "ER  - "), f)
  cl <- hr_mock_client(function(m, p) {
    '{"decision":"unclear","reason":"r","criterion":"A trial","quote":null}'
  })
  s <- suppressWarnings(suppressMessages(
    gr_screen(gr_records(f), question = "Q?", include = "A trial", screen_on = "abstracts",
              client = cl)))
  id <- s$table$document_id
  expect_identical(id[1], id[2])
  expect_error(gr_resolve(s, id[1], "exclude", by = "AR"), "record 1", class = "gr_reference_mismatch")
  expect_equal(gr_resolve(s, id[3], "exclude", by = "AR")$table$decision[3], "exclude")
  expect_equal(gr_resolve(s, "record 2", "exclude", by = "AR")$table$decision[2], "exclude")
})

test_that("a document named by a 64-bit integer is looked up by its number", {
  s <- structure(list(table = data.frame(document = "1", document_id = "h1", decision = "unclear",
                                         duplicate_of = NA_character_)), class = "gr_screening")
  expect_error(gr_resolve(s, as_int64(100000), "include", by = "A. Reviewer"),
               "starting with '100000'", fixed = TRUE, class = "gr_reference_mismatch")
})

test_that("what a second look had sent is counted when its process ends before the look does", {
  f <- sr_files(2)
  during <- numeric(0)
  got <- ag_in_worker(function(ctx, seen) {
    cl <- hr_mock_client(function(m, p) {
      during <<- c(during, seen()[["calls"]])
      '{"decision":"unclear","reason":"r","criterion":null,"quote":null}'
    })
    sr_screen(f, cl, unclear = "redraw", trace = ctx$trace)
    TRUE
  })
  expect_null(got$error)
  expect_gt(length(during), 2L)
  expect_equal(during, seq_along(during))
  expect_equal(got$after[["calls"]], got$trace$calls)
})

test_that("a second model given twice is refused", {
  expect_error(harnessr:::check_second_model(list(model = "a", model = "b"), "second_model"), "'model'",
               class = "gr_bad_setting")
})

test_that("a record named by a number is found by all its digits", {
  s <- structure(list(table = data.frame(document = c("100000", "b"), document_id = c("d1", "9007199254740993"),
                                         decision = "unclear", duplicate_of = NA_character_,
                                         stringsAsFactors = FALSE)), class = "gr_screening")
  said <- function(id) tryCatch(gr_resolve(s, id, "include", by = "A. Reviewer"), error = conditionMessage)
  for (id in list(100000, 100000L, as_int64("100000"), as_int64("9007199254740993"))) {
    expect_no_match(paste(unlist(said(id)), collapse = " "), "not in this screening")
  }
  expect_match(said(3e9), "3000000000", fixed = TRUE)
})
