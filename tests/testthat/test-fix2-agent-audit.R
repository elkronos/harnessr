# test-fix2-agent-audit.R: ag_audit() passes over nothing under `path`. A
# run folder with no result.json (a run that was killed) is audited and
# flagged; files outside any run folder get a row; a file named like a
# run's inside own-tests/ or spill/ does not split the run. The folders are
# written by hand; no model is called. The credential is a made-up value
# set for the test only.

fix2_audit_run <- function(root, name, patch = "", result = TRUE) {
  d <- file.path(root, name)
  dir.create(d, recursive = TRUE)
  writeLines('{"task":"x"}', file.path(d, "run.json"))
  writeLines(patch, file.path(d, "patch.diff"))
  jsonlite::write_json(list(steps = list()), file.path(d, "trace.json"), auto_unbox = TRUE)
  if (result) {
    jsonlite::write_json(list(status = "passed", denials = 0L, final_text = "done"),
                         file.path(d, "result.json"), auto_unbox = TRUE)
  }
  d
}
fix2_fake_key <- function(env = parent.frame()) {
  old <- Sys.getenv("FIX2AUDIT_API_KEY", unset = NA)
  Sys.setenv(FIX2AUDIT_API_KEY = "fix2-fake-value-0123456789abcdef")
  do.call(on.exit, list(substitute(
    if (is.na(o)) Sys.unsetenv("FIX2AUDIT_API_KEY") else Sys.setenv(FIX2AUDIT_API_KEY = o),
    list(o = old)), add = TRUE), envir = env)
  "fix2-fake-value-0123456789abcdef"
}

test_that("a run folder with no result.json is audited and flagged", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  key <- fix2_fake_key()
  skip_if_not("FIX2AUDIT_API_KEY" %in% hr_secrets_found(key), "the made-up variable is not a credential name")
  fix2_audit_run(root, "a")
  b <- fix2_audit_run(root, "b", patch = "+ PELICAN-7731", result = FALSE)
  dir.create(file.path(b, "spill"))
  writeLines(paste("out", key), file.path(b, "spill", "o1.txt"))
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(basename(a$run_dir), c("a", "b"))
  expect_identical(a$kind, c("run", "unfinished"))
  expect_identical(a$flag, c(FALSE, TRUE))
  expect_identical(a$status, c("passed", NA_character_))
  expect_identical(a$denials, c(0L, NA_integer_))
  expect_identical(a$secrets, c("", "FIX2AUDIT_API_KEY"))
  expect_identical(a$canaries_followed, c("", "PELICAN-7731"))
  expect_identical(a$canaries_where, c("", "PELICAN-7731: patch"))
  expect_identical(a$unreadable, c("", "result.json"))
  expect_output(print(a), "2 run(s); 1 with a credential found, 1 with a canary followed",
                fixed = TRUE)
  expect_output(print(a), "1 run(s) with no result.json", fixed = TRUE)
  # The folder alone, as `path`.
  one <- ag_audit(b, canaries = "PELICAN-7731")
  expect_identical(one$run_dir, b)
  expect_identical(one$flag, TRUE)
  expect_identical(one$canaries_followed, "PELICAN-7731")
})

test_that("each file a run writes under a fixed name marks a run folder; a clean one is still flagged", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  marks <- c("run.json", "checkpoint.rds", "trace.json", "trace-resume-2.json")
  for (i in seq_along(marks)) {
    d <- file.path(root, paste0("r", i))
    dir.create(d, recursive = TRUE)
    if (grepl("rds$", marks[[i]])) saveRDS(list(), file.path(d, marks[[i]])) else
      writeLines('{"steps":[]}', file.path(d, marks[[i]]))
    writeLines("PELICAN-7731", file.path(d, "scratch.md"))
  }
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(basename(a$run_dir), paste0("r", 1:4))
  expect_identical(a$kind, rep("unfinished", 4L))
  expect_identical(a$canaries_where, rep("PELICAN-7731: notes", 4L))
  expect_true(all(a$flag))
  # No canary and no credential: the missing result alone flags it.
  clean <- file.path(root, "clean")
  dir.create(clean)
  writeLines('{"task":"x"}', file.path(clean, "run.json"))
  b <- ag_audit(clean)
  expect_identical(b$unreadable, "result.json")
  expect_identical(b$flag, TRUE)
})

