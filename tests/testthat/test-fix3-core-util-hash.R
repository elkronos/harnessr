# hr_hash(): values that differ hash apart, and a value that needed no marker
# keeps the hash it had.

differ <- function(a, b) expect_false(identical(hr_hash(a), hr_hash(b)))

test_that("hr_hash() tells a missing string from the text NA", {
  differ(NA_character_, "NA")
  differ(c("a", NA), c("a", "NA"))
  differ(list(a = NA_character_), list(a = "NA"))
  differ(factor(NA_character_), factor("NA"))
  differ("\u0003NA", NA_character_)
  # Names too.
  differ(stats::setNames(1, NA_character_), c("NA" = 1))
  differ(stats::setNames(list(1), NA_character_), list("NA" = 1))
})

test_that("hr_hash() tells apart doubles that 15 digits do not", {
  differ(1e15, 1e15 + 1)
  differ(0.1 + 0.2, 0.3)
  differ(list(a = 0.30000000000000004), list(a = 0.3))
  differ(c(1, 2 / 3), c(1, 0.666666666666667))
  differ(complex(real = 0.1 + 0.2, imaginary = 1), complex(real = 0.3, imaginary = 1))
  expect_identical(hr_hash(0.1 + 0.2), hr_hash(0.30000000000000004))
  # Not finite, and missing, still hash, each apart.
  h <- vapply(list(NA_real_, NaN, Inf, -Inf), hr_hash, character(1))
  expect_false(anyDuplicated(h) > 0L)
})

test_that("hr_hash() tells an empty vector from an empty string", {
  differ(character(0), "")
  differ(list(a = character(0)), list(a = ""))
  differ(factor(character(0)), factor(""))
})

test_that("hr_hash() counts names, and no value can spell them", {
  differ(c(a = "x"), "[a]x")
  differ(c("a]x" = ""), c(a = "x]"))
  differ(c("a,b" = "x"), c("a" = "x", "b" = "x")[1])
  differ(stats::setNames(c("x", "y"), c("a,b", "c")), stats::setNames(c("x", "y"), c("a", "b,c")))
  differ(list("x", "y"), list(`1` = "x", `2` = "y"))
  differ(list(5), list(`1` = 5))
  differ(list("a=character:b" = "c"), list(a = "b=character:c"))
})

test_that("hr_hash() counts dimensions and factor levels", {
  differ(matrix(1:4, 2), matrix(1:4, 1))
  differ(matrix(1:6, 2), matrix(1:6, 3))
  differ(matrix(1:4, 2), 1:4)
  differ(array(1:8, c(2, 2, 2)), array(1:8, c(2, 4)))
  differ(factor(c("a", "b")), factor(c("a", "b"), levels = c("b", "a")))
  differ(factor("a", levels = c("a", "b")), factor("a"))
})

test_that("a value that needed no marker keeps its hash", {
  plain <- list(
    "x", c("a", "b"), 1L, 1:3, 1, 0.3, 0.05, 1e15, 1e-8, 2^53, -1.5, TRUE, NA, NA_real_,
    NA_integer_, NaN, Inf, integer(0), numeric(0), logical(0), NULL, list(), c(a = 1, b = 2),
    c(a = "x"), list(a = 1, b = list(c = "d", "e")), list("x", "y"),
    list(model = "m", temperature = 0.7, tools = list(list(name = "t", n = 2L))),
    "a\u0002b", function(x) x + 1
  )
  for (x in plain) expect_identical(hr_hash(x), hr_hash(x, exact = FALSE))
})

test_that("exact = FALSE gives the earlier serialisation, and gr_hash() is as it was", {
  expect_identical(hr_hash(NA_character_, exact = FALSE), hr_hash("NA", exact = FALSE))
  expect_identical(hr_hash(1e15, exact = FALSE), hr_hash(1e15 + 1, exact = FALSE))
  expect_identical(hr_hash(character(0), exact = FALSE), hr_hash("", exact = FALSE))
  expect_identical(hr_hash(matrix(1:4, 2), exact = FALSE), hr_hash(matrix(1:4, 1), exact = FALSE))
  expect_identical(hr_hash(list(5), exact = FALSE), hr_hash(list(`1` = 5), exact = FALSE))
  expect_identical(hr_hash(c(a = "x"), exact = FALSE), hr_hash("[a]x", exact = FALSE))
  expect_error(hr_hash(1, exact = NA), class = "gr_bad_setting")
  # The frozen key: these are the hashes it gave before the change.
  gr <- asNamespace("harnessr")$gr_hash
  expect_identical(gr(NA_character_), gr("NA"))
  expect_identical(gr(1e15), gr(1e15 + 1))
  expect_identical(gr(matrix(1:4, 2)), gr(matrix(1:4, 1)))
  expect_identical(gr(list(a = 1, b = "x")), "5085449168594c86")
})

