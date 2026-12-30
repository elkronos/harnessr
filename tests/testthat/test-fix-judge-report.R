# test-fix-judge-report.R: two checks that a result rests on everything it
# claims to. hr_judge_revalidate() makes no record when the judge was not run
# on every item (R/core-bench-judge-file.R), and hr_report() with a
# registration refuses a table that no longer holds the registered items
# (R/core-bench-report.R).

fjr_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?",
                  mode = "grade")
}

# 60 human-positive items, then 60 human-negative ones.
fjr_items <- function() {
  data.frame(response = rep(c("Paris", "Lyon"), each = 60), reference = "Paris",
             stringsAsFactors = FALSE)
}

fjr_reply <- function(messages) {
  ok <- grepl("Response to grade:\nParis", messages[[2]]$content, fixed = TRUE)
  sprintf('{"verdict": "%s", "reason": "."}', if (ok) "pass" else "fail")
}

fjr_record <- function(cfg, human) {
  hr_judge_validate(cfg, data.frame(judge = human, human = human), B = 100, seed = 4)
}

# ---- hr_judge_revalidate ------------------------------------------------------

test_that("hr_judge_revalidate makes no record when the governor stops the judge", {
  cfg <- fjr_config()
  items <- fjr_items()
  human <- items$response == "Paris"
  shared <- fjr_record(cfg, human)
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    fjr_reply(messages)
  })
  # Room for 10 of the 120 items in their 2 orders: no negative item is seen.
  err <- tryCatch(hr_judge_revalidate(shared, cfg, items, human, client,
                                      governor = hr_governor(max_calls = 20)),
                  error = function(e) e)
  expect_s3_class(err, "hr_judge_revalidate_incomplete")
  expect_identical(err$reason, "refused")
  expect_identical(err$limit, "calls")
  expect_identical(err$judged, 10L)
  expect_identical(err$item, 11L)
  expect_identical(err$n_items, 120L)
  expect_match(conditionMessage(err), "item 11 of 120", fixed = TRUE)
  expect_match(conditionMessage(err), "10 item(s) were judged", fixed = TRUE)
  # Nothing is sent after the refusal, and the trace so far comes back.
  expect_identical(n, 20L)
  expect_s3_class(err$trace, "gr_trace")
  expect_identical(err$trace$calls, 20L)
})

test_that("hr_judge_revalidate makes no record when a request fails without a reply", {
  cfg <- fjr_config()
  items <- fjr_items()
  human <- items$response == "Paris"
  shared <- fjr_record(cfg, human)
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    # Every request from the 61st item on fails: the negatives are never judged.
    if (n > 120L) return(gr_result(FALSE, error = "HTTP 503 from the test", status = 503L))
    fjr_reply(messages)
  })
  err <- tryCatch(hr_judge_revalidate(shared, cfg, items, human, client),
                  error = function(e) e)
  expect_s3_class(err, "hr_judge_revalidate_incomplete")
  expect_identical(err$reason, "request_failed")
  expect_identical(err$judged, 60L)
  expect_identical(err$item, 61L)
  expect_match(conditionMessage(err), "HTTP 503 from the test", fixed = TRUE)
})

test_that("a reply that is no verdict is the judge's failure and still makes a record", {
  cfg <- fjr_config()
  items <- fjr_items()
  human <- items$response == "Paris"
  shared <- fjr_record(cfg, human)
  n <- 0L
  client <- hr_mock_client(function(messages, params) {
    n <<- n + 1L
    # The first item's two replies are not JSON.
    if (n <= 2L) return("no verdict here")
    fjr_reply(messages)
  })
  mine <- hr_judge_revalidate(shared, cfg, items, human, client)
  expect_s3_class(mine, "hr_judge_validation")
  expect_identical(n, 240L)
  # 59 of the 60 positives passed; the negatives were all judged.
  expect_equal(mine$sensitivity$estimate, 59 / 60)
  expect_equal(mine$specificity$estimate, 1)
  # A governor with room for every request changes nothing.
  full <- hr_judge_revalidate(shared, cfg, items, human,
                              hr_mock_client(function(messages, params) fjr_reply(messages)),
                              governor = hr_governor(max_calls = 240))
  expect_equal(full$specificity$estimate, 1)
  expect_equal(full$sensitivity$estimate, 1)
})

