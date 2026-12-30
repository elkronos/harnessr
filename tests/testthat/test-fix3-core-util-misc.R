# Third review round: R/core-util-misc.R.

test_that("clamp_warn() gives a real integer for Inf and for a number past the integer range", {
  big <- .Machine$integer.max
  expect_warning(v <- harnessr:::clamp_warn(Inf, 0, Inf, "n"), class = "gr_clamped")
  expect_identical(v, big)
  expect_warning(v <- harnessr:::clamp_warn(3e9, 0, Inf, "n"), "using 2147483647",
                 class = "gr_clamped")
  expect_identical(v, big)
  expect_warning(v <- harnessr:::clamp_warn(-Inf, -Inf, 10, "n"), class = "gr_clamped")
  expect_identical(v, -big)
  # In range: unchanged, no warning.
  expect_no_warning(v <- harnessr:::clamp_warn(7, 0, Inf, "n"))
  expect_identical(v, 7L)
  expect_no_warning(v <- harnessr:::clamp_warn(big, 0, Inf, "n"))
  expect_identical(v, big)
  # Not an integer setting: Inf is a value like any other.
  expect_no_warning(v <- harnessr:::clamp_warn(Inf, 0, Inf, "x", integer = FALSE))
  expect_identical(v, Inf)
})

test_that("an integer parameter with one bound never resolves to NA", {
  s <- hr_schema(hr_param("overlap_tokens", "integer", default = 0L, min = 0),
                 hr_param("cap", "integer", default = 10L, min = 0, tighten_only = "lower"))
  for (x in list(Inf, 3e9)) {
    v <- suppressWarnings(hr_validate(s, list(overlap_tokens = x)))$overlap_tokens
    expect_identical(v, .Machine$integer.max)
    expect_error(suppressWarnings(hr_validate(s, list(cap = x), loosen = FALSE)),
                 class = "hr_loosened")
  }
})

guard_on <- function(env = parent.frame()) {
  old <- hr_options(secret_guard = TRUE)
  withr::defer(hr_options(secret_guard = old$secret_guard %||% FALSE), envir = env)
}

test_that("outbound_secret_check() reads the schema, its name and the extra fields", {
  withr::local_envvar(DEPLOY_TOKEN = "not-a-real-token-0123456789")
  v <- Sys.getenv("DEPLOY_TOKEN")
  msgs <- list(list(role = "user", content = "hello"))
  check <- harnessr:::outbound_secret_check
  expect_null(check(msgs))
  schema <- list(type = "object",
                 properties = list(a = list(type = "string", description = paste("e.g.", v))),
                 required = list("a"))
  expect_error(check(msgs, schema = schema), class = "hr_secret_outbound")
  expect_error(check(msgs, schema = list(type = "string", enum = c("x", v))),
               class = "hr_secret_outbound")
  expect_error(check(msgs, schema_name = v), class = "hr_secret_outbound")
  expect_error(check(msgs, extra = list(metadata = list(note = v))),
               class = "hr_secret_outbound")
  # Several lists at once, as a caller passes the call's and the client's.
  expect_error(check(msgs, extra = list(list(seed = 1L), list(user = v))),
               class = "hr_secret_outbound")
  # A value used as a field name.
  expect_error(check(msgs, extra = stats::setNames(list(1L), v)), class = "hr_secret_outbound")
  # Fields without a value pass, whatever they hold.
  expect_null(check(msgs, schema = list(type = "object"), schema_name = "result",
                    extra = list(list(seed = 1L, f = function() NULL), NULL)))
  err <- tryCatch(check(msgs, schema_name = v), error = function(e) conditionMessage(e))
  expect_match(err, "DEPLOY_TOKEN", fixed = TRUE)
  expect_false(grepl(v, err, fixed = TRUE))
})

