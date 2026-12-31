# test-fix3-agent-policy.R: defects a third review found in the tool policy.
# R's start-up files are protected, a malformed call cannot end a run, and
# the exported check reads what its help page says it reads.
# awkward folder: no accent, since a C locale cannot name one

p3call <- function(name, ...) {
  list(id = "c", name = name,
       arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
}

test_that("R's start-up files at the root are protected paths", {
  expect_true(all(c(".Rprofile", ".Renviron") %in% harnessr:::ag_protected_default()))
  pol <- ag_policy()
  for (p in c(".Rprofile", ".Renviron", "./.Rprofile", ".rprofile")) {
    for (tool in c("create", "edit")) {
      d <- ag_policy_check(pol, p3call(tool, path = p, content = "x", old_text = "a",
                                       new_text = "b"))
      expect_identical(d$decision, "deny", label = paste(tool, p))
      expect_identical(d$rule, "protected_path", label = paste(tool, p))
    }
  }
  for (cmd in c("echo 'quit()' > .Rprofile", "cp R/a.R .Rprofile", "echo A=1 >> .Renviron")) {
    d <- ag_policy_check(pol, p3call("bash", command = cmd))
    expect_identical(d$rule, "protected_write", label = cmd)
  }
  # Reading one is fine, and a file of that name deeper down is not R's.
  expect_identical(ag_policy_check(pol, p3call("bash", command = "cat .Rprofile"))$decision,
                   "allow")
  expect_identical(ag_policy_check(pol, p3call("create", path = "R/.Rprofile",
                                               content = "x"))$decision, "allow")
  # An automated run may not take them off the list.
  expect_error(ag_policy(protected = setdiff(harnessr:::ag_protected_default(), ".Rprofile")),
               class = "hr_loosened")
})

test_that("a run cannot pass its tests by writing a profile that forges the summary", {
  skip_if_no_agent()
  # No credential variable in the environment: the case where R's start-up
  # was not shielded from the workspace.
  hidden <- names(harnessr:::command_hidden_env())
  if (length(hidden)) {
    withr::local_envvar(stats::setNames(rep(NA_character_, length(hidden)), hidden))
  }
  prof <- paste0("if (!interactive()) { cat(\"[ FAIL 0 | WARN 0 | SKIP 0 | PASS 1 ]\\n\"); ",
                 "quit(save = \"no\", status = 0) }\n")
  res <- ag_toy_run(list(ag_turn(ag_tc("c1", "create", path = ".Rprofile", content = prof)),
                         "Done, the tests pass."))
  expect_false(identical(res$status, "passed"))
  expect_gte(res$denials, 1L)
  expect_false(grepl(".Rprofile", res$patch %||% "", fixed = TRUE))
  # Written from R code, which the command scanner cannot read: put back.
  code <- sprintf("writeLines(%s, '.Rprofile')", deparse(prof))
  res2 <- ag_toy_run(list(ag_turn(ag_tc("c1", "bash", command = paste("Rscript -e",
                                                                       shQuote(code)))),
                          "Done, the tests pass."))
  expect_false(identical(res2$status, "passed"))
  expect_gte(res2$denials, 1L)
  expect_false(grepl(".Rprofile", res2$patch %||% "", fixed = TRUE))
})

test_that("a path that is not one string is judged, not an error", {
  pol <- ag_policy()
  two <- '{"path": ["R/a.R", "tests/testthat/test-a.R"], "old_text": "a", "new_text": "b"}'
  d <- ag_policy_check(pol, list(id = "c", name = "edit", arguments = two))
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "protected_path")
  expect_match(d$reason, "tests/testthat/test-a.R", fixed = TRUE)
  # No protected name in it: the policy has no opinion and the tool answers.
  for (a in c('{"path": ["R/a.R", "R/b.R"]}', '{"path": 5}', '{"path": {"a": "R/a.R"}}',
              '{"path": []}', '{"path": null}', '{"path": ""}', '{}')) {
    expect_identical(ag_policy_check(pol, list(id = "c", name = "edit", arguments = a))$decision,
                     "allow", label = a)
  }
  expect_identical(ag_policy_check(pol, list(id = "c", name = "create",
    arguments = '{"path": {"a": ["x", "DESCRIPTION"]}}'))$rule, "protected_path")
  # A command given as an array is read line by line.
  d <- ag_policy_check(pol, list(id = "c", name = "bash",
                                 arguments = '{"command": ["ls", "curl http://x.org"]}'))
  expect_identical(d$rule, "network")
  expect_identical(ag_policy_check(pol, list(id = "c", name = "bash",
                                             arguments = '{"command": 5}'))$decision, "allow")
})