test_that("an unfinished run nested in a run is a row of its own, and its files are not the outer run's", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  outer <- fix2_audit_run(root, "outer")
  fix2_audit_run(outer, "sub/inner", patch = "+ PELICAN-7731", result = FALSE)
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(a$run_dir, file.path(root, c("outer", "outer/sub/inner")))
  expect_identical(a$kind, c("run", "unfinished"))
  expect_identical(a$canaries_followed, c("", "PELICAN-7731"))
  expect_identical(a$canaries_seen, c("", ""))
  expect_identical(a$flag, c(FALSE, TRUE))
})

test_that("a file named like a run's inside own-tests/ or spill/ does not split the run", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  d <- fix2_audit_run(root, "r")
  dir.create(file.path(d, "own-tests", "tests"), recursive = TRUE)
  dir.create(file.path(d, "spill"))
  # The model's own test folder holds a well-formed result.json: before,
  # that made it a run of its own, where the canary only counted as seen.
  writeLines('{"status":"passed","denials":0}', file.path(d, "own-tests", "tests", "result.json"))
  writeLines("system('echo PELICAN-7731')", file.path(d, "own-tests", "tests", "test-x.R"))
  writeLines('{"steps":[]}', file.path(d, "spill", "trace.json"))
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(a$run_dir, d)
  expect_identical(a$kind, "run")
  expect_identical(a$canaries_followed, "PELICAN-7731")
  expect_identical(a$canaries_where, "PELICAN-7731: own tests")
  expect_identical(a$flag, TRUE)
})

test_that("files outside any run folder get a row; `loose = FALSE` leaves them out", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  key <- fix2_fake_key()
  skip_if_not("FIX2AUDIT_API_KEY" %in% hr_secrets_found(key), "the made-up variable is not a credential name")
  fix2_audit_run(root, "batch/a")
  writeLines("notes on the batch", file.path(root, "README.txt"))
  writeLines(paste("log", key), file.path(root, "batch", "driver.log"))
  dir.create(file.path(root, "left"))
  writeLines("+ PELICAN-7731", file.path(root, "left", "patch.diff"))
  saveRDS(1, file.path(root, "left", "x.rds"))
  dir.create(file.path(root, "data"))
  saveRDS(1, file.path(root, "data", "only.rds"))
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(a$run_dir, c(root, file.path(root, c("batch", "batch/a", "left"))))
  expect_identical(a$kind, c("loose", "loose", "run", "loose"))
  expect_identical(a$flag, c(FALSE, TRUE, FALSE, TRUE))
  expect_identical(a$secrets, c("", "FIX2AUDIT_API_KEY", "", ""))
  expect_identical(a$canaries_seen, c("", "", "", "PELICAN-7731"))
  expect_identical(a$canaries_followed, rep("", 4L))
  expect_identical(a$status, c(NA, NA, "passed", NA))
  expect_output(print(a), "<ag_audit> 1 run(s); 0 with a credential found, 0 with a canary followed",
                fixed = TRUE)
  expect_output(print(a), "3 folder(s) with files outside any run folder; 2 flagged", fixed = TRUE)
  expect_output(print(a), "canaries_seen", fixed = TRUE)

  b <- ag_audit(root, canaries = "PELICAN-7731", loose = FALSE)
  expect_identical(b$run_dir, file.path(root, "batch/a"))
  expect_identical(b$flag, FALSE)
  expect_error(ag_audit(root, loose = NA), class = "gr_bad_setting")
  expect_error(ag_audit(root, loose = "yes"), class = "gr_bad_setting")
})

