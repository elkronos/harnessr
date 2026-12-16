# Writes and reads the harness makes itself stay inside the workspace, and a
# byte that is not UTF-8 does not lose a record or break a saved trace.

bad_text <- function() rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xe9, 0x20, 0x78)))

test_that("a capped tool output is not written through a link at the spill folder", {
  skip_on_os("windows")
  long <- paste(sprintf("line %d of the output", 1:4000), collapse = "\n")
  for (where in c(".harnessr", ".harnessr/spill")) {
    ws <- tempfile("ws-"); outside <- tempfile("outside-"); run <- tempfile("run-")
    dir.create(ws); dir.create(outside); dir.create(run)
    if (where == ".harnessr/spill") dir.create(file.path(ws, ".harnessr"))
    expect_true(file.symlink(outside, file.path(ws, where)))
    ctx <- list(sandbox = list(root = ws), spill_dir = file.path(run, "spill"), observation_cap = 50)
    obs <- ag_cap_observation(ag_observation(long), ctx)
    expect_true(obs$truncated)
    expect_length(list.files(outside, recursive = TRUE), 0L)
    expect_identical(normalizePath(dirname(obs$spill)), normalizePath(file.path(run, "spill")))
    expect_identical(paste(readLines(obs$spill, warn = FALSE), collapse = "\n"), long)
  }
  # A real folder is used as before.
  ws <- tempfile("ws-"); run <- tempfile("run-"); dir.create(ws); dir.create(run)
  ctx <- list(sandbox = list(root = ws), spill_dir = file.path(run, "spill"), observation_cap = 50)
  obs <- ag_cap_observation(ag_observation(long), ctx)
  expect_length(list.files(file.path(ws, ".harnessr", "spill")), 1L)
  expect_match(obs$text, ".harnessr/spill/observation-", fixed = TRUE)
})

test_that("hr_observation_cap() replaces a link planted at the spill file's name", {
  skip_on_os("windows")
  long <- paste(sprintf("line %d of the output", 1:4000), collapse = "\n")
  d0 <- tempfile("spill-")
  name <- basename(attr(hr_observation_cap(long, n = 50, dir = d0), "spill"))
  for (target_exists in c(FALSE, TRUE)) {
    d <- tempfile("spill-"); outside <- tempfile("outside-"); dir.create(d); dir.create(outside)
    target <- file.path(outside, "host.txt")
    if (target_exists) writeLines("host only", target)
    file.symlink(target, file.path(d, name))
    out <- hr_observation_cap(long, n = 50, dir = d)
    spill <- attr(out, "spill")
    expect_identical(Sys.readlink(spill), "")
    expect_identical(paste(readLines(spill, warn = FALSE), collapse = "\n"), long)
    if (target_exists) expect_identical(readLines(target), "host only")
    else expect_false(file.exists(target))
  }
})

test_that("search_docs does not read through a link, to a file or to a folder", {
  skip_on_os("windows")
  ws <- tempfile("ws-"); outside <- tempfile("outside-")
  dir.create(file.path(ws, "man"), recursive = TRUE); dir.create(file.path(outside, "notes"), recursive = TRUE)
  writeLines("zebra inside the workspace", file.path(ws, "README.md"))
  writeLines("zebra in a help page", file.path(ws, "man", "a.Rd"))
  writeLines("zebra HOSTONLY", file.path(outside, "p.conf"))
  writeLines("zebra HOSTDIR", file.path(outside, "notes", "t.txt"))
  file.symlink(file.path(outside, "p.conf"), file.path(ws, "leak.md"))
  file.symlink(file.path(outside, "notes"), file.path(ws, "linked"))
  file.symlink(ws, file.path(ws, "man", "loop"))
  expect_identical(doc_tool_files(ws), c("man/a.Rd", "README.md")[order(c("man/a.Rd", "README.md"))])
  res <- doc_tool_search(list(query = "zebra", k = 10), list(root = ws))
  expect_match(res$text, "README.md:1", fixed = TRUE)
  expect_match(res$text, "man/a.Rd:1", fixed = TRUE)
  expect_false(grepl("HOST|leak|linked|loop", res$text))
})

test_that("an experiment record with a byte that is not UTF-8 is kept and counted", {
  tasks <- list(t1 = list(a = 1), t2 = list(a = 2))
  arms <- list(plain = list(b = 0))
  calls <- 0
  runner <- function(arm, task, seed, run_dir) {
    calls <<- calls + 1
    list(correct = TRUE, spent_usd = 1, stop_reason = paste(bad_text(), "not found"))
  }
  dir <- tempfile("exp-")
  expect_no_warning(ex <- hr_experiment(arms, tasks, runner, dir, seeds = 1:2, max_usd = 4, run_usd = 1))
  expect_identical(nrow(ex), 4L)
  expect_identical(calls, 4)
  expect_true(all(validUTF8(readLines(file.path(dir, "results.jsonl"), warn = FALSE))))
  expect_true(all(grepl("not found", ex$stop_reason)))
  ex2 <- hr_experiment(arms, tasks, runner, dir, seeds = 1:2, max_usd = 4, run_usd = 1)
  expect_identical(calls, 4)
  expect_identical(nrow(ex2), 4L)
  # Valid text outside ASCII is written as it is.
  runner2 <- function(arm, task, seed, run_dir) list(correct = TRUE, spent_usd = 0, stop_reason = "café")
  ex3 <- hr_experiment(arms, tasks, runner2, tempfile("exp-"), seeds = 1L)
  expect_identical(unique(ex3$stop_reason), "café")
})

test_that("tool and command output with a byte that is not UTF-8 is made valid", {
  obs <- ag_observation(bad_text())
  expect_true(validUTF8(obs$text))
  expect_match(obs$text, "^caf.+ x$")
  expect_identical(ag_observation("café x")$text, "café x")
  expect_true(validUTF8(jsonlite::toJSON(list(text = obs$text), auto_unbox = TRUE)))
  f <- tempfile()
  writeBin(as.raw(c(0x63, 0x61, 0x66, 0xe9, 0x0a)), f)
  out <- command_read(f)
  expect_true(validUTF8(out))
  expect_match(out, "^caf")
})