# ---- hr_report: registered items ------------------------------------------------

# A test-split reference of 12 clusters of 5 items, and a registration of
# "new" against "ref" for the whole of it. `tag` names the items, so each test
# has a reference of its own: one a benchmark scored takes no registration.
fjr_reference <- function(tag) {
  n <- 60L
  hr_reference(items = as.list(stats::setNames(sprintf("question %02d", seq_len(n)),
                                               sprintf("%s%02d", tag, seq_len(n)))),
               labels = rep("yes", n),
               cluster = rep(sprintf("doc%02d", 1:12), each = 5), split = "test")
}

fjr_register <- function(ref, n_items = 60, n_clusters = 12) {
  hr_register_contrasts(ref, hr_contrast("new", "ref", margin = 0.6, cost_test = FALSE),
                        hr_mdd(n_items, n_clusters = n_clusters, icc = 0.1, p_disc = 0.2))
}

# "ref" is right everywhere; "new" is wrong on the items in the odd clusters
# and "third" on every item.
fjr_bench <- function(ref) {
  arm <- function(name, right) {
    hr_arm(name, function(item, ctx) {
      i <- as.integer(sub("question ", "", item))
      odd <- (floor((i - 1) / 5) - 2 * floor((i - 1) / 10)) == 1
      ok <- switch(ctx$params$right, all = TRUE, none = FALSE, odd = odd)
      if (ok) "yes" else "no"
    }, params = list(right = right))
  }
  hr_benchmark(list(arm("new", "odd"), arm("ref", "all"), arm("third", "none")), ref,
               runs = 5, client = NULL)
}

# The same arms, run on the named splits of a reference that has several.
fjr_bench_split <- function(ref, split) {
  arm <- function(name, right) {
    hr_arm(name, function(item, ctx) if (ctx$params$right) "yes" else "no",
           params = list(right = right, tag = name))
  }
  hr_benchmark(list(arm("new", TRUE), arm("ref", TRUE)), ref, split = split, runs = 5,
               client = NULL)
}

test_that("hr_report refuses a registered benchmark cut down to chosen items", {
  ref <- fjr_reference("cut")
  reg <- fjr_register(ref)
  full <- fjr_bench(ref)
  whole <- hr_report(full, registration = reg, B = 200)
  expect_equal(whole$ni$estimate, -0.5)
  expect_false(any(grepl("registered_items", whole$notes, fixed = TRUE)))

  # Keep the items "new" got right: the reference hash survives the subset.
  good <- unique(full$item[full$arm == "new" & full$correct])
  sub <- full[full$item %in% good, ]
  expect_s3_class(sub, "hr_bench")
  expect_identical(attr(sub, "reference_hash"), reg$reference_hash)
  err <- tryCatch(hr_report(sub, registration = reg, B = 200), error = function(e) e)
  expect_s3_class(err, "hr_registration_mismatch")
  expect_identical(err$items_removed, 30L)
  expect_identical(err$items_scored, 30L)
  expect_equal(err$items_registered, 60)
  expect_match(conditionMessage(err), "30 of the 60 item(s) the benchmark ran", fixed = TRUE)

  # Asked for by name, the subset is reported with a note that says what it is.
  noted <- hr_report(sub, registration = reg, B = 200, registered_items = "note")
  expect_equal(noted$ni$estimate, 0)
  note <- grep("registered_items", noted$notes, fixed = TRUE, value = TRUE)
  expect_length(note, 1L)
  expect_match(note, "not the registered test", fixed = TRUE)
  expect_match(note, "scores 30 item(s) and the registered design has 60", fixed = TRUE)

  # Leaving out an arm keeps every item: the registered test still runs.
  two <- full[full$arm %in% c("new", "ref"), ]
  expect_equal(hr_report(two, registration = reg, B = 200)$ni$estimate, -0.5)
  # Without a registration a subset is an ordinary table.
  expect_null(hr_report(sub, B = 200)$ni)
})