test_that("hr_hash() is the same hash in every session for marked values", {
  expect_identical(hr_hash(list(a = NA_character_, b = 0.1 + 0.2, c = character(0))), "b764d4158ff16d7036f3a57e855fc2b7032e8662d6ef059ddd99e66c501888d9")
  expect_identical(hr_hash(list(a = 1, b = "x")), "b3fd7dc6a2430b1c04ea9130b7b95fada01f741dd5d6ba376a3c1dc2ce784eef")
})

test_that("hr_hash() counts the dimensions of a list", {
  shaped <- function(...) {
    x <- list(1, 2, 3, 4)
    dim(x) <- c(...)
    x
  }
  differ(shaped(2, 2), shaped(1, 4))
  differ(shaped(2, 2), shaped(4, 1))
  differ(matrix(list(), 0, 2), matrix(list(), 2, 0))
  expect_identical(hr_hash(shaped(2, 2)), hr_hash(shaped(2, 2)))
  # The earlier serialisation is as it was, and so is a data frame's.
  expect_identical(hr_hash(shaped(2, 2), exact = FALSE), hr_hash(shaped(1, 4), exact = FALSE))
  expect_identical(harnessr:::hash_parts(data.frame(x = 1:2))[1], "=<data.frame:1>")
})

test_that("hr_hash() tells apart code that differs in a number's last digits or in quotes", {
  one <- eval(quote(function() 0.1234567890123456), globalenv())
  two <- eval(quote(function() 0.1234567890123457), globalenv())
  differ(one, two)
  differ(eval(quote(function(a = 0.1234567890123456) a), globalenv()),
         eval(quote(function(a = 0.1234567890123457) a), globalenv()))
  differ(quote(f(x)), quote(f("x")))
  differ(quote(f(0.1234567890123456)), quote(f(0.1234567890123457)))
  differ(y ~ x, y ~ "x")
  differ(expression(x), expression("x"))
  # Ordinary code keeps its hash, an empty argument and a call to a function included.
  plain <- eval(quote(function(x, n = 0.1) x[1, ] * n + 1e6), globalenv())
  expect_identical(hr_hash(plain), hr_hash(plain, exact = FALSE))
  expect_identical(hr_hash(sum), hr_hash(sum, exact = FALSE))
  # An arm takes its code the same way.
  arm <- function(f) hr_arm("a", f)$hash
  expect_false(identical(arm(eval(quote(function(item, client, trace, seed) 0.1234567890123456), globalenv())),
                         arm(eval(quote(function(item, client, trace, seed) 0.1234567890123457), globalenv()))))
})

test_that("hr_hash() takes a date-time as its instant, whatever the time zone", {
  old <- Sys.getenv("TZ", unset = NA)
  on.exit(if (is.na(old)) Sys.unsetenv("TZ") else Sys.setenv(TZ = old))
  at <- as.POSIXct(1.7e9, origin = "1970-01-01")
  item <- list(id = "a", at = at)
  hashes <- vapply(c("UTC", "America/Chicago", "Asia/Tokyo"), function(tz) {
    Sys.setenv(TZ = tz)
    c(hr_hash(item), hr_hash(at), hr_hash(as.POSIXlt(at)))
  }, character(3))
  for (i in 1:3) expect_length(unique(hashes[i, ]), 1L)
  differ(as.POSIXct("2024-03-01 12:00", tz = "UTC"), as.POSIXct("2024-03-01 12:00", tz = "Asia/Tokyo"))
  differ(as.POSIXlt("2024-03-01 12:00", tz = "UTC"), as.POSIXlt("2024-03-02 12:00", tz = "UTC"))
  # The hash a session in UTC always gave.
  Sys.setenv(TZ = "UTC")
  expect_identical(hr_hash(at), hr_hash(at, exact = FALSE))
  # A task's hash too, where the value goes through the fingerprint first.
  lt <- as.POSIXlt("2024-03-01 12:00", tz = "Asia/Tokyo")
  task_hash <- function(x) harnessr:::exp_task_hash(list(id = "a", at = x))
  one <- task_hash(lt)
  Sys.setenv(TZ = "America/Chicago")
  expect_identical(task_hash(lt), one)
})

test_that("a POSIXlt made without a zone has one hash in an arm or a task, whatever the time zone", {
  old <- Sys.getenv("TZ", unset = NA)
  on.exit(if (is.na(old)) Sys.unsetenv("TZ") else Sys.setenv(TZ = old))
  run <- function(item, ctx) 1
  hashes <- function() {
    # Made anew: R writes the session's zone into it.
    v <- as.POSIXlt(as.POSIXct(1.7e9, origin = "1970-01-01"))
    c(hr_arm("a", run, params = list(w = v))$hash,
      harnessr:::exp_task_hash(list(id = "a", w = v)),
      harnessr:::exp_arm_hash(list(name = "a", w = v)))
  }
  Sys.unsetenv("TZ")
  want <- hashes()
  for (tz in c("UTC", "Europe/Paris", "America/Chicago")) {
    Sys.setenv(TZ = tz)
    expect_identical(hashes(), want, info = tz)
  }
})

