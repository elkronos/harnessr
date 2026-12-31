# test-core-store-db-short.R: one runs store and one heldout store copied into
# a database and read back, in the time CRAN allows. test-core-store-db.R has
# every reader, kind and failure, and takes too long for tests/cran-tests.txt.

short_con <- function(env = parent.frame()) {
  con <- DBI::dbConnect(RSQLite::SQLite(), ":memory:")
  withr::defer(DBI::dbDisconnect(con), envir = env)
  con
}

test_that("a small runs store reads the same from the database", {
  skip_if_not_installed("RSQLite")
  s <- hr_store(file.path(withr::local_tempdir(), "s"), content = "full", mask = FALSE)
  cl <- hr_mock_client(function(m, p) "Paris")
  tr <- hr_trace()
  invisible(hr_call(cl, "Capital of France?", trace = tr))
  run <- hr_store_put(s, tr)
  ask <- hr_arm("ask", function(item, ctx) ctx$call(item)$text)
  ref <- hr_reference(list(q1 = "France", q2 = "Peru"), c("Paris", "Lima"), c("a", "b"), split = "test")
  bench <- hr_store_put(s, hr_benchmark(ask, ref, runs = 5, client = cl))
  con <- short_con()
  expect_true(all(hr_store_import(s, con)$imported))
  db <- hr_store_db(con)
  expect_identical(hr_store_runs(db, all = TRUE), hr_store_runs(s, all = TRUE))
  expect_identical(hr_store_steps(db, kind = "all"), hr_store_steps(s, kind = "all"))
  expect_gt(nrow(hr_store_steps(db)), 0L)
  expect_identical(as.data.frame(hr_store_bench(db, bench)), as.data.frame(hr_store_bench(s, bench)))
  expect_identical(as_json(hr_store_get(db, run)), as_json(hr_store_get(s, run)))
  expect_match(as_json(hr_store_get(db, run)), "Capital of France?", fixed = TRUE)
  # Nothing is added twice.
  expect_false(any(hr_store_import(s, con)$imported))
})

test_that("a small heldout store reads the same from the database", {
  skip_if_not_installed("RSQLite")
  h <- hr_store(file.path(withr::local_tempdir(), "h"), holds = "heldout", content = "full", mask = FALSE)
  hr_store_put(h, hr_scores(data.frame(item_id = c("q1", "q2"), rater_id = "ana", value = c(0.25, 0.7)),
                            scale = "numeric"))
  con <- short_con()
  hr_store_import(h, con)
  db <- hr_store_db(con)
  expect_identical(hr_store_scores(db, reportable_only = FALSE), hr_store_scores(h, reportable_only = FALSE))
  expect_identical(hr_store_objects(db)$uid, hr_store_objects(h)$uid)
})