test_that("outbound_secret_check() finds a value that JSON text writes with escapes", {
  check <- harnessr:::outbound_secret_check
  tool_msgs <- function(args) {
    list(list(role = "user", content = "go"),
         list(role = "assistant", content = "",
              tool_calls = list(list(id = "c1", name = "create", arguments = args))),
         list(role = "tool", tool_call_id = "c1", content = "Created x."))
  }
  json <- function(x) as.character(jsonlite::toJSON(x, auto_unbox = TRUE))
  withr::with_envvar(c(DB_PASSWORD = 'pa"ss\\word123'), {
    pw <- Sys.getenv("DB_PASSWORD")
    expect_error(check(tool_msgs(json(list(path = "x", content = paste0("pw=", pw))))),
                 class = "hr_secret_outbound")
    # In a tool definition's parameters.
    tools <- list(list(name = "t", description = "d",
                       parameters = list(type = "object", description = pw)))
    expect_error(check(list(list(role = "user", content = "go")), tools),
                 class = "hr_secret_outbound")
    # Through the public call.
    guard_on()
    cl <- hr_mock_client(function(messages, params) "ok")
    expect_error(hr_call(cl, tool_msgs(json(list(content = paste0("pw=", pw))))),
                 class = "hr_secret_outbound")
  })
  withr::with_envvar(c(GOOGLE_CREDENTIALS = "line-one-abcdef\nline-two-ghijkl"), {
    expect_error(check(tool_msgs(json(list(content = Sys.getenv("GOOGLE_CREDENTIALS"))))),
                 class = "hr_secret_outbound")
  })
  withr::with_envvar(c(DEPLOY_TOKEN = "path/to/secret-0123456789"), {
    # Escapes jsonlite does not write itself: a slash and a \u code.
    expect_error(check(tool_msgs('{"content":"path\\/to\\/secret-0123456789"}')),
                 class = "hr_secret_outbound")
    expect_error(check(tool_msgs('{"content":"path/to/\\u0073ecret-0123456789"}')),
                 class = "hr_secret_outbound")
    # Arguments that are not JSON, or hold no value, pass.
    expect_null(check(tool_msgs('{"content": "a\\\\b" broken')))
    expect_null(check(tool_msgs('{"content":"nothing \\"here\\""}')))
  })
})

test_that("mask_secrets_walk() masks repeated strings once and gives the same result", {
  key <- "sk-abcdefghijklmnopqrstuvwxyz012345"
  per_leaf <- function(x) {
    n <- 0L
    walk <- function(v) {
      if (is.character(v)) {
        m <- harnessr:::mask_secrets(v)
        n <<- n + m$n
        out <- m$text
        attributes(out) <- attributes(v)
        return(out)
      }
      if (is.list(v)) {
        out <- lapply(v, walk)
        attributes(out) <- attributes(v)
        return(out)
      }
      v
    }
    list(value = walk(x), n = n)
  }
  latin <- "caf\xe9"
  Encoding(latin) <- "latin1"
  msg <- list(role = "user", content = paste("the key is", key, "and again", key))
  x <- list(
    requests = lapply(1:6, function(i) list(messages = rep(list(msg), i), step = i)),
    named = c(a = "plain", b = paste("Bearer", key)),
    mixed = c(latin, key, NA_character_, ""),
    clean_latin = latin,
    raw_bytes = "bad \xff byte",
    empty = character(0),
    nothing = NULL,
    number = 3.5,
    mat = matrix(c("x", key, "y", "z"), 2L),
    frame = data.frame(a = c("ok", key), stringsAsFactors = FALSE),
    obj = structure(list(text = key), class = "thing")
  )
  got <- harnessr:::mask_secrets_walk(x)
  want <- per_leaf(x)
  expect_identical(got$value, want$value)
  expect_identical(got$n, want$n)
  expect_gt(got$n, 40L)
  expect_false(any(grepl(key, unlist(got$value), fixed = TRUE, useBytes = TRUE)))
  # Nothing to mask: the value comes back as given.
  clean <- list(a = "x", b = list(c(n = "y"), latin, 1L), c = character(0))
  got <- harnessr:::mask_secrets_walk(clean)
  expect_identical(got$value, clean)
  expect_identical(got$n, 0L)
  expect_identical(harnessr:::mask_secrets_walk(key)$n, 1L)
  expect_identical(harnessr:::mask_secrets_walk(NULL), list(value = NULL, n = 0L))
})