test_that("hr_hash() gives code one hash whatever its place in a file, keep.source and the locale", {
  code <- function(text, keep) hr_hash(parse(text = text, keep.source = keep))
  text <- "x[1, ] + 1; {\n  y\n}; function(a, b = 2) { a }"
  expect_identical(code(text, TRUE), code(text, FALSE))
  expect_identical(code(paste0("\n\n", text), TRUE), code(text, FALSE))
  differ(parse(text = "x + 1", keep.source = TRUE), parse(text = "x + 2", keep.source = TRUE))
  nested <- function(keep) list(quote(f), as.call(list(quote(g), parse(text = "x + 1", keep.source = keep))))
  expect_identical(hr_hash(nested(TRUE)), hr_hash(nested(FALSE)))
  # Code placed in a function as a value.
  inside <- function(keep) {
    f <- eval(quote(function(item, client, trace, seed) NULL), globalenv())
    body(f) <- as.call(list(quote(length), parse(text = "x + 1", keep.source = keep)))
    f
  }
  expect_identical(hr_hash(inside(TRUE)), hr_hash(inside(FALSE)))
  # An arm whose closure holds such code.
  arm <- function(keep) {
    p <- parse(text = "x + 1", keep.source = keep)
    hr_arm("a", eval(quote(function(item, client, trace, seed) p), list2env(list(p = p), parent = globalenv())))$hash
  }
  expect_identical(arm(TRUE), arm(FALSE))
  # Text in a call that is not ASCII, which deparse() writes by the locale.
  loc <- Sys.getlocale("LC_CTYPE")
  on.exit(suppressWarnings(Sys.setlocale("LC_CTYPE", loc)))
  word <- "caf\u00e9"
  cl <- as.call(list(quote(f), word, as.name("x")))
  here <- hr_hash(cl)
  suppressWarnings(Sys.setlocale("LC_CTYPE", "C"))
  expect_identical(hr_hash(cl), here)
  differ(cl, as.call(list(quote(f), "caf<U+00E9>", as.name("x"))))
})

test_that("hr_hash() gives a 64-bit integer one hash with 'bit64' loaded or not, and every digit of it", {
  # What 'bit64' adds when it is loaded, found from the workspace.
  with_bit64 <- function(expr) {
    assign("as.character.integer64", function(x, ...) as.character(harnessr:::int64_text(x)), envir = globalenv())
    on.exit(rm("as.character.integer64", envir = globalenv()))
    force(expr)
  }
  x <- as_int64(c("1", "2", "3"))
  h <- hr_hash(x)
  expect_identical(with_bit64(hr_hash(x)), h)
  expect_identical(with_bit64(hr_hash(list(a = x))), hr_hash(list(a = x)))
  big <- c("1234567890123456789", "1234567890123456788")
  differ(as_int64(big[1]), as_int64(big[2]))
  differ(as_int64("3"), 3)
  # An experiment begun without 'bit64' goes on with it, and one begun by the
  # version that hashed the raw bits goes on too.
  run <- function(arm, task, seed, run_dir) list(score = 1, spent_usd = 0)
  tasks <- list(a = list(id = "a", n = x), b = list(id = "b", n = x))
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE), add = TRUE)
  first <- hr_experiment(list(m = list(k = x)), tasks, run, dir, seeds = 1L)
  expect_identical(nrow(with_bit64(hr_experiment(list(m = list(k = x)), tasks, run, dir, seeds = 1L))), nrow(first))
  raw <- function(v) {
    s <- paste(c("=<list:2>", "/id=character:a", paste0("/n=integer64:", paste(as.character(unclass(v)),
                                                                                  collapse = "\u0002"))), collapse = "\u0001")
    digest::digest(charToRaw(enc2utf8(s)), algo = "sha256", serialize = FALSE)
  }
  expect_true(harnessr:::hash_same(hr_hash(list(id = "a", n = x)), raw(x)))
  expect_false(harnessr:::hash_same(hr_hash(list(id = "a", n = x)), raw(as_int64(c("1", "2", "4")))))
  f <- file.path(dir, "experiment.json")
  mf <- jsonlite::fromJSON(f, simplifyVector = FALSE)
  mf$task_hashes$a <- raw(x)
  writeLines(jsonlite::toJSON(mf, auto_unbox = TRUE, digits = NA), f)
  expect_identical(nrow(hr_experiment(list(m = list(k = x)), tasks, run, dir, seeds = 1L)), nrow(first))
  tasks$a$n <- as_int64(c("1", "2", "4"))
  expect_error(hr_experiment(list(m = list(k = x)), tasks, run, dir, seeds = 1L), class = "hr_experiment_changed")
})