test_that("items removed are caught when the count still meets a smaller design", {
  ref <- fjr_reference("small")
  # A design of 30 items in 6 clusters, registered against the 60-item reference.
  reg <- fjr_register(ref, n_items = 30, n_clusters = 6)
  full <- fjr_bench(ref)
  good <- unique(full$item[full$arm == "new" & full$correct])
  sub <- full[full$item %in% good, ]
  err <- tryCatch(hr_report(sub, registration = reg, B = 200), error = function(e) e)
  expect_s3_class(err, "hr_registration_mismatch")
  expect_identical(err$items_removed, 30L)
  expect_no_match(conditionMessage(err), "registered design has", fixed = TRUE)
})

test_that("a table with fewer scored items than the registered design is refused", {
  ref <- fjr_reference("half")
  reg <- fjr_register(ref)
  # A plain table with the reference hash and no traces, on half the items.
  grid <- expand.grid(run = 1:5, arm = c("new", "ref"), i = 1:30, stringsAsFactors = FALSE)
  half <- data.frame(cluster = ref$cluster[grid$i], item = ref$ids[grid$i], arm = grid$arm,
                     run = grid$run, split = "test", reportable = TRUE,
                     correct = grid$arm == "ref" | grid$i %% 2L == 0L,
                     stringsAsFactors = FALSE)
  attr(half, "reference_hash") <- ref$hash
  err <- tryCatch(hr_report(half, registration = reg, B = 200), error = function(e) e)
  expect_s3_class(err, "hr_registration_mismatch")
  expect_identical(err$items_removed, 0L)
  expect_identical(err$items_scored, 30L)
  expect_match(conditionMessage(err), "scores 30 item(s) and the registered design has 60",
               fixed = TRUE)
  expect_error(hr_report(half, registration = reg, B = 200, registered_items = "keep"))
})

# ---- second round: what the stop says, and splits that are not evidence ---------

test_that("a failed request's message says what to do when one item always fails", {
  cfg <- fjr_config()
  items <- fjr_items()
  human <- items$response == "Paris"
  shared <- fjr_record(cfg, human)
  failing <- hr_mock_client(function(messages, params) {
    gr_result(FALSE, error = "HTTP 503 from the test", status = 503L)
  })
  err <- tryCatch(hr_judge_revalidate(shared, cfg, items, human, failing),
                  error = function(e) e)
  expect_s3_class(err, "hr_judge_revalidate_incomplete")
  expect_identical(err$reason, "request_failed")
  expect_match(conditionMessage(err), "take it out of `items` and `human`", fixed = TRUE)
  # A governor refusal is not an item's fault: the advice is not given.
  ok <- hr_mock_client(function(messages, params) fjr_reply(messages))
  refused <- tryCatch(hr_judge_revalidate(shared, cfg, items, human, ok,
                                          governor = hr_governor(max_calls = 20)),
                      error = function(e) e)
  expect_identical(refused$reason, "refused")
  expect_no_match(conditionMessage(refused), "take it out of", fixed = TRUE)
})

test_that("the stop's message is valid text when the request error is not UTF-8", {
  cfg <- fjr_config()
  items <- fjr_items()
  human <- items$response == "Paris"
  shared <- fjr_record(cfg, human)
  failing <- hr_mock_client(function(messages, params) {
    gr_result(FALSE, error = "caf\xe9 down", status = 503L)
  })
  err <- tryCatch(hr_judge_revalidate(shared, cfg, items, human, failing),
                  error = function(e) e)
  expect_s3_class(err, "hr_judge_revalidate_incomplete")
  expect_identical(err$reason, "request_failed")
  msg <- conditionMessage(err)
  expect_true(validUTF8(msg))
  expect_true(grepl("down", msg, fixed = TRUE))
  expect_identical(substr(msg, 1, 9), "The judge")
})

# 30 items of `other` split, then 30 test items, in 12 clusters of 5.
fjr_mixed_reference <- function(tag, other) {
  n <- 60L
  hr_reference(items = as.list(stats::setNames(sprintf("question %02d", seq_len(n)),
                                               sprintf("%s%02d", tag, seq_len(n)))),
               labels = rep("yes", n),
               cluster = rep(sprintf("doc%02d", 1:12), each = 5),
               split = rep(c(other, "test"), each = 30))
}

