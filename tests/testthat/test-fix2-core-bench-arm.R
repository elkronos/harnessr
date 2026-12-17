# The arm hash must not depend on the session's collation order.

with_collate <- function(locale, code) {
  old <- Sys.getlocale("LC_COLLATE")
  on.exit(Sys.setlocale("LC_COLLATE", old), add = TRUE)
  got <- suppressWarnings(Sys.setlocale("LC_COLLATE", locale))
  if (!nzchar(got)) return(NULL)
  force(code)
}

# A locale that puts "alpha" before "K", where C puts "K" first.
mixed_locale <- function() {
  for (loc in c("en_US.UTF-8", "en_US.utf8", "en_GB.UTF-8", "English_United States.utf8")) {
    ok <- with_collate(loc, identical(sort(c("K", "alpha")), c("alpha", "K")))
    if (isTRUE(ok)) return(loc)
  }
  NULL
}

mixed_arm <- function() {
  local({
    K <- 3
    alpha <- 0.5
    hr_arm("a", function(item, ctx) paste(item, K, alpha))
  })
}

test_that("fp_sort() orders by bytes in every locale", {
  x <- c("alpha", "K", "beta", "Zeta", "_x", "a1")
  want <- c("K", "Zeta", "_x", "a1", "alpha", "beta")
  expect_identical(with_collate("C", fp_sort(x)), want)
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  expect_identical(with_collate(loc, fp_sort(x)), want)
  expect_identical(with_collate(loc, fp_sort(x, locale_order = TRUE)),
                   with_collate(loc, sort(x)))
  expect_identical(fp_sort(character()), character())
})

test_that("hr_arm() gives one hash under C and under a case-blind locale", {
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  h_c <- with_collate("C", mixed_arm()$hash)
  h_l <- with_collate(loc, mixed_arm()$hash)
  expect_identical(h_l, h_c)
  # The fingerprint lists the names in byte order in both.
  parts <- with_collate(loc, arm_parts(mixed_arm()))
  expect_identical(names(parts$run$env), c("K", "alpha"))
})

test_that("a helper's own globals are ordered the same in both locales", {
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  build <- function() {
    local({
      Prompt <- "p"
      model <- "m"
      helper <- function(x) paste(x, Prompt, model)
      Other <- function(x) helper(x)
      hr_arm("a", function(item, ctx) paste(helper(item), Other(item)))
    })
  }
  expect_identical(with_collate(loc, build()$hash), with_collate("C", build()$hash))
  expect_identical(with_collate(loc, arm_config(build())),
                   with_collate("C", arm_config(build())))
})

test_that("arm_hash_locale() is the earlier hash, and the same where order agrees", {
  # Under C the two orders agree, so the two hashes do.
  arm_c <- with_collate("C", mixed_arm())
  expect_identical(with_collate("C", arm_hash_locale(arm_c)), arm_c$hash)
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  old <- with_collate(loc, arm_hash_locale(mixed_arm()))
  expect_match(old, "^[0-9a-f]{64}$")
  expect_false(identical(old, arm_c$hash))
  same <- local({
    alpha <- 0.5
    beta <- 1
    hr_arm("a", function(item, ctx) paste(item, beta, alpha))
  })
  expect_identical(with_collate(loc, arm_hash_locale(same)), same$hash)
})

test_that("an experiment started under one locale resumes under the other", {
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  dir <- tempfile("exp")
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  tasks <- list(t1 = list(x = 1), t2 = list(x = 2))
  runner <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0)
  first <- with_collate(loc, hr_experiment(list(a = mixed_arm()), tasks, runner, dir, seeds = 1))
  again <- with_collate("C", hr_experiment(list(a = mixed_arm()), tasks, runner, dir, seeds = 1))
  expect_identical(unique(again$arm_hash), unique(first$arm_hash))
})

# A name that is not ASCII, as a C session holds it: its UTF-8 bytes with
# no encoding mark.
# The name is one no other test file uses: R keeps one symbol table for the
# session, and a name another file had already made a symbol of under a
# UTF-8 locale reads differently under C afterwards.
raw_name <- function() rawToChar(c(as.raw(c(0xc3, 0xa9)), charToRaw("Fx2q")))

# A whole C session: the character type too, which is what decides how
# enc2utf8() reads bytes with no encoding mark.
with_c <- function(code) {
  old <- Sys.getlocale("LC_CTYPE")
  on.exit(suppressWarnings(Sys.setlocale("LC_CTYPE", old)), add = TRUE)
  suppressWarnings(Sys.setlocale("LC_CTYPE", "C"))
  with_collate("C", code)
}

test_that("fp_sort() puts a name that is not ASCII after the letters under C", {
  x <- c("zz", raw_name(), "K", "alpha", "_x")
  want <- c("K", "_x", "alpha", "zz", raw_name())
  got <- with_c(fp_sort(x))
  expect_identical(lapply(got, charToRaw), lapply(want, charToRaw))
  # Under C the byte order is the order plain sort() gave.
  old <- with_c(fp_sort(x, locale_order = TRUE))
  expect_identical(lapply(got, charToRaw), lapply(old, charToRaw))
  # A name marked UTF-8 or latin1 lands in the same place.
  marked <- raw_name()
  Encoding(marked) <- "UTF-8"
  expect_identical(with_c(fp_sort(c("zz", marked, "K")))[1:2], c("K", "zz"))
  latin <- rawToChar(as.raw(0xe9))
  Encoding(latin) <- "latin1"
  expect_identical(with_c(fp_sort(c("zz", latin, "K")))[1:2], c("K", "zz"))
  loc <- mixed_locale()
  skip_if(is.null(loc), "no locale that collates letters case-blind")
  expect_identical(with_collate(loc, fp_sort(c("zz", marked, "K")))[1:2], c("K", "zz"))
})

test_that("an arm reading a name that is not ASCII keeps its hash under C", {
  got <- with_c({
    env <- new.env(parent = globalenv())
    assign("K", 3, envir = env)
    assign("alpha", 0.5, envir = env)
    assign("zz", 2, envir = env)
    assign(raw_name(), 1, envir = env)
    f <- function(item, ctx) NULL
    body(f) <- call("paste", quote(item), as.name(raw_name()), quote(K),
                    quote(alpha), quote(zz))
    environment(f) <- env
    arm <- hr_arm("a", f)
    list(hash = arm$hash, old = arm_hash_locale(arm),
         names = names(arm_parts(arm)$run$env))
  })
  # The order is the one C gave. The hash is not the earlier one: the name
  # in the code is now spelled without the locale ("<U+00E9>Fx2q").
  expect_false(identical(got$old, got$hash))
  expect_identical(lapply(got$names, charToRaw),
                   lapply(c("K", "alpha", "zz", raw_name()), charToRaw))
})