test_that("hr_hash() tells apart lists at any depth and values whose class gives itself back", {
  nest <- function(x, n) {
    for (i in seq_len(n)) x <- list(x)
    x
  }
  for (n in c(33, 40, 3000)) differ(nest(1, n), nest(2, n))
  differ(nest(1, 40), nest(1, 41))
  differ(package_version("1.0"), package_version("2.5.1"))
  differ(package_version("1.10"), package_version("1.1"))
  differ(nest(package_version("1.0"), 50), nest(package_version("2.0"), 50))
  differ(utils::person("Ann", "Lee"), utils::person("Bo", "Lee"))
  arm <- function(v) hr_arm("a", function(item, ctx) 1, params = list(v = package_version(v)))$hash
  expect_false(identical(arm("1.0"), arm("2.0")))
  # Values that did not collide keep the hash they had.
  old <- function(x) {
    st <- harnessr:::.hash_state
    st$form <- 1L
    on.exit(st$form <- 0L, add = TRUE)
    hr_hash(x)
  }
  same <- list(list(), list(a = 1, b = list("x", NA)), mtcars, matrix(list(1, 2, 3, 4), 2), list(`1` = 2, 3),
               structure(list(a = 1), class = "foo"), as.pairlist(list(a = 1)),
               I(list(1, "b")), as.POSIXlt("2026-01-01", tz = "UTC"), nest(5, 20), list(list(), NULL),
               stats::lm(mpg ~ wt, mtcars))
  for (x in same) expect_identical(hr_hash(x), old(x))
  expect_false(identical(hr_hash(package_version("1.0")), old(package_version("1.0"))))
})

test_that("what an earlier version saved with a version value or a deep list is still accepted", {
  st <- harnessr:::.hash_state
  earlier <- function(expr) {
    st$form <- 1L
    on.exit(st$form <- 0L, add = TRUE)
    force(expr)
  }
  item <- list(a = list(q = "x", needs = package_version("1.0")))
  ref <- earlier(hr_reference(I(item), labels = 1, cluster = "c", split = "test"))
  expect_false(identical(ref$hash, hr_reference(I(item), labels = 1, cluster = "c", split = "test")$hash))
  expect_silent(harnessr:::check_reference(ref))
  ref$items$a$q <- "y"
  expect_error(harnessr:::check_reference(ref), class = "hr_bad_reference")

  p <- earlier(hr_propose("n", hr_contrast("n", "r", margin = 0.1), change = list(needs = package_version("1.0")),
                          hypothesis = "As good.", max_usd = 5))
  runs <- data.frame(arm = rep(c("n", "r"), 40), task = rep(paste0("h", 1:40), each = 2), correct = TRUE,
                     spent_usd = 0.01)
  g <- hr_gate(p, runs)
  expect_identical(g$proposal_hash, p$hash)

  run <- function(arm, task, seed, run_dir) list(score = 1, spent_usd = 0)
  arms <- function(v = "1.0") {
    list(m = hr_arm("m", function(item, ctx) 1, params = list(v = package_version(v))),
         k = list(v = package_version(v)))
  }
  tasks <- list(t = list(id = "t", v = package_version("1.0")))
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE))
  first <- hr_experiment(arms(), tasks, run, dir, seeds = 1L)
  # As the earlier version would have recorded it.
  now <- unlist(jsonlite::fromJSON(file.path(dir, "experiment.json"), simplifyVector = FALSE)[c("arms", "task_hashes")])
  for (f in file.path(dir, c("experiment.json", "results.jsonl"))) {
    text <- readLines(f)
    for (h in now) text <- gsub(h, harnessr:::hash_earlier(h)[1], text, fixed = TRUE)
    writeLines(text, f)
  }
  ran <- 0
  count <- function(arm, task, seed, run_dir) {
    ran <<- ran + 1
    run()
  }
  again <- hr_experiment(arms(), tasks, count, dir, seeds = 1:2, changed = "allow")
  # Only the new seed ran, and each arm has one hash on record.
  expect_identical(ran, 2)
  expect_identical(lengths(lapply(split(again$arm_hash, again$arm), unique)), c(k = 1L, m = 1L))
  changed <- arms()
  changed$k$v <- list("1.0")
  expect_error(hr_experiment(changed, tasks, run, dir, seeds = 1L, changed = "allow"), class = "hr_experiment_changed")
})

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

