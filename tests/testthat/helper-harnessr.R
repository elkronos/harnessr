# helper-harnessr.R
#
# The v1 test suite mocked by writing over globals -- `process_api_call <<- fake`
# and `assign(..., envir = .GlobalEnv)` -- and never restored them. testthat runs
# every file in one session, so a fake installed in test_chunked_mode.R was still
# installed when test_main_api.R ran, and the "real API" tests silently asserted
# against fakes. One file even set OPENAI_API_KEY="dummy" and left it set for the
# next file, which was a live-API file.
#
# Here, every fake is a locally-scoped mock client passed as an argument. Nothing
# is assigned into the global environment, so nothing can leak between files.

# Exercise an unavailable dependency even in a fully equipped library.
# Capture the original before mocking and restore it at the end of this test.
local_missing_package <- function(name, env = parent.frame()) {
  original <- base::requireNamespace
  if (!original(name, quietly = TRUE)) return(invisible(NULL))
  testthat::local_mocked_bindings(
    requireNamespace = function(package, ...) {
      if (identical(package, name)) return(invisible(FALSE))
      original(package, ...)
    }, .package = "base", .env = env)
}

# Deterministic client that echoes which prompt it saw, so tests can assert on
# the exact call pattern a strategy produced.
mock_echo <- function(answer = "MOCK ANSWER") {
  hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("Rate how useful", sys, fixed = TRUE)) {
      return('{"score": 8, "reason": "relevant"}')
    }
    if (grepl("reading iteratively", sys, fixed = TRUE)) {
      return(sprintf('{"can_answer": true, "answer": %s, "next_query": ""}',
                     jsonlite::toJSON(answer, auto_unbox = TRUE)))
    }
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      # Read everything: the neutral plan, so the shared mock does not quietly
      # decide what `survey` skips. Tests that care drive it with mock_planner().
      # The section count is taken from the prompt the reader builds, so the
      # plan is the right length for whatever document it is reading.
      last <- messages[[length(messages)]]$content
      n <- suppressWarnings(as.integer(sub(".*each of the ([0-9]+) sections.*", "\\1", last)))
      return(preview_plan_json(rep("read", if (is.na(n)) 1L else max(1L, n))))
    }
    if (grepl("Decompose text into standalone propositions", sys, fixed = TRUE)) {
      return('{"propositions": ["Alpha is one.", "Beta is two."]}')
    }
    answer
  })
}

# Client that fails every call, for exercising error paths.
mock_dead <- function(msg = "simulated transport failure") {
  hr_mock_client(function(messages, params) stop(msg))
}

# Client that returns an empty completion -- the `content: null` case that made
# v1 crash with "missing value where TRUE/FALSE needed".
mock_empty <- function() {
  hr_mock_client(function(messages, params) {
    gr_result_for_test(ok = FALSE, text = "", error = "no content")
  })
}

# Exposed so the helper can build a failure result without reaching into internals.
gr_result_for_test <- function(ok, text = "", error = NULL) {
  structure(list(ok = ok, text = text, error = error, status = 200L,
                 usage = list(input = 0L, output = 0L), model = "mock",
                 finish_reason = NA_character_, retryable = FALSE, raw = NULL),
            class = "gr_result")
}

# A document big enough that segmenters actually diverge and readers make more
# than one call. Roughly 55 tokens per paragraph, so sample_doc(4, 4) is about
# 900 tokens across 16 body paragraphs in 4 sections.
sample_doc <- function(sections = 4, paras = 4) {
  lines <- c("The cohort comprised 482 participants recruited across nine clinical sites.",
             "Adherence exceeded 91 percent in the treatment arm throughout the study.",
             "We fitted a mixed-effects model with study site as a random intercept.",
             "The primary endpoint was reached at week 24 in both randomised groups.",
             "Costs per averted event were estimated at 3,140 dollars in the base case.",
             "Baseline characteristics were balanced between the two randomised arms.",
             "Sensitivity analyses excluded every participant lost to follow-up early.",
             "Adverse events were mild and self-limiting in the large majority of cases.")
  paste(unlist(lapply(seq_len(sections), function(s) {
    c(sprintf("## Section %d", s),
      vapply(seq_len(paras), function(p) {
        idx <- ((s * 3L + p * 2L) %% length(lines)) + seq_len(4L)
        paste(lines[((idx - 1L) %% length(lines)) + 1L], collapse = " ")
      }, character(1)))
  })), collapse = "\n\n")
}

