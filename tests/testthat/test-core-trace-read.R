# test-core-trace-read.R: hr_trace_read(), the read-only guard on a trace
# read back, and the atomic hr_trace_save() that writes utc_offset.

# A run with two model calls, an embeddings request, an absorbed child trace,
# a signal and a local step, recorded under a governor at registered prices.
tr_run <- function(env = parent.frame()) {
  local_registries(env)
  hr_register_model("tr-chat", context_window = 128000L, max_output = 4096L,
                    input_usd = 2.5, output_usd = 10)
  hr_register_model("tr-embed", context_window = 8192L, max_output = 1L,
                    input_usd = 0.02, output_usd = 0)
  cl <- hr_backend_client(function(m, p) paste("reply to", m[[length(m)]]$content),
                          embed = function(texts, params) {
                            matrix(seq_len(length(texts) * 3L), nrow = length(texts))
                          })
  tr <- hr_trace(governor = hr_governor(max_calls = 20, allowed_models = c("tr-chat", "tr-embed")))
  hr_call(cl, "What was revenue?", model = "tr-chat", trace = tr)
  hr_embed(cl, c("alpha beta", "gamma delta"), model = "tr-embed", trace = tr)
  child <- hr_trace()
  hr_call(cl, "And costs?", model = "tr-chat", trace = child)
  harnessr:::trace_absorb(tr, child)
  hr_signal("confidence", 0.8, trace = tr)
  harnessr:::trace_note(tr, "local.step", list(n = 1L))
  list(cl = cl, tr = tr)
}

tr_saved <- function(tr) {
  f <- withr::local_tempfile(fileext = ".json", .local_envir = parent.frame())
  hr_trace_save(tr, f)
  f
}

# What a write must leave alone: the trace's content and its fields.
tr_snap <- function(y) {
  list(json = as.character(as_json(y)), fields = sort(ls(y, all.names = TRUE)),
       governor = y$governor)
}

test_that("hr_trace_save() writes utc_offset, which as_json() leaves out", {
  run <- tr_run()
  f <- tr_saved(run$tr)
  j <- jsonlite::read_json(f)
  expect_equal(j$utc_offset, run$tr$utc_offset)
  expect_null(jsonlite::parse_json(as_json(run$tr))$utc_offset)
})

test_that("hr_trace_save() writes through a temporary file and a rename", {
  run <- tr_run()
  f <- withr::local_tempfile(fileext = ".json")
  writeLines("old content", f)
  # The temporary name is taken: the write fails, and the file is untouched.
  tmp <- paste0(f, ".tmp-", Sys.getpid())
  dir.create(tmp)
  withr::defer(unlink(tmp, recursive = TRUE))
  expect_error(hr_trace_save(run$tr, f), class = "hr_trace_unsaved")
  expect_identical(readLines(f), "old content")
  unlink(tmp, recursive = TRUE)
  hr_trace_save(run$tr, f)
  expect_true(jsonlite::validate(paste(readLines(f), collapse = "\n")))
  expect_length(list.files(dirname(f), pattern = paste0("^", basename(f), "\\.tmp-")), 0L)
})
