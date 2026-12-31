# hr_arm(): the hash of code that holds a character outside ASCII must not
# depend on the session's locale.

with_ctype <- function(locale, code) {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(suppressWarnings(Sys.setlocale("LC_CTYPE", old)), add = TRUE)
  got <- suppressWarnings(Sys.setlocale("LC_CTYPE", locale))
  if (!nzchar(got)) testthat::skip(paste("no locale", locale))
  force(code)
}

utf8_ctype <- function() {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(suppressWarnings(Sys.setlocale("LC_CTYPE", old)), add = TRUE)
  for (loc in c("en_US.UTF-8", "C.UTF-8", "en_US.utf8", "C.utf8")) {
    if (nzchar(suppressWarnings(Sys.setlocale("LC_CTYPE", loc))) && isTRUE(l10n_info()[["UTF-8"]])) {
      return(loc)
    }
  }
  testthat::skip("no UTF-8 locale")
}

# A script with accented literals, read as each locale reads it: under C the
# strings are bytes with no encoding mark, under UTF-8 they are characters.
accent_file <- function() {
  path <- tempfile(fileext = ".R")
  writeBin(charToRaw(paste0(
    "run_fn <- function(item, ctx, lang = \"fran\xc3\xa7ais\") {\n",
    "  paste(\"R\xc3\xa9sume en une phrase, sans rien ajouter, en\", lang, prompt, item)\n",
    "}\n",
    "prompt <- \"Sois bref, s'il te pla\xc3\xaet.\"\n")), path)
  path
}

accent_hashes <- function(path) {
  env <- new.env(parent = globalenv())
  sys.source(path, envir = env, keep.source = FALSE)
  arm <- hr_arm("a", env$run_fn, params = list(note = env$prompt, helper = env$run_fn))
  list(hash = arm$hash, code = fn_fingerprint(env$run_fn)$code, old = arm_hash_locale(arm))
}

test_that("hr_arm() gives code with accented literals one hash in C and in UTF-8", {
  utf <- utf8_ctype()
  path <- accent_file()
  on.exit(unlink(path), add = TRUE)
  in_c <- with_ctype("C", accent_hashes(path))
  in_utf <- with_ctype(utf, accent_hashes(path))
  expect_identical(in_c$hash, in_utf$hash)
  expect_identical(in_c$code, in_utf$code)
  expect_false(any(grepl("[^\001-\177]", in_c$code, useBytes = TRUE)))
  expect_true(any(grepl("R<U+00E9>sume", in_c$code, fixed = TRUE)))
  # The earlier hash is still there for a stored one, and it is the one
  # that moved with the locale.
  expect_false(identical(in_c$old, in_utf$old))
  expect_false(identical(in_utf$old, in_utf$hash))
})

test_that("the hash does not depend on how the literal is encoded", {
  utf <- utf8_ctype()
  marked <- "R\u00e9sume"
  latin <- iconv(marked, "UTF-8", "latin1")
  bare <- marked
  Encoding(bare) <- "unknown"
  mk <- function(s) eval(bquote(function(item, ctx) paste(.(s), item)), globalenv())
  hashes <- function() vapply(list(marked, latin, bare), function(s) hr_arm("a", mk(s))$hash, "")
  in_c <- with_ctype("C", hashes())
  in_utf <- with_ctype(utf, hashes())
  expect_length(unique(c(in_c, in_utf)), 1L)
  expect_false(identical(in_c[[1]], hr_arm("a", mk("Resume"))$hash))
})

test_that("names and tags outside ASCII, and a wide line, hash alike in both locales", {
  utf <- utf8_ctype()
  # Built under UTF-8: under C as.name() cannot hold the character at all.
  f <- with_ctype(utf, {
    nm <- intToUtf8(c(99L, 97L, 102L, 233L))
    f <- function(item, ctx) NULL
    fm <- alist(item = , ctx = , x = 1)
    names(fm)[3] <- nm
    formals(f) <- fm
    cl <- call("list", as.name(nm), c("a", intToUtf8(233L)),
               paste("une phrase assez longue pour que la ligne soit coupee ici",
                     intToUtf8(c(233L, 8203L, 128512L))), quote(item))
    names(cl) <- c("", intToUtf8(c(233L, 116L, 233L)), "", "", "")
    body(f) <- cl
    environment(f) <- globalenv()
    f
  })
  in_c <- with_ctype("C", list(hr_arm("a", f)$hash, fn_fingerprint(f)$code))
  in_utf <- with_ctype(utf, list(hr_arm("a", f)$hash, fn_fingerprint(f)$code))
  expect_identical(in_c, in_utf)
  expect_true(any(grepl("caf<U+00E9>", in_c[[2]], fixed = TRUE)))
})