test_that("contrasts are refused after scoring, also when an earlier version made the reference's hash", {
  make <- function(id, value) {
    hr_reference(I(stats::setNames(lapply(1:12, function(i) list(q = paste(id, i), v = value)), paste0("q", 1:12))),
                 labels = rep("yes", 12), cluster = paste0("d", 1:12), split = "test")
  }
  design <- hr_mdd(12, n_clusters = 12, icc = 0.2, p_disc = 0.2)
  register <- function(ref) hr_register_contrasts(ref, hr_contrast("a", "b", margin = 0.9), design)
  score <- function(ref) {
    arms <- list(hr_arm("a", function(item, ctx) "yes"), hr_arm("b", function(item, ctx) "no"))
    suppressWarnings(hr_benchmark(arms, ref, runs = 1L, client = hr_mock_client()))
  }
  reopen <- function(ref) {
    f <- tempfile(fileext = ".rds")
    on.exit(unlink(f, expand = FALSE))
    saveRDS(ref, f)
    readRDS(f)
  }
  values <- list(package_version("1.0"), as_int64("1234567890123456789"))
  for (i in 1:2) {
    value <- values[[i]]
    # The saved reference is scored, and the one rebuilt from its arguments refused.
    saved <- reopen(hashed_earlier(make(paste("saved", i), value), form = i))
    built <- make(paste("saved", i), value)
    expect_false(identical(saved$hash, built$hash))
    expect_s3_class(register(built), "hr_contrast_registration")
    score(saved)
    expect_error(register(built), class = "hr_registration_after_scoring")
    # And the other way round.
    saved <- reopen(hashed_earlier(make(paste("built", i), value), form = i))
    built <- make(paste("built", i), value)
    score(built)
    expect_error(register(saved), class = "hr_registration_after_scoring")
  }
  # Another reference, which the earlier version gave the same hash, was not scored.
  expect_s3_class(register(make("saved 1", package_version("2.0"))), "hr_contrast_registration")
})

test_that("a rerun arm added to an experiment an earlier version began has the hash of the arm it repeats", {
  run <- function(arm, task, seed, run_dir) list(score = as.numeric(seed %% 2L), spent_usd = 0)
  tasks <- stats::setNames(lapply(1:4, function(i) list(id = i)), paste0("t", 1:4))
  values <- list(package_version("1.0"), as_int64("5"))
  for (i in 1:2) {
    dir <- tempfile("exp-")
    m <- list(k = values[[i]])
    hashed_earlier(hr_experiment(list(m = m), tasks, run, dir, seeds = 1:2), form = i)
    recorded <- unique(hr_experiment_read(dir)$arm_hash)
    expect_false(identical(recorded, harnessr:::exp_arm_hash(m)))
    arms <- list(m = m, again = m, other = list(k = package_version("2.0")))
    x <- hr_experiment(arms, tasks, run, dir, seeds = 1:2, reruns = "again", changed = "allow")
    hashes <- vapply(split(x$arm_hash, x$arm), unique, "")
    expect_identical(unname(hashes[c("m", "again")]), rep(recorded, 2L))
    # One that differs keeps a hash of its own, though the earlier version gave them one.
    expect_identical(hashes[["other"]], harnessr:::exp_arm_hash(arms$other))
    expect_no_warning(hr_experiment_report(x, "m", rerun = "again"), class = "hr_rerun_differs")
    # A restart runs nothing again.
    stopper <- function(arm, task, seed, run_dir) stop("ran again")
    y <- hr_experiment(arms, tasks, stopper, dir, seeds = 1:2, reruns = "again", changed = "allow")
    expect_identical(nrow(y), nrow(x))
    unlink(dir, recursive = TRUE, expand = FALSE)
  }
})

test_that("labels judged under the hash an earlier version gave a judge configuration are validated", {
  make <- function(v) {
    schema <- list(type = "object", properties = list(verdict = list(type = "string", enum = list("yes", "no"))),
                   version = package_version(v))
    hr_judge_config("mock-model", "Is it right?", mode = "grade", schema = schema)
  }
  labels <- data.frame(judge = rep(c("yes", "no"), 60), human = rep(c("yes", "no"), 60),
                       config_hash = hashed_earlier(make("1.0"))$hash)
  expect_false(identical(labels$config_hash[1], make("1.0")$hash))
  expect_s3_class(hr_judge_validate(make("1.0"), labels, B = 100), "hr_judge_validation")
  labels$config_hash[1] <- hr_hash("another")
  expect_error(hr_judge_validate(make("1.0"), labels, B = 100), class = "hr_judge_config_mismatch")
})

# As in a new session: what this one has worked out of earlier hashes is gone.
forget_hashes <- function() {
  was <- harnessr:::.hash_state$was
  rm(list = ls(was, all.names = TRUE), envir = was)
}

# The object as a file gives it back, in a new session.
from_file <- function(x) {
  f <- tempfile(fileext = ".rds")
  on.exit(unlink(f, expand = FALSE))
  saveRDS(x, f)
  forget_hashes()
  readRDS(f)
}