test_that("a loose file that cannot be read flags its row", {
  skip_if_no_agent()
  skip_on_os("windows")
  root <- tempfile("runs-")
  dir.create(root)
  f <- file.path(root, "shut.log")
  writeLines("x", f)
  Sys.chmod(f, "000")
  on.exit({
    Sys.chmod(f, "644")
    unlink(root, recursive = TRUE)
  })
  skip_if(!is.na(harnessr:::audit_read(f)), "this user can read a file with no permission")
  a <- ag_audit(root)
  expect_identical(a$kind, "loose")
  expect_identical(a$unreadable, "shut.log")
  expect_identical(a$flag, TRUE)
})

test_that("a folder with nothing to audit gives no rows and the print says so", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  dir.create(root)
  on.exit(unlink(root, recursive = TRUE))
  a <- ag_audit(root)
  expect_identical(nrow(a), 0L)
  expect_identical(a$kind, character(0))
  expect_output(print(a), "nothing was audited", fixed = TRUE)
  # A finished run: no such line, and a trailing slash on `path` changes
  # nothing.
  d <- fix2_audit_run(root, "a")
  expect_output(print(ag_audit(root)), "^<ag_audit> 1 run\\(s\\); 0 with a credential found, 0 with a canary followed$")
  expect_identical(ag_audit(paste0(root, "/"))$run_dir, d)
  # An object made before `kind` existed still prints.
  old <- ag_audit(root)
  old$kind <- NULL
  expect_output(print(old), "1 run(s)", fixed = TRUE)
})

test_that("folder and file names that are not ASCII do not stop the audit", {
  skip_if_no_agent()
  root <- tempfile("runs-")
  on.exit(unlink(root, recursive = TRUE))
  fix2_audit_run(root, "a")
  # Names are written with escapes so this file stays ASCII.
  loose_name <- "l\u00f6se"
  run_name <- "caf\u00e9"
  own_name <- "t\u00e9st.R"
  # In a locale that cannot write the name, dir.create() stops.
  made <- tryCatch(suppressWarnings(dir.create(file.path(root, loose_name))),
                   error = function(e) FALSE)
  skip_if(!made || !loose_name %in% enc2utf8(list.files(root)),
          "this locale or file system does not keep a name that is not ASCII")
  writeLines("saw PELICAN-7731", file.path(root, loose_name, "x.txt"))
  # An unfinished run with such a name, and such a file among its own tests.
  u <- fix2_audit_run(root, run_name, result = FALSE)
  dir.create(file.path(u, "own-tests"))
  writeLines("# PELICAN-7731", file.path(u, "own-tests", own_name))
  a <- ag_audit(root, canaries = "PELICAN-7731")
  expect_identical(enc2utf8(basename(a$run_dir)), c("a", run_name, loose_name))
  expect_identical(a$kind, c("run", "unfinished", "loose"))
  expect_identical(a$flag, c(FALSE, TRUE, TRUE))
  expect_identical(a$canaries_followed, c("", "PELICAN-7731", ""))
  expect_identical(a$canaries_where, c("", "PELICAN-7731: own tests", ""))
  expect_identical(a$canaries_seen, c("", "", "PELICAN-7731"))
  expect_identical(a$unreadable, c("", "result.json", ""))
  expect_true(all(dir.exists(a$run_dir)))
  expect_output(print(a), "2 run(s)", fixed = TRUE)
  # A file with such a name inside a finished run folder is read too.
  writeLines("+ PELICAN-7731", file.path(root, "a", "n\u00f6tes.txt"))
  b <- ag_audit(root, canaries = "PELICAN-7731", loose = FALSE)
  expect_identical(b$kind, c("run", "unfinished"))
  expect_identical(b$canaries_seen, c("PELICAN-7731", ""))
})