call_labels <- function(client) {
  vapply(client$calls(), function(x) x$label, character(1))
}

quiet <- function(expr) suppressWarnings(suppressMessages(force(expr)))

# Base R gained `%||%` in 4.4.0 and this package supports 4.1.0, so tests cannot
# rely on it being there. The package's own copy is not exported.
`%||%` <- function(x, y) if (is.null(x)) y else x

# ---------------------------------------------------------------------------
# Registry and option isolation.
#
# The registries live in two package-level environments, the core's (models)
# and the document layer's (modules), so a test that registers a cleaner, a
# segmenter or a model changes what every later test sees, including counts
# (`nrow(gr_cleaners())`) that other tests assert on. That makes the suite
# order-dependent: it passes when run as a whole and fails when a single file
# is run, or vice versa. Anything that mutates global state calls this first.
# ---------------------------------------------------------------------------
.gr_registry_slots <- c("extractors", "cleaners", "segmenters", "readers",
                        "embedders", "protocols")
.ag_registry_slots <- c("tools", "sandboxes", "loops")
.hr_registry_slots <- c("models", "model_patterns", "steps", "verifiers", "context_strategies",
                        "cards")

# Every registry slot with the environment it lives in.
registry_snapshot <- function() {
  # `harnessr:::gr_state[[s]] <- v` is a REPLACEMENT call on `harnessr`, not on
  # the state environment, and fails with "object 'harnessr' not found". Bind the
  # environments to local names and assign into those.
  envs <- list(doc = harnessr:::gr_state, core = harnessr:::hr_state,
               agent = harnessr:::ag_state)
  slots <- list(doc = .gr_registry_slots, core = .hr_registry_slots,
                agent = .ag_registry_slots)
  lapply(stats::setNames(names(envs), names(envs)), function(layer) {
    st <- envs[[layer]]
    list(env = st, values = stats::setNames(lapply(slots[[layer]], function(s) st[[s]]),
                                            slots[[layer]]))
  })
}

registry_restore <- function(snap) {
  for (layer in snap) for (s in names(layer$values)) layer$env[[s]] <- layer$values[[s]]
}

local_registries <- function(env = parent.frame()) {
  snap <- registry_snapshot()
  opts <- hr_options()
  withr::defer({
    registry_restore(snap)
    hr_options(opts)
  }, envir = env)
  invisible(snap)
}

# Caches are global too: a document cached under one ingest spec must not decide
# what a later test sees.
local_clean_cache <- function(env = parent.frame()) {
  harnessr:::gr_flush_caches()
  withr::defer(harnessr:::gr_flush_caches(), envir = env)
}

# Strip a string's encoding label without touching its bytes.
#
# Source literals written with \u escapes are labelled UTF-8 by the parser, so a
# fixture built that way is already in the state an encoding fix produces and
# proves nothing. Text that reaches a user's session from readLines() without an
# `encoding=`, from a command-line argument, or from a connection carries no
# label at all -- that is the string that breaks serialisation and cache keys,
# and this is how a test gets one deterministically in any locale.
unmarked <- function(x) {
  x <- as.character(x)
  Encoding(x) <- "unknown"
  x
}

# Clients for the paths the shared `mock_echo()` cannot reach.
#
# `mock_echo()` answers the iterative prompt with `can_answer: true`, so every
# test using it stops `iterative` on round one. That is a real case but it is
# the degenerate one -- it never iterates, which is the only thing separating it
# from `retrieve`. This one refuses instead, so the loop runs.
#
# `refuse` distinct queries come back before it repeats the last, which is how
# the run leaves through the query-loop guard rather than through max_rounds.
# Passing `refuse` >= max_rounds exits on rounds instead.
mock_iterative_loop <- function(refuse = 3L, answer = "FROM GATHERED") {
  round <- 0L
  hr_mock_client(function(messages, params) {
    if (grepl("reading iteratively", messages[[1]]$content, fixed = TRUE)) {
      round <<- round + 1L
      nq <- sprintf("missing detail %d", min(round, refuse))
      return(sprintf('{"can_answer": false, "answer": "", "next_query": "%s"}', nq))
    }
    answer
  })
}

# Summaries long enough to stay over a small context window, so `hierarchical`
# has to fan them in instead of answering from the first pass. `mock_echo()`
# returns a short string, which collapses under any budget and takes the
# recursion out of the recursive reader.
mock_bulky <- function(sentences = 12L) {
  body <- paste(rep("Summary sentence about the cohort and the primary endpoint.", sentences),
                collapse = " ")
  hr_mock_client(function(messages, params) body)
}