test_that("fp_ascii() spells characters out and keeps strings apart", {
  expect_identical(fp_ascii(c("plain", NA, "")), c("plain", NA, ""))
  expect_identical(fp_ascii(intToUtf8(c(100L, 233L, 32L, 128512L))), "d<U+00E9> <U+1F600>")
  # A literal that already reads like a code point is not the character.
  expect_identical(fp_ascii("<U+00E9>"), "<U+003C>U+00E9>")
  expect_false(identical(fp_ascii("<U+00E9>"), fp_ascii("\u00e9")))
  expect_false(identical(fp_ascii("<U+003C>U+00E9>"), fp_ascii("<U+00E9>")))
  raw <- "R\xe9"
  Encoding(raw) <- "bytes"
  expect_identical(fp_ascii(raw), "R<e9>")
})

test_that("code that is all ASCII keeps the hash it had", {
  f <- function(item, ctx) paste("plain <tag> text", item)
  environment(f) <- globalenv()
  expect_identical(fp_ascii_fn(f), f)
  arm <- hr_arm("a", f, params = list(k = 1, s = "x"))
  expect_identical(arm_hash_locale(arm), arm$hash)
  # A function with attributes or a missing argument comes back untouched.
  g <- structure(function(item, ctx, ...) if (missing(item)) NULL else item[, 1], class = "marked")
  expect_identical(fp_ascii_fn(g), g)
  expect_identical(fp_ascii_fn(sum), sum)
})

test_that("a value with no encoding mark hashes as the marked one does", {
  utf <- utf8_ctype()
  marked <- "pla\u00eet"
  bare <- marked
  Encoding(bare) <- "unknown"
  f <- function(item, ctx) item
  environment(f) <- globalenv()
  h <- function(s) {
    p <- list(p = s, nested = list(q = c(s, "a")))
    names(p$nested) <- s
    hr_arm("a", f, params = p)$hash
  }
  in_c <- with_ctype("C", c(h(marked), h(bare)))
  in_utf <- with_ctype(utf, c(h(marked), h(bare)))
  expect_length(unique(c(in_c, in_utf)), 1L)
})

test_that("a changed accented literal still changes the hash", {
  mk <- function(s) eval(bquote(function(item, ctx) paste(.(s), item)), globalenv())
  expect_false(identical(hr_arm("a", mk("R\u00e9sume"))$hash, hr_arm("a", mk("R\u00e8sume"))$hash))
  arm <- hr_arm("a", mk("R\u00e9sume"))
  expect_silent(check_arms(list(arm)))
})

# The hash of an arm with `x` among its params.
param_hash <- function(x) hr_arm("a", function(item, ctx) item, params = list(p = x))$hash

test_that("a list with dimensions can be a param, and its shape is in the hash", {
  square <- matrix(list(1, 2, 3, 4), 2)
  expect_false(identical(param_hash(square), param_hash(matrix(list(1, 2, 3, 4), 1))))
  # A function in it is still given by its code, so the hash is one in every session.
  held <- function() matrix(list(1, local(function(x) x + 1)), 1)
  expect_identical(param_hash(held()), param_hash(held()))
  # One with a class of its own keeps it.
  classed <- structure(square, class = "grid")
  expect_false(identical(param_hash(classed), param_hash(square)))
})

test_that("row names and other attributes of a param are in the hash", {
  apart <- function(a, b) expect_false(identical(param_hash(a), param_hash(b)))
  apart(data.frame(x = 1:2, row.names = c("yes", "no")), data.frame(x = 1:2, row.names = c("no", "yes")))
  apart(structure(list(1), strict = TRUE), structure(list(1), strict = FALSE))
  apart(structure(1, strict = TRUE), structure(1, strict = FALSE))
  apart(as.difftime(5, units = "mins"), as.difftime(5, units = "hours"))
  apart(matrix(1:2, 1, dimnames = list(NULL, c("a", "b"))),
        matrix(1:2, 1, dimnames = list(NULL, c("b", "a"))))
  # Deeper, and in a value the code reads.
  apart(list(list(structure("x", k = 1))), list(list(structure("x", k = 2))))
  reads <- function(v) hr_arm("a", function(item, ctx) v)$hash
  expect_false(identical(reads(structure(1, k = 1)), reads(structure(1, k = 2))))
  # The order they were set in does not count.
  expect_identical(param_hash(structure(1, k = 1, j = 2)), param_hash(structure(1, j = 2, k = 1)))
})