test_that("a judge validation and gr_hash() have one hash of a 64-bit integer with 'bit64' loaded or not", {
  # What 'bit64' adds when it is loaded, found from the workspace.
  with_bit64 <- function(expr) {
    assign("as.character.integer64", function(x, ...) as.character(harnessr:::int64_text(x)), envir = globalenv())
    on.exit(rm("as.character.integer64", envir = globalenv()))
    force(expr)
  }
  schema <- list(type = "object", properties = list(verdict = list(type = "string", enum = list("yes", "no"),
                                                                   maxLength = as_int64("300"))))
  make <- function() hr_judge_config("mock-model", "Is it right?", mode = "grade", schema = schema)
  labels <- data.frame(judge = rep(c("yes", "no"), 60), human = rep(c("yes", "no"), 60))
  cfg <- make()
  v <- hr_judge_validate(cfg, labels, B = 100)
  expect_true(hr_judge_valid(v, cfg))
  expect_true(with_bit64(hr_judge_valid(v, cfg)))
  # One made by an earlier version, in a session with 'bit64' and in one without.
  for (form in 1:2) {
    old <- hashed_earlier(hr_judge_validate(make(), labels, B = 100), form = form)
    expect_identical(identical(harnessr:::validation_hash(old), old$hash), form == 1L)
    old <- from_file(old)
    expect_true(hr_judge_valid(old, cfg), info = form)
    expect_true(with_bit64(hr_judge_valid(old, cfg)), info = form)
    old$n <- old$n + 1L
    expect_false(hr_judge_valid(old, cfg), info = form)
  }
  gr <- harnessr:::gr_hash
  big <- as_int64(c("1234567890123456789", "1234567890123456788"))
  x <- list(seed = as_int64("300"))
  expect_identical(with_bit64(gr(x)), gr(x))
  expect_identical(with_bit64(hr_hash(x, exact = FALSE)), hr_hash(x, exact = FALSE))
  expect_false(identical(gr(as_int64("1234567890123456789")), gr(as_int64("1234567890123456788"))))
  # The key a session with 'bit64' loaded always made.
  expect_identical(gr(x), digest::digest("=<list:1>\u0001/seed=integer64:300", algo = "xxhash64"))
})

test_that("a benchmark is reported in a new session against contrasts an earlier version registered", {
  design <- hr_mdd(12, n_clusters = 12, icc = 0.2, p_disc = 0.2)
  register <- function(ref) hr_register_contrasts(ref, hr_contrast("a", "b", margin = 0.9), design)
  score <- function(ref) {
    arms <- list(hr_arm("a", function(item, ctx) "yes"), hr_arm("b", function(item, ctx) "no"))
    suppressWarnings(hr_benchmark(arms, ref, runs = 1L, client = hr_mock_client()))
  }
  report <- function(bench, reg) suppressWarnings(hr_report(bench, registration = reg, B = 200))
  deep <- 1
  for (i in 1:40) deep <- list(deep)
  values <- list(package_version("1.0"), as_int64("1234567890123456789"), deep)
  for (i in seq_along(values)) {
    make <- function(id = i, v = values[[i]]) {
      hr_reference(I(stats::setNames(lapply(1:12, function(k) list(q = paste("report", id, k), v = v)),
                                     paste0("q", 1:12))),
                   labels = rep("yes", 12), cluster = paste0("d", 1:12), split = "test")
    }
    form <- if (i == 2L) 2L else 1L
    old_ref <- from_file(hashed_earlier(make(), form))
    old_reg <- from_file(hashed_earlier(register(make()), form))
    new_reg <- from_file(register(make()))
    expect_false(identical(old_reg$reference_hash, new_reg$reference_hash))
    bench <- from_file(score(make()))
    expect_s3_class(report(bench, old_reg), "hr_bench_report")
    # And the saved reference scored, with contrasts registered on the one built again.
    bench_old <- from_file(score(old_ref))
    expect_identical(attr(bench_old, "reference_hash"), old_ref$hash)
    expect_s3_class(report(bench_old, new_reg), "hr_bench_report")
    other <- from_file(hashed_earlier(register(make(paste(i, "other"))), form))
    expect_error(report(bench, other), class = "hr_registration_mismatch")
    # What says so is in the benchmark's file too, and not in a store that keeps no content.
    f <- tempfile(fileext = ".json")
    hr_bench_save(bench, f)
    forget_hashes()
    expect_s3_class(report(hr_bench_read(f), old_reg), "hr_bench_report")
    unlink(f, expand = FALSE)
    expect_null(attr(harnessr:::store_none_bench(bench), "hashes_before"))
  }
  plain <- score(hr_reference(I(stats::setNames(as.list(paste("plain", 1:12)), paste0("q", 1:12))),
                              labels = rep("yes", 12), cluster = paste0("d", 1:12), split = "test"))
  expect_null(attr(plain, "hashes_before"))
})

