# test-scorer-provenance.R: what hr_benchmark() records about its scorer
# (the scorer_provenance attribute), and the hash of a scorer's code.

# 60 human positives of which the judge calls 54 positive, 60 negatives of
# which it calls 12 positive; the first 6 items changed with the order.
sp_labels <- function() {
  human <- rep(c(TRUE, FALSE), c(60, 60))
  judge <- c(rep(TRUE, 54), rep(FALSE, 6), rep(TRUE, 12), rep(FALSE, 48))
  data.frame(judge = judge, human = human,
             consistent = c(rep(FALSE, 6), rep(TRUE, 114)))
}

sp_config <- function() {
  hr_judge_config("mock-model", "Does the response give the reference's answer?",
                  mode = "grade")
}

sp_grader <- function() {
  hr_mock_client(function(messages, params) '{"verdict": "pass", "reason": "."}')
}

sp_bench <- function(scorer) {
  ref <- hr_reference(list(q1 = "France", q2 = "Peru"), labels = c("Paris", "Lima"),
                      cluster = c("a", "b"), split = "test")
  arm <- hr_arm("ask", function(item, ctx) ctx$call(paste("Capital of", item))$text)
  suppressWarnings(hr_benchmark(arm, ref, runs = 2,
                                client = hr_mock_client(function(m, p) "Paris"),
                                scorer = scorer))
}

test_that("hr_benchmark records the scorer's kind, name and code hash", {
  b <- sp_bench(hr_scorer_exact())
  p <- attr(b, "scorer_provenance")
  expect_named(p, c("kind", "name", "fn_sha256", "fn_hash_method", "config_hash",
                    "validation_sha256", "admission_sha256", "admitted"))
  expect_identical(p$kind, "exact")
  expect_identical(p$name, "exact_normalised")
  expect_identical(p$fn_sha256, harnessr:::scorer_fn_sha256(hr_scorer_exact()$fn))
  expect_match(p$fn_sha256, "^[0-9a-f]{64}$")
  expect_identical(p$fn_hash_method, "deparse")
  expect_identical(p[c("config_hash", "validation_sha256", "admission_sha256")],
                   list(config_hash = NA_character_, validation_sha256 = NA_character_,
                        admission_sha256 = NA_character_))
  expect_identical(p$admitted, NA)
  # The attribute follows the scorer's name; the traces stay last.
  at <- names(attributes(b))
  expect_identical(at[match("scorer", at) + 1L], "scorer_provenance")
  expect_identical(tail(at, 2), c("trace", "traces"))

  custom <- hr_scorer(function(item, output, label) {
    list(correct = identical(output, label), outcome = output, failure_kind = NA)
  }, name = "mine")
  pc <- attr(sp_bench(custom), "scorer_provenance")
  expect_identical(pc$kind, "custom")
  expect_identical(pc$name, "mine")
  expect_false(identical(pc$fn_sha256, p$fn_sha256))
  # A scorer that names a kind harnessr does not make is custom.
  odd <- custom
  odd$kind <- "oracle"
  expect_identical(attr(sp_bench(odd), "scorer_provenance")$kind, "custom")
})

test_that("hr_benchmark records a judge scorer's configuration and validation record", {
  cfg <- sp_config()
  v <- hr_judge_validate(cfg, sp_labels(), B = 0)
  sc <- suppressWarnings(hr_scorer_judge(cfg, v, sp_grader()))
  expect_identical(sc$kind, "judge")
  expect_identical(sc$validation_sha256, harnessr:::validation_record_sha256(v))
  p <- attr(sp_bench(sc), "scorer_provenance")
  expect_identical(p$kind, "judge")
  expect_identical(p$name, sc$name)
  expect_identical(p$config_hash, cfg$hash)
  expect_identical(p$validation_sha256, sc$validation_sha256)
  expect_identical(p$admission_sha256, NA_character_)
  expect_identical(p$admitted, NA)
  # A record read from its file has the same record_sha256.
  path <- withr::local_tempfile(fileext = ".json")
  hr_judge_validation_save(v, path)
  shared <- hr_judge_validation_read(path)
  trusted <- suppressWarnings(hr_scorer_judge(cfg, shared, sp_grader(), trust = TRUE))
  expect_identical(trusted$validation_sha256, sc$validation_sha256)
  # The rows are those a benchmark gave before provenance was recorded.
  b <- sp_bench(sc)
  expect_identical(b$reportable, rep(TRUE, 4))
})

test_that("the scorer provenance survives hr_bench_save() and hr_bench_read()", {
  cfg <- sp_config()
  v <- hr_judge_validate(cfg, sp_labels(), B = 0)
  for (sc in list(hr_scorer_exact(), suppressWarnings(hr_scorer_judge(cfg, v, sp_grader())))) {
    b <- sp_bench(sc)
    path <- withr::local_tempfile(fileext = ".json")
    hr_bench_save(b, path)
    expect_identical(attr(hr_bench_read(path), "scorer_provenance"),
                     attr(b, "scorer_provenance"))
  }
})

test_that("the scorer code hash is the same with srcref on or off and in another session", {
  src <- paste0("function(item, output, label) {\n",
                "  # Comments and   spacing are not part of the hash.\n",
                "  list(correct = identical(output,label), outcome = output, ",
                "failure_kind = NA)\n}")
  with_src <- eval(parse(text = src, keep.source = TRUE))
  without <- eval(parse(text = src, keep.source = FALSE))
  expect_false(is.null(attr(with_src, "srcref")))
  h <- harnessr:::scorer_fn_sha256(with_src)
  expect_identical(harnessr:::scorer_fn_sha256(without), h)
  expect_identical(harnessr:::scorer_fn_sha256(compiler::cmpfun(without)), h)
  # The same code with other comments and spacing.
  respaced <- eval(parse(text = gsub("output,label", "output, label",
                                     sub("# Comments", "# Other comments", src, fixed = TRUE),
                                     fixed = TRUE), keep.source = TRUE))
  expect_identical(harnessr:::scorer_fn_sha256(respaced), h)
  # Other code is another hash.
  changed <- eval(parse(text = sub("identical", "isTRUE", src, fixed = TRUE)))
  expect_false(identical(harnessr:::scorer_fn_sha256(changed), h))
  exact <- harnessr:::scorer_fn_sha256(hr_scorer_exact()$fn)

  # Another R session, with source references off, gives the same hashes.
  skip_on_cran()
  rscript <- file.path(R.home("bin"), "Rscript")
  skip_if_not(file.exists(rscript) || file.exists(paste0(rscript, ".exe")), "needs Rscript")
  script <- withr::local_tempfile(fileext = ".R")
  writeLines(c(sprintf(".libPaths(%s)", paste(deparse(.libPaths()), collapse = "")),
               "options(keep.source = FALSE)",
               sprintf("src <- %s", paste(deparse(src), collapse = "")),
               "f <- eval(parse(text = src, keep.source = FALSE))",
               "cat(harnessr:::scorer_fn_sha256(f), \"\\n\")",
               "cat(harnessr:::scorer_fn_sha256(harnessr::hr_scorer_exact()$fn), \"\\n\")"),
             script)
  out <- suppressWarnings(system2(rscript, c("--vanilla", shQuote(script)), stdout = TRUE,
                                  stderr = FALSE))
  hashes <- trimws(grep("^[0-9a-f]{64} *$", out, value = TRUE))
  expect_identical(hashes, c(h, exact))
})