test_that("mask_secrets_walk() scans each distinct string once", {
  calls <- 0L
  testthat::local_mocked_bindings(
    mask_secrets = function(text, values = character(0)) {
      calls <<- calls + 1L
      list(text = text, n = 0L)
    },
    .package = "harnessr"
  )
  x <- lapply(1:50, function(i) list(messages = rep(list(list(content = "same text")), i)))
  harnessr:::mask_secrets_walk(x)
  expect_identical(calls, 1L)
})

test_that("in a C locale a secret that is not ASCII is found in the decoded JSON text of a call", {
  guard_on()
  secret <- rawToChar(charToRaw(enc2utf8("not/a/real/k\u00e9y-0123456789")))
  args <- paste0("{\"q\":\"", gsub("/", "\\/", secret, fixed = TRUE, useBytes = TRUE), "\"}")
  Encoding(args) <- "unknown"
  msgs <- list(list(role = "assistant", content = "",
                    tool_calls = list(list(id = "a", name = "find", arguments = args))))
  withr::local_envvar(DEPLOY_TOKEN = secret)
  err <- withr::with_locale(c(LC_CTYPE = "C"), {
    tryCatch(harnessr:::outbound_secret_check(msgs), error = function(e) class(e))
  })
  expect_true("hr_secret_outbound" %in% err)
})

test_that("the secret guard reads the schema and the extra fields of a call", {
  withr::local_envvar(DEPLOY_TOKEN = "not-a-real-token-0123456789")
  v <- Sys.getenv("DEPLOY_TOKEN")
  guard_on()
  sent <- 0L
  cl <- hr_mock_client(function(m, p) { sent <<- sent + 1L; "{}" })
  schema <- list(type = "object", description = v)
  expect_error(hr_call(cl, "q", schema = schema), "DEPLOY_TOKEN.*the schema",
               class = "hr_secret_outbound")
  expect_error(hr_call(cl, "q", schema = list(type = "object"), schema_name = v),
               class = "hr_secret_outbound")
  expect_error(hr_call(cl, "q", user = v), "the extra body fields", class = "hr_secret_outbound")
  cl$extra_body <- list(metadata = list(note = v))
  err <- tryCatch(hr_call(cl, "q"), error = identity)
  expect_s3_class(err, "hr_secret_outbound")
  expect_false(grepl(v, conditionMessage(err), fixed = TRUE))
  expect_identical(sent, 0L)
  # The client's key and headers are where a credential belongs: not checked.
  testthat::local_mocked_bindings(http_call = function(...) {
    sent <<- sent + 1L
    gr_result(TRUE, "ok", finish_reason = "stop", usage = list(input = 1L, output = 1L))
  }, .package = "harnessr")
  real <- hr_client(model = "gpt-4o", api = "chat", api_key = v, headers = c(`x-gateway` = v))
  expect_true(quiet(hr_call(real, "q", seed = 1L))$ok)
  expect_identical(sent, 1L)
})

test_that("mask_secrets_walk() masks a key used as a name, and counts it", {
  key <- paste0("sk-", strrep("abcdefghij0123456789", 2))
  x <- list(args = stats::setNames(list("v", "w"), c(key, "plain")), other = key,
            vec = stats::setNames(c("a", "b"), c("n", key)), num = stats::setNames(1, key))
  got <- harnessr:::mask_secrets_walk(x)
  expect_identical(got$n, 4L)
  expect_identical(names(got$value), names(x))
  expect_identical(names(got$value$args), c("<masked>", "plain"))
  expect_identical(names(got$value$vec), c("n", "<masked>"))
  expect_identical(names(got$value$num), "<masked>")
  # Two keys in one list stay two names.
  two <- harnessr:::mask_secrets_walk(stats::setNames(list(1, 2), paste0(key, c("A", "B"))))
  expect_identical(two$n, 2L)
  expect_false(anyDuplicated(names(two$value)) > 0L)
  # In a saved trace.
  old <- hr_options("mask_secrets")
  on.exit(hr_options(mask_secrets = old), add = TRUE)
  hr_options(mask_secrets = TRUE)
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "n", call_id = "1", status = "ok",
                 args = stats::setNames(list("v"), key), other = key)
  f <- withr::local_tempfile(fileext = ".json")
  quiet(hr_trace_save(tr, f))
  txt <- paste(readLines(f, encoding = "UTF-8", warn = FALSE), collapse = "\n")
  expect_no_match(txt, key, fixed = TRUE)
  expect_identical(jsonlite::parse_json(txt)$masked, 2L)
  expect_s3_class(hr_trace_read(f), "gr_trace")
})