# A reading plan as the survey planner would return it, one treatment per
# section in order. `mock_echo()` uses this to answer "read" for everything;
# `mock_planner()` is how a test says which sections get skipped.
preview_plan_json <- function(treatments) {
  jsonlite::toJSON(list(sections = data.frame(
    id = seq_along(treatments), treatment = as.character(treatments),
    reason = paste("because", seq_along(treatments)), stringsAsFactors = FALSE)),
    auto_unbox = TRUE)
}

mock_planner <- function(treatments, answer = "PLANNED ANSWER") {
  hr_mock_client(function(messages, params) {
    sys <- messages[[1]]$content
    if (grepl("You plan how to read a document", sys, fixed = TRUE)) {
      return(preview_plan_json(treatments))
    }
    if (grepl("extract evidence, not answers", sys, fixed = TRUE)) {
      return("The cohort comprised 482 participants recruited across nine clinical sites.")
    }
    answer
  })
}

# A planner whose reply is not a usable plan, for the degraded path.
mock_planner_broken <- function() {
  hr_mock_client(function(messages, params) {
    if (grepl("You plan how to read a document", messages[[1]]$content, fixed = TRUE)) {
      return("I would read the whole thing, personally.")
    }
    "FALLBACK ANSWER"
  })
}


#' A plan that speaks about only some sections, to exercise the default.
preview_plan_json_ids <- function(ids, treatment) {
  jsonlite::toJSON(list(sections = data.frame(
    id = as.integer(ids), treatment = rep(as.character(treatment), length(ids)),
    reason = rep("stated", length(ids)), stringsAsFactors = FALSE)), auto_unbox = TRUE)
}

# Whether the container sandbox can run here: docker answers and the image
# is built. Tests of the container sandbox skip otherwise.
ag_container_ready <- function() {
  tryCatch({
    harnessr:::sandbox_container_preflight()
    harnessr:::sandbox_container_has_image(harnessr:::ag_image_default())
  }, error = function(e) FALSE)
}

# A bit64::integer64 vector, made without 'bit64': the class stores the
# integer's bits in a double. Takes whole numbers, given as text when they do
# not fit an integer, and NA.
as_int64 <- function(x) {
  # What bit64 gives data.frame(). Before R 4.3 a table takes no such column without it.
  if (is.null(utils::getS3method("as.data.frame", "integer64", optional = TRUE))) {
    registerS3method("as.data.frame", "integer64", as.data.frame.vector, envir = baseenv())
  }
  one <- function(v) {
    if (is.na(v)) return(as.raw(c(0, 0, 0, 0, 0, 0, 0, 0x80)))
    v <- as.character(v)
    neg <- startsWith(v, "-")
    bytes <- numeric(8)
    for (digit in as.integer(strsplit(sub("^-", "", v), "")[[1]])) {
      carry <- digit
      for (i in 1:8) {
        sum <- bytes[i] * 10 + carry
        bytes[i] <- sum %% 256
        carry <- sum %/% 256
      }
    }
    if (neg) {
      carry <- 1
      for (i in 1:8) {
        sum <- 255 - bytes[i] + carry
        bytes[i] <- sum %% 256
        carry <- sum %/% 256
      }
    }
    as.raw(bytes)
  }
  text <- if (is.character(x)) x else ifelse(is.na(x), NA, sprintf("%.0f", x))
  structure(readBin(unlist(lapply(text, one)), "double", n = length(x), endian = "little"),
            class = "integer64")
}

# A value as a version of the package that wrote its hash otherwise made it. Form
# 2 is that of an integer64 without 'bit64' (see .hash_state). Such a version
# kept an integer64 as it was given, where this one makes it a number or text.
hashed_earlier <- function(expr, form = 1L) {
  local_mocked_bindings(plain_values = function(v, ...) v, .package = "harnessr")
  st <- harnessr:::.hash_state
  st$form <- form
  on.exit(st$form <- 0L, add = TRUE)
  force(expr)
}

# As in a new session: what this one has worked out of earlier hashes is gone.
forget_hashes <- function() {
  was <- harnessr:::.hash_state$was
  rm(list = ls(was, all.names = TRUE), envir = was)
}

# The object as a file gives it back, in a new session.
from_file <- function(x) {
  f <- tempfile(fileext = ".rds")
  on.exit(unlink(f, expand = FALSE), add = TRUE)
  saveRDS(x, f)
  forget_hashes()
  readRDS(f)
}