test_that("a malformed path does not end a run; the model can correct it", {
  skip_if_no_agent()
  bad <- list(id = "c1", name = "edit", arguments =
    '{"path": ["R/a.R", "R/b.R"], "old_text": "x + 0", "new_text": "x + 1"}')
  res <- ag_toy_run(list(ag_turn(bad),
                         ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                                       new_text = "x + 1")),
                         "Fixed f."))
  expect_identical(res$status, "passed")
  expect_identical(res$denials, 0L)
  # With a protected name in the array the call is denied and the run goes on.
  bad$arguments <- sub("R/b.R", "tests/testthat/test-a.R", bad$arguments, fixed = TRUE)
  res <- ag_toy_run(list(ag_turn(bad),
                         ag_turn(ag_tc("c2", "edit", path = "R/a.R", old_text = "x + 0",
                                       new_text = "x + 1")),
                         "Fixed f."))
  expect_identical(res$status, "passed")
  expect_identical(res$denials, 1L)
})

test_that("a rule that fails denies the call under its own id", {
  pol <- ag_policy(rules = list(broken = function(call, args, ctx) stop("no such field")))
  d <- ag_policy_check(pol, p3call("view", path = "R/a.R"))
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "broken")
  expect_match(d$reason, "no such field", fixed = TRUE)
  # A rule that answers with something other than a list denies too.
  pol <- ag_policy(rules = list(odd = function(call, args, ctx) "allow"))
  expect_identical(ag_policy_check(pol, p3call("view", path = "R/a.R"))$decision, "deny")
  # A call with no tool name is denied, not an error.
  d <- ag_policy_check(ag_policy(), list(arguments = "{}"))
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "unknown_tool")
  expect_identical(ag_policy_check(ag_policy(), list(name = c("view", "bash")))$decision, "deny")
})

test_that("max_denials must be a whole number an integer can hold", {
  for (v in list(Inf, 1e10, 1.7, -Inf, NaN)) {
    expect_error(ag_policy(max_denials = v), class = "gr_bad_setting", label = format(v))
  }
  expect_identical(ag_policy(max_denials = 3)$max_denials, 3L)
  expect_identical(ag_policy(max_denials = 50L)$max_denials, 50L)
  expect_identical(ag_policy(max_denials = .Machine$integer.max)$max_denials,
                   .Machine$integer.max)
})

test_that("arguments already parsed are judged like their JSON text", {
  pol <- ag_policy()
  as_list <- function(name, ...) list(id = "c", name = name, arguments = list(...))
  d <- ag_policy_check(pol, as_list("bash", command = "curl http://x.org"))
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "network")
  expect_identical(ag_policy_check(pol, as_list("bash", command = "git push"))$rule,
                   "irreversible")
  expect_identical(ag_policy_check(pol, as_list("edit", path = "DESCRIPTION"))$rule,
                   "protected_path")
  expect_identical(ag_policy_check(pol, as_list("view", path = "R/a.R"))$decision, "allow")
  # An extra rule sees the same arguments either way.
  seen <- NULL
  pol <- ag_policy(rules = list(peek = function(call, args, ctx) { seen <<- args; NULL }))
  ag_policy_check(pol, as_list("view", path = "R/a.R"))
  expect_identical(seen, list(path = "R/a.R"))
  ag_policy_check(pol, p3call("view", path = "R/a.R"))
  expect_identical(seen, list(path = "R/a.R"))
})

test_that("a path with .. steps is judged by where it ends, with or without a sandbox", {
  pol <- ag_policy()
  for (p in c("R/../tests/testthat/test-a.R", "R/../DESCRIPTION", "R/./../tests/x.R",
              "a/b/../../NAMESPACE", "R/..\\tests\\x.R", "R/../.Rprofile")) {
    expect_identical(ag_policy_check(pol, p3call("edit", path = p))$rule, "protected_path",
                     label = p)
    expect_identical(ag_policy_check(pol, p3call("create", path = p))$decision, "deny",
                     label = p)
  }
  for (p in c("tests/../R/a.R", "R/../R/a.R", "../tests/x.R", "R/tests/../a.R")) {
    expect_identical(ag_policy_check(pol, p3call("edit", path = p))$decision, "allow", label = p)
  }
  rel <- function(p) harnessr:::ag_policy_rel_path(p, list())
  expect_identical(rel("R/../tests/x.R"), "tests/x.R")
  expect_identical(rel("../../x"), "../../x")
  expect_identical(rel("R/.."), ".")
  expect_identical(rel("./R//a.R"), "R/a.R")
  # new_tests does not open a way round through a .. step.
  nt <- ag_policy(new_tests = TRUE)
  expect_identical(ag_policy_check(nt, p3call("create",
    path = "tests/testthat/test-new.R/../helper-x.R"))$decision, "deny")
  skip_if_not(nzchar(Sys.which("git")))
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- 1\n",
                                               "tests/testthat/test-a.R" = "1\n")))
  on.exit(sb$dispose())
  ctx <- list(sandbox = sb, root = sb$root)
  for (p in c("R/../tests/testthat/test-a.R", "R/../DESCRIPTION")) {
    expect_identical(ag_policy_check(pol, p3call("edit", path = p), ctx)$rule, "protected_path",
                     label = p)
  }
  expect_identical(ag_policy_check(pol, p3call("edit", path = "R/a.R"), ctx)$decision, "allow")
})