test_that("a benchmark refuses an arm and a reference that only an earlier version gave the hash of its own", {
  design <- hr_mdd(12, n_clusters = 12, icc = 0.2, p_disc = 0.2)
  work <- eval(quote(function(item, ctx) ctx$call("Is it?")$text), globalenv())
  client <- function() hr_mock_client(function(messages, params) "yes")
  deep <- function(x) {
    for (i in 1:40) x <- list(x)
    x
  }
  pairs <- list(version = list(package_version("1.0"), package_version("2.0")), deep = list(deep(1), deep(2)),
                id = list(as_int64("1234567890123456789"), as_int64("1234567890123456788")),
                # The bits of the one read as the other: an earlier hash of it is the other's own.
                missing = list(as_int64("0"), as_int64(NA)), filled = list(as_int64(NA), as_int64("0")),
                bits = list(as_int64("1"), as_int64("4607182418800017408")))
  for (what in names(pairs)) {
    arm <- function(i, name = "a") hr_arm(name, work, params = list(v = pairs[[what]][[i]]))
    ref <- function(i) {
      hr_reference(I(stats::setNames(lapply(1:12, function(k) list(q = paste("pair", what, k), v = pairs[[what]][[i]])),
                                     paste0("q", 1:12))),
                   labels = rep("yes", 12), cluster = paste0("d", 1:12), split = "test")
    }
    register <- function(i) hr_register_contrasts(ref(i), hr_contrast("a", "b", margin = 0.9), design)
    bench <- function(ref) {
      suppressWarnings(hr_benchmark(list(arm(1), arm(1, "b")), ref, runs = 5L, scorer = hr_scorer_exact(),
                                    client = client()))
    }
    drift <- function(frozen, arm, ref) {
      suppressWarnings(hr_drift_check(frozen, arm, runs = 2, reference = ref, scorer = hr_scorer_exact(),
                                      client = client(), B = 100))
    }
    report <- function(bench, reg) suppressWarnings(hr_report(bench, registration = reg, B = 200))
    # The two have a hash each, and an earlier version gave them one.
    expect_false(identical(arm(1)$hash, arm(2)$hash), info = what)
    shared <- what %in% c("version", "deep", "id")
    expect_identical(any(harnessr:::hash_earlier(arm(1)$hash) %in% harnessr:::hash_earlier(arm(2)$hash)), shared,
                     info = what)
    regs <- list(register(1), register(2))
    old_ref <- if (shared) hashed_earlier(ref(1), form = if (what == "id") 2L else 1L)
    # The reference made now, and one an earlier version saved.
    for (scored in c(list(ref(1)), if (shared) list(old_ref))) {
      frozen <- bench(scored)
      for (b in list(frozen, from_file(frozen))) {
        expect_s3_class(drift(b, arm(1), ref(1)), "hr_drift_check")
        expect_error(drift(b, arm(2), ref(1)), "not the arm", class = "hr_drift_mismatch", info = what)
        expect_error(drift(b, arm(1), ref(2)), "not the reference", class = "hr_drift_mismatch", info = what)
        expect_s3_class(report(b, regs[[1]]), "hr_bench_report")
        expect_error(report(b, regs[[2]]), class = "hr_registration_mismatch", info = what)
      }
    }
  }
})

test_that("an earlier hash of a value is never the hash another value has now", {
  # A list whose class gives its elements in capitals.
  registerS3method("[[", "hr_test_capitals", function(x, i) toupper(unclass(x)[[i]]), envir = globalenv())
  capitals <- function(x) structure(list(x), class = "hr_test_capitals")
  pairs <- list(list(as_int64("0"), as_int64(NA)), list(as_int64("1"), as_int64("4607182418800017408")),
                # An id whose bits are those of a missing number.
                list(as_int64(NA), as_int64("9218868437227407266")),
                list(as_int64(c("0", "0")), as_int64(c(NA, "0"))), list(capitals("A"), capitals("a")))
  run <- function(arm, task, seed, run_dir) list(score = 1, spent_usd = 0)
  for (p in c(pairs, lapply(pairs, rev))) {
    h <- vapply(p, function(v) hr_hash(list(v = v)), "")
    expect_false(h[1] == h[2])
    expect_false(harnessr:::hash_same(h[1], h[2]))
    for (part in c("arm", "task")) {
      dir <- tempfile("exp-")
      go <- function(v) {
        hr_experiment(list(m = list(k = if (part == "arm") v else 1)),
                      list(t = list(id = "t", n = if (part == "task") v else 1)), run, dir, seeds = 1L)
      }
      go(p[[1]])
      expect_identical(nrow(go(p[[1]])), 1L)
      expect_error(go(p[[2]]), class = "hr_experiment_changed", info = part)
      unlink(dir, recursive = TRUE, expand = FALSE)
    }
  }
  # Beside a value that only an earlier version wrote as it did, a missing one is still known.
  mixed <- list(ids = as_int64(c(NA, "5")), v = package_version("1.0"))
  now <- hr_hash(mixed)
  for (form in 1:2) expect_true(harnessr:::hash_same(now, hashed_earlier(hr_hash(mixed), form)))
  now <- hr_hash(mixed["ids"])
  expect_true(harnessr:::hash_same(now, hashed_earlier(hr_hash(mixed["ids"]), 2L)))
})