# Each run's trace records the split its item came from. Set here from the
# reference where the benchmark has not recorded it, so the test holds either
# way.
fjr_with_splits <- function(bench, ref) {
  attr(bench, "traces") <- lapply(attr(bench, "traces"), function(tr) {
    if (is.null(tr$meta[["split", exact = TRUE]])) {
      tr$meta$split <- ref$split[[match(tr$meta$item, ref$ids)]]
    }
    tr
  })
  bench
}

test_that("the test rows of a benchmark run on other splits too are reported", {
  for (other in c("dev", "exploratory")) {
    ref <- fjr_mixed_reference(paste0("mix", other), other)
    reg <- fjr_register(ref, n_items = 30, n_clusters = 6)
    raw <- fjr_bench_split(ref, c(other, "test"))
    # The benchmark as hr_benchmark() returns it: each run's trace says which
    # split its item came from, so the test rows alone are the registered test.
    splits <- vapply(attr(raw, "traces"), function(tr) {
      as.character(tr$meta[["split", exact = TRUE]] %||% NA_character_)
    }, character(1))
    expect_identical(unname(splits), as.character(raw$split))
    expect_s3_class(hr_report(raw[raw$split == "test", ], registration = reg, B = 200),
                    "hr_bench_report")
    # The whole table still holds rows that are not evidence, and is refused.
    expect_error(hr_report(raw, registration = reg, B = 200),
                 class = if (other == "dev") "hr_dev_not_evidence" else "gr_error")
    full <- fjr_with_splits(raw, ref)
    expect_identical(length(unique(full$item)), 60L)
    test_rows <- full[full$split == "test", ]
    rep <- hr_report(test_rows, registration = reg, B = 200)
    expect_s3_class(rep, "hr_bench_report")
    expect_false(any(grepl("registered_items", rep$notes, fixed = TRUE)))
    expect_false(is.null(rep$ni))
    # A further cut of the test items is still refused, and only test items
    # are counted.
    keep <- unique(test_rows$item)[1:20]
    err <- tryCatch(hr_report(test_rows[test_rows$item %in% keep, ], registration = reg,
                              B = 200), error = function(e) e)
    expect_s3_class(err, "hr_registration_mismatch")
    expect_identical(err$items_removed, 10L)
    expect_match(conditionMessage(err), "10 of the 30 item(s) the benchmark ran", fixed = TRUE)
  }
})

test_that("a trace that records no split is counted, as before", {
  ref <- fjr_mixed_reference("nosplit", "dev")
  reg <- fjr_register(ref, n_items = 30, n_clusters = 6)
  full <- fjr_bench_split(ref, c("dev", "test"))
  attr(full, "traces") <- lapply(attr(full, "traces"), function(tr) {
    tr$meta$split <- NULL
    tr
  })
  err <- tryCatch(hr_report(full[full$split == "test", ], registration = reg, B = 200),
                  error = function(e) e)
  expect_s3_class(err, "hr_registration_mismatch")
  expect_identical(err$items_removed, 30L)
})

test_that("registered_items has an evidence status in the settings table", {
  s <- gr_settings_table()
  row <- s[s$stage == "evaluate" & s$name == "registered_items", ]
  expect_identical(nrow(row), 1L)
  expect_identical(row$status, "untested")
  expect_match(row$source, "fails closed", fixed = TRUE)
})

test_that("hr_judge_revalidate refuses blank rows before it sends anything", {
  cfg <- fjr_config()
  human <- fjr_items()$response == "Paris"
  shared <- fjr_record(cfg, human)
  sent <- 0L
  client <- hr_mock_client(function(messages, params) {
    sent <<- sent + 1L
    fjr_reply(messages)
  })
  for (nm in c("response", "reference")) {
    items <- fjr_items()
    items[[nm]][c(100, 120)] <- c("", " \n")
    expect_error(hr_judge_revalidate(shared, cfg, items, human, client),
                 sprintf("`%s` is blank in 2 row\\(s\\).*100, 120", nm), class = "gr_bad_setting")
  }
  expect_identical(sent, 0L)
})