test_that("attributes that are no setting leave the hash of an arm as it was", {
  as_was <- function(x) expect_null(harnessr:::fp_attributes(x))
  d <- data.frame(x = c(5, 6, 7))
  as_was(d)
  # Where a row was in another table, not a name someone gave it.
  as_was(d[d$x > 5, , drop = FALSE])
  as_was(factor(c("u", "v")))
  as_was(c(a = 1))
  as_was(y ~ x)
  # An environment has no content that can be hashed the same twice.
  own <- function() structure(list(1), state = new.env())
  expect_identical(param_hash(own()), param_hash(own()))
  arm <- hr_arm("a", function(item, ctx) item, params = list(p = structure(1, k = "x")))
  f <- withr::local_tempfile()
  saveRDS(arm, f)
  expect_silent(harnessr:::check_arms(readRDS(f)))
})

test_that("arms given as plain lists that differ in an attribute are two arms", {
  hash <- harnessr:::exp_arm_hash
  expect_false(identical(hash(list(p = structure(1, k = 1))), hash(list(p = structure(1, k = 2)))))
  expect_false(identical(hash(list(p = structure(list(1), k = 1))),
                         hash(list(p = structure(list(1), k = 2)))))
  plain <- list(k = 1, n = NULL, d = data.frame(x = 1:2), s = list("a", factor("b")))
  expect_identical(hash(plain), hr_hash(plain))
})

test_that("what a value stores when it is only used leaves the hash of an arm as it was", {
  # data.table writes an index on the table at the first lookup[id == 1], by
  # reference, so into the arm as well. Written here on the arm by hand.
  table <- structure(list(id = 1:2, v = c("x", "y")), row.names = 1:2, class = c("data.table", "data.frame"))
  used <- function(x) structure(x, index = structure(integer(0), "__id" = integer(0)))
  arm <- hr_arm("a", function(item, ctx) item, params = list(lookup = table, deep = list(table)))
  later <- arm
  later$params$lookup <- used(table)
  later$params$deep[[1]] <- used(table)
  expect_silent(harnessr:::check_arms(list(later)))
  expect_identical(param_hash(used(table)), param_hash(table))
  expect_identical(harnessr:::exp_arm_hash(list(p = used(table))), harnessr:::exp_arm_hash(list(p = table)))
  # The key is set by a person, and an index of another class is its content.
  expect_false(identical(param_hash(structure(table, sorted = "id")), param_hash(table)))
  series <- function(at) structure(1:2, index = at, class = "zoo")
  expect_false(identical(param_hash(series(1:2)), param_hash(series(3:4))))
  # A matrix of the Matrix package keeps the factorisation that solve() made.
  sparse <- function(...) structure(1, ..., class = structure("dsCMatrix", package = "Matrix"))
  expect_identical(param_hash(sparse(factors = list(chol = 1))), param_hash(sparse(factors = list())))
  expect_false(identical(param_hash(sparse(uplo = "U")), param_hash(sparse(uplo = "L"))))
})

test_that("an arm refuses a parameter given twice", {
  run <- function(item, ctx) ctx$params$k
  expect_error(hr_arm("x", run, params = list(k = 1, k = 2)), "'k'", class = "hr_bad_arm")
  expect_identical(hr_arm("x", run, params = list(k = 1, j = 2))$params, list(k = 1, j = 2))
  # So does a recipe's arm, and any reading that takes the same overrides.
  expect_error(gr_arm("fast", list(top_k = 3L, top_k = 9L)), "'top_k'", class = "gr_bad_setting")
  expect_error(answer_document(gr_example(), "What was revenue?", "fast", top_k = 3L, top_k = 9L,
                               client = hr_mock_client("45.2")), "'top_k'", class = "gr_bad_setting")
})