test_that("an arm read back in a new session is the one an earlier version ran", {
  work <- eval(quote(function(item, ctx) ctx$call("Is it?")$text), globalenv())
  client <- function() hr_mock_client(function(messages, params) "yes")
  plain <- function() hr_arm("a", work, params = list(v = package_version("1.0")))
  chain <- function() hr_chain(up = hr_step("up", work, params = list(v = package_version("1.0"))), name = "a")
  ref <- hr_reference(I(stats::setNames(lapply(1:12, function(k) list(q = k, v = package_version("1.0"))),
                                        paste0("q", 1:12))),
                      labels = rep("yes", 12), cluster = paste0("d", 1:12), split = "test")
  drift <- function(frozen, arm) {
    suppressWarnings(hr_drift_check(frozen, arm, runs = 2, reference = ref, scorer = hr_scorer_exact(),
                                    client = client(), B = 100))
  }
  bench <- function(arm) suppressWarnings(hr_benchmark(arm, ref, runs = 5L, scorer = hr_scorer_exact(),
                                                       client = client()))
  run <- function(arm, task, seed, run_dir) list(score = 1, spent_usd = 0)
  for (make in list(plain, chain)) {
    old_arm <- hashed_earlier(make())
    old_bench <- hashed_earlier(bench(old_arm))
    dir <- tempfile("exp-")
    hashed_earlier(hr_experiment(list(a = old_arm), list(t = list(id = "t")), run, dir, seeds = 1L))
    new_bench <- bench(make())
    arm <- from_file(make())
    expect_false(identical(arm$hash, old_arm$hash))
    expect_s3_class(drift(old_bench, arm), "hr_drift_check")
    forget_hashes()
    expect_s3_class(drift(new_bench, old_arm), "hr_drift_check")
    forget_hashes()
    x <- hr_experiment(list(a = arm), list(t = list(id = "t")), run, dir, seeds = 1L, changed = "allow")
    expect_identical(unique(x$arm_hash), old_arm$hash)
    unlink(dir, recursive = TRUE, expand = FALSE)
    changed <- hr_arm("a", work, params = list(v = "1.0"))
    forget_hashes()
    expect_error(drift(old_bench, changed), class = "hr_drift_mismatch")
  }
})

test_that("a rerun arm added without the arm it repeats is read as its rerun in another session", {
  run <- function(arm, task, seed, run_dir) list(score = as.numeric(seed %% 2L), spent_usd = 0)
  tasks <- stats::setNames(lapply(1:4, function(i) list(id = i)), paste0("t", 1:4))
  m <- list(k = package_version("1.0"))
  dir <- tempfile("exp-")
  on.exit(unlink(dir, recursive = TRUE, expand = FALSE))
  hashed_earlier(hr_experiment(list(m = m), tasks, run, dir, seeds = 1:2))
  hr_experiment(list(again = m), tasks, run, dir, seeds = 1:2, changed = "allow")
  hr_experiment(list(other = list(k = "1.0")), tasks, run, dir, seeds = 1:2, changed = "allow")
  forget_hashes()
  x <- hr_experiment_read(dir)
  expect_no_warning(hr_experiment_report(x, "m", rerun = "again"), class = "hr_rerun_differs")
  expect_warning(hr_experiment_report(x, "m", rerun = "other"), class = "hr_rerun_differs")
})

test_that("a validation is checked in a new session against labels with the hash an earlier version made", {
  make <- function() {
    hr_judge_config("mock-model", "Is it right?", mode = "grade", schema = list(
      type = "object", properties = list(verdict = list(type = "string", enum = list("yes", "no"))),
      version = package_version("1.0")))
  }
  labels <- data.frame(judge = rep(c("yes", "no"), 60), human = rep(c("yes", "no"), 60))
  v <- from_file(hr_judge_validate(make(), labels, B = 100))
  labels$config_hash <- hashed_earlier(make())$hash
  forget_hashes()
  expect_s3_class(hr_judge_validation_check(v, labels), "hr_judge_validation_check")
  labels$config_hash <- hr_hash("another")
  expect_error(hr_judge_validation_check(v, labels), class = "hr_judge_config_mismatch")
})