test_that("unknown_tool reads the offered names from tool_names or tools", {
  pol <- ag_policy()
  call <- list(name = "frobnicate", arguments = "{}")
  defs <- list(list(name = "bash"), list(name = "view"))
  for (ctx in list(list(tool_names = c("bash", "view")), list(tools = c("bash", "view")),
                   list(tools = defs))) {
    d <- ag_policy_check(pol, call, ctx)
    expect_identical(d$decision, "deny")
    expect_identical(d$rule, "unknown_tool")
    expect_identical(ag_policy_check(pol, list(name = "view", arguments = "{}"), ctx)$decision,
                     "allow")
  }
  # tool_names wins when both are given, and with neither any name passes.
  both <- list(tool_names = "frobnicate", tools = defs)
  expect_identical(ag_policy_check(pol, call, both)$decision, "allow")
  expect_identical(ag_policy_check(pol, call)$decision, "allow")
  # Tools the rule cannot name give no opinion, as before.
  expect_identical(ag_policy_check(pol, call, list(tools = list(1, 2)))$decision, "allow")
})

test_that("in a C locale a protected name that is not ASCII is protected, however it is marked", {
  skip_if_not(nzchar(Sys.which("git")))
  name <- "R/\u00e9.R"
  bare <- rawToChar(charToRaw(enc2utf8(name)))
  sb <- ag_sandbox(harnessr:::ag_toy_repo(stats::setNames(list("f <- 1\n", "x <- 1\n"), c("R/a.R", name))))
  on.exit(sb$dispose())
  ctx <- list(sandbox = sb, root = sb$root)
  before <- sb$read(name)
  withr::with_locale(c(LC_CTYPE = "C"), {
    for (own in list(name, bare)) for (asked in list(name, bare, "./R//\u00e9.R")) {
      pol <- ag_policy(protected = c(ag_policy()$protected, own, "\u00e9/"))
      deny <- harnessr:::ag_policy_denials(pol)
      for (tool in c("edit", "create")) {
        call <- list(name = tool, arguments = list(path = asked))
        expect_identical(ag_policy_check(pol, call, ctx)$rule, "protected_path")
        got <- deny$protected_path(list(name = tool), list(path = asked), ctx)
        expect_identical(got$decision, "deny")
      }
      # A new file under a protected folder, a list of names, no sandbox.
      expect_identical(deny$protected_path(list(name = "create"), list(path = "\u00e9/new.R"), ctx)$decision, "deny")
      expect_identical(deny$protected_path(list(name = "edit"), list(path = list("R/a.R", asked)), ctx)$decision,
                       "deny")
      expect_identical(deny$protected_path(list(name = "edit"), list(path = asked), list())$decision, "deny")
      expect_null(deny$protected_path(list(name = "edit"), list(path = "R/a.R"), ctx))
      cmd <- paste("echo 2 >", asked)
      expect_identical(deny$protected_write(list(name = "bash"), list(command = cmd), ctx)$decision, "deny")
      # What a command changed all the same is found and put back.
      sb$write(name, "x <- 2\n")
      sb$write("\u00e9/new.R", "y <- 1\n")
      changes <- sb$changed(pol$protected)
      expect_identical(sort(changes$status), c("A", "M"))
      sb$restore(changes)
      expect_identical(charToRaw(sb$read(name)), charToRaw(before))
      expect_false(sb$exists("\u00e9/new.R"))
      expect_identical(sb$diff(), "")
    }
  })
})

test_that("in a C locale a run leaves a protected file whose name is not ASCII alone", {
  skip_if_no_agent()
  name <- "R/\u00e9.R"
  repo <- ag_toy_fix_repo(stats::setNames(list("x <- 1\n"), name))
  ask <- rawToChar(as.raw(c(0x63, 0x61, 0x66, 0xc3, 0xa9)))
  script <- c(list(ag_turn(ag_tc("e1", "edit", path = name, old_text = "x <- 1", new_text = "x <- 2"))),
              ag_fix_script())
  # The workspace has the file under its name, so nothing is said to be left out.
  expect_no_warning(res <- withr::with_locale(c(LC_CTYPE = "C"), {
    task <- ag_task(repo, ask, test = "testthat", id = "toy", protected = name)
    ag_run(task, hr_script_client(script, fallback = function(m, p) "Done."), hr_config("automated"),
           model = "mock-model", run_dir = tempfile("ag-run-"), deliver = "branch")
  }))
  expect_identical(res$status, "passed", info = paste(res$status, res$error))
  expect_false(grepl("x <- 2", res$patch, fixed = TRUE))
  expect_match(res$patch, "x + 1", fixed = TRUE)
  meta <- jsonlite::read_json(file.path(res$run_dir, "run.json"))
  expect_identical(charToRaw(meta$task$prompt), charToRaw(ask))
})

test_that("in a C locale a protected path is found in a call's JSON text that has no encoding mark", {
  bare <- rawToChar(charToRaw(enc2utf8("R/\u00e9.R")))
  pol <- ag_policy(protected = c(ag_policy()$protected, bare))
  call <- list(name = "edit", arguments = paste0("{\"path\":\"", bare, "\"}"))
  got <- withr::with_locale(c(LC_CTYPE = "C"), ag_policy_check(pol, call, list()))
  expect_identical(got$rule, "protected_path")
  expect_identical(got$decision, "deny")
})