test_that("a value left in the workspace with the name of a local variable is no part of an arm's hash", {
  names_used <- c("out", "i", "x", "f", "prompt", "score", "k")
  clean <- function() suppressWarnings(rm(list = intersect(names_used, ls(globalenv())), envir = globalenv()))
  old <- mget(names_used, envir = globalenv(), inherits = FALSE, ifnotfound = list(NULL))
  on.exit({
    clean()
    for (n in names(old)) if (!is.null(old[[n]])) assign(n, old[[n]], envir = globalenv())
  })
  hash <- function(run, name, value) {
    clean()
    if (!is.null(value)) assign(name, value, envir = globalenv())
    environment(run) <- globalenv()
    hr_arm("a", run)$hash
  }
  same <- function(name, a, b, run) expect_identical(hash(run, name, a), hash(run, name, b))
  apart <- function(name, a, b, run) expect_false(identical(hash(run, name, a), hash(run, name, b)))
  loop <- function(item, ctx) {
    out <- toupper(item)
    for (i in 1:2) out <- paste0(out, i)
    out
  }
  same("out", NULL, "junk", loop)
  same("i", NULL, 3, loop)
  same("x", NULL, 3, function(item, ctx) sapply(1:2, function(x) x + 1))
  same("f", NULL, 5, function(item, ctx) {
    f <- ctx$params$ask
    sapply(1:2, function(f) f + 1)
    f(item)
  })
  # What the code reads from outside before, or without, giving it a value.
  apart("prompt", "A", "B", function(item, ctx) {
    prompt <- paste(prompt, item)
    prompt
  })
  apart("prompt", "A", "B", function(item, ctx) {
    if (nchar(item) > 3) prompt <- "z"
    prompt
  })
  apart("prompt", "A", "B", function(item, ctx) {
    k <- function() prompt
    z <- k()
    prompt <- "q"
    z
  })
  # Code that can look past its own variable.
  apart("prompt", "A", "B", function(item, ctx) {
    prompt <- "q"
    rm(prompt)
    prompt
  })
  apart("prompt", "A", "B", function(item, ctx) {
    prompt <- "q"
    do.call("rm", list("prompt"))
    prompt
  })
  apart("prompt", "A", "B", function(item, ctx) {
    prompt <- "q"
    eval(quote(prompt), globalenv())
  })
  apart("prompt", "A", "B", function(item, ctx) {
    prompt <- "q"
    with(globalenv(), prompt)
  })
  # A call passes over a local variable that is no function.
  one <- eval(quote(function(x) 1), globalenv())
  two <- eval(quote(function(x) 2), globalenv())
  apart("score", one, two, function(item, ctx) {
    score <- stats::median(item)
    score(item)
  })
  apart("score", one, two, function(item, ctx) {
    score <- nchar(item)
    sapply(item, score)
  })
  # A factory's prompt hides a workspace function of that name.
  made <- function() local({
    prompt <- "A"
    function(item, ctx) paste(prompt, item)
  }, envir = new.env(parent = globalenv()))
  h <- function(value) {
    clean()
    if (!is.null(value)) assign("prompt", value, envir = globalenv())
    hr_arm("a", made())$hash
  }
  expect_identical(h(NULL), h(one))
})

test_that("an experiment with a chain and its runs made while such a value was hashed are still accepted", {
  on.exit(suppressWarnings(rm("out", envir = globalenv())))
  assign("out", "junk", envir = globalenv())
  work <- eval(quote(function(item, ctx) {
    out <- toupper(item)
    out
  }), globalenv())
  arms <- function() list(m = hr_arm("m", work), c = hr_chain(up = hr_step("up", work), name = "c"))
  tasks <- list(t = list(id = "t"))
  ran <- 0
  run <- function(arm, task, seed, run_dir) {
    ran <<- ran + 1
    list(score = 1, spent_usd = 0)
  }
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  hr_experiment(arms(), tasks, run, dir, seeds = 1L)
  now <- vapply(arms(), function(a) a$hash, "")
  was <- vapply(now, function(h) harnessr:::hash_earlier(h)[1], "")
  expect_false(anyNA(was))
  for (f in file.path(dir, c("experiment.json", "results.jsonl"))) {
    text <- readLines(f)
    for (a in names(now)) text <- gsub(now[[a]], was[[a]], text, fixed = TRUE)
    writeLines(text, f)
  }
  again <- hr_experiment(arms(), tasks, run, dir, seeds = 1L)
  expect_identical(ran, 2)
  expect_identical(sort(again$arm_hash), sort(unname(was)))
  # The value gone, the arm has the hash it has with it.
  rm("out", envir = globalenv())
  expect_identical(vapply(arms(), function(a) a$hash, ""), now)
})
