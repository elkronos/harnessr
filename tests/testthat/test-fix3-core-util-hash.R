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

test_that("hr_hash() tells apart values that differ deep in a list", {
  nest <- function(x, n) {
    for (i in seq_len(n)) x <- list(x)
    x
  }
  differ(nest(1, 40), nest(2, 40))
  differ(nest(1, 40), nest(1, 41))
  differ(nest(1, 300), nest(2, 300))
  # A list class whose `[[` gives the class back.
  differ(package_version("1.2"), package_version("1.3"))
  expect_identical(hr_hash(package_version("1.2")), hr_hash(package_version("1.2")))
  differ(nest(list(1, a = 2), 900), nest(list(2, a = 1), 900))
  differ(nest(list(NULL, "x"), 40), nest(list("x", NULL), 40))
  expect_identical(hr_hash(nest(1, 40), exact = FALSE), hr_hash(nest(2, 40), exact = FALSE))
})

test_that("hr_hash() tells apart S4 objects and environments", {
  where <- new.env()
  methods::setClass("HrHashP", methods::representation(x = "numeric"), where = where)
  methods::setClass("HrHashN", contains = "numeric", methods::representation(u = "character"), where = where)
  on.exit(for (cl in c("HrHashP", "HrHashN")) methods::removeClass(cl, where = where))
  p <- function(x) methods::new(methods::getClass("HrHashP", where = where), x = x)
  n <- function(x, u) methods::new(methods::getClass("HrHashN", where = where), x, u = u)
  differ(p(1), p(2))
  expect_identical(hr_hash(p(1)), hr_hash(p(1)))
  differ(n(1, "a"), n(1, "b"))
  differ(n(1, "a"), n(2, "a"))
  a <- list2env(list(a = 1))
  b <- list2env(list(a = 2))
  differ(a, b)
  # By what they hold, so the same value has the same hash.
  expect_identical(hr_hash(a), hr_hash(list2env(list(a = 1))))
  differ(new.env(), a)
  differ(globalenv(), baseenv())
  # One that holds itself, or a function made in it, ends.
  ring <- function(v) {
    e <- list2env(list(a = v))
    e$self <- e
    e$f <- eval(quote(function() a), e)
    e
  }
  differ(ring(1), ring(2))
  expect_identical(hr_hash(ring(1)), hr_hash(ring(1)))
  # No code runs to read one.
  ran <- 0L
  b <- new.env()
  makeActiveBinding("now", function() ran <<- ran + 1L, b)
  expect_match(hr_hash(b), "^[0-9a-f]{64}$")
  expect_identical(ran, 0L)
  delayedAssign("late", stop("no value"), assign.env = b)
  expect_match(hr_hash(b), "^[0-9a-f]{64}$")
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

test_that("an arm or a task that holds an S4 object has one hash in every session and after it has run", {
  where <- new.env()
  methods::setClass("HrHashS", methods::representation(f = "function", ref = "environment", n = "numeric"),
                    where = where)
  on.exit(methods::removeClass("HrHashS", where = where))
  # Each call makes a function and an environment with another address, as
  # another session does.
  made <- function(n = 1, code = quote(function() p)) {
    ref <- list2env(list(n = 0))
    methods::new(methods::getClass("HrHashS", where = where), f = eval(code, list2env(list(p = 1))), ref = ref, n = n)
  }
  run <- eval(quote(function(item, client, trace, seed) 1), globalenv())
  holds <- function(o) eval(quote(function(item, client, trace, seed) o), list2env(list(o = o), parent = globalenv()))
  hashes <- list(
    params = function(o) hr_arm("a", run, params = list(o = o))$hash,
    closure = function(o) hr_arm("a", holds(o))$hash,
    task = function(o) harnessr:::exp_task_hash(list(id = "a", o = list(o))),
    other = function(o) harnessr:::exp_arm_hash(list(name = "a", o = list(o))))
  for (h in hashes) {
    o <- made()
    before <- h(o)
    expect_identical(h(made()), before)
    o@ref$n <- 1
    expect_identical(h(o), before)
    expect_false(identical(h(made(n = 2)), before))
    expect_false(identical(h(made(code = quote(function() p + 1))), before))
  }
  # An environment by itself in a plain list arm, too.
  e <- new.env()
  before <- hashes$other(e)
  e$n <- 1
  expect_identical(hashes$other(e), before)
  expect_identical(hashes$other(new.env()), before)
})

test_that("hr_hash() finds an environment it has read by its address, whatever its class", {
  one <- new.env()
  two <- structure(new.env(), class = "HrHashClassed")
  seen <- new.env()
  hash_seen <- harnessr:::hash_seen
  expect_identical(hash_seen(one, seen), NA_integer_)
  expect_identical(hash_seen(NULL, seen), NA_integer_)
  harnessr:::hash_see(one, seen)
  harnessr:::hash_see(two, seen)
  expect_identical(hash_seen(two, seen), 2L)
  expect_identical(hash_seen(one, seen), 1L)
  expect_identical(hash_seen(new.env(), seen), NA_integer_)
  # Which environment two places share is part of the value.
  differ(list(one, one), list(one, new.env()))
  shared <- function(e, f) list(e, f, eval(quote(function() 1), e))
  expect_identical(hr_hash(shared(one, two)), hr_hash(shared(new.env(), structure(new.env(), class = "HrHashClassed"))))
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