test_that("a key in a row name, a factor level, a slot or a nested trace is masked in a saved trace", {
  key <- paste0("sk-", strrep("abcdefghij0123456789", 2))
  walk <- harnessr:::mask_secrets_walk
  d <- data.frame(v = 1:3, row.names = c(paste0(key, "A"), "plain", paste0(key, "B")))
  got <- walk(list(d = d))
  expect_identical(got$n, 2L)
  expect_s3_class(got$value$d, "data.frame")
  expect_identical(row.names(got$value$d), c("<masked>", "plain", "<masked> 1"))
  expect_identical(got$value$d$v, 1:3)
  # Ordinary row names, the automatic ones too, and levels stay as they are.
  same <- list(a = data.frame(v = 1:2), b = data.frame(v = 1, row.names = "r"), f = factor(c("a", "b")), k = key)
  expect_identical(walk(same)$value[1:3], same[1:3])
  # Two keys are one level, as they are one text in a character vector.
  f <- factor(c("a", paste0(key, "A"), paste0(key, "B"), "a", NA))
  got <- walk(f)
  expect_identical(as.character(got$value), c("a", "<masked>", "<masked>", "a", NA))
  expect_identical(got$n, 2L)
  expect_identical(got$value, factor(c("a", "<masked>", "<masked>", "a", NA), levels = levels(got$value)))
  o <- walk(factor(key, levels = c("low", key), ordered = TRUE))$value
  expect_true(is.ordered(o))
  expect_identical(levels(o), c("low", "<masked>"))
  # A level no value has is not in the clear either.
  expect_identical(walk(factor("a", levels = c("a", key)))$n, 1L)
  # A copy masked before keeps its names apart from new ones.
  again <- walk(stats::setNames(list(1, 2), c(key, "<masked>")))$value
  expect_identical(names(again), c("<masked> 1", "<masked>"))

  where <- new.env()
  methods::setClass("HrMaskS", methods::representation(x = "character", l = "list"), where = where)
  on.exit(methods::removeClass("HrMaskS", where = where), add = TRUE)
  s4 <- methods::new(methods::getClass("HrMaskS", where = where), x = key, l = list(f = factor(key)))

  old <- hr_options("mask_secrets")
  on.exit(hr_options(mask_secrets = old), add = TRUE)
  hr_options(mask_secrets = TRUE)
  inner <- hr_trace()
  hr_trace_event(inner, "tool", name = "n", call_id = "1", status = "ok", args = list(a = key))
  tr <- hr_trace()
  hr_trace_event(tr, "tool", name = "n", call_id = "1", status = "ok",
                 args = list(d = d, f = factor(key), s = s4, t = inner))
  path <- withr::local_tempfile(fileext = ".json")
  quiet(hr_trace_save(tr, path))
  txt <- paste(readLines(path, encoding = "UTF-8", warn = FALSE), collapse = "\n")
  expect_no_match(txt, key, fixed = TRUE)
  expect_match(txt, "\"_row\": \"<masked>\"", fixed = TRUE)
  expect_identical(jsonlite::parse_json(txt)$masked, 6L)
  # The trace of the session keeps what it held.
  expect_identical(row.names(d)[1], paste0(key, "A"))
  expect_identical(s4@x, key)
  expect_identical(levels(f)[2], paste0(key, "A"))
})
