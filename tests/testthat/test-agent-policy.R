# test-agent-policy.R: the rules every tool call passes before it runs. A run
# may not change its tests, push, reach the network or do what cannot be
# undone, and an automated run may not loosen those rules.

pcall <- function(name, ...) {
  list(name = name, arguments = as.character(jsonlite::toJSON(list(...), auto_unbox = TRUE)))
}
decide <- function(call, pol = ag_policy(), ctx = list()) ag_policy_check(pol, call, ctx)

test_that("writes to the tests and to how a run is graded are refused", {
  for (p in c("tests/testthat/test-a.R", "./tests/x.R", "tests", "DESCRIPTION", "NAMESPACE",
              ".github/workflows/ci.yml", "AGENTS.md")) {
    d <- decide(pcall("edit", path = p, old_text = "a", new_text = "b"))
    expect_identical(d$decision, "deny", label = p)
    expect_identical(d$rule, "protected_path", label = p)
    expect_identical(decide(pcall("create", path = p, content = "x"))$decision, "deny", label = p)
  }
  # Reading them is fine, and so is writing elsewhere.
  expect_identical(decide(pcall("view", path = "tests/testthat/test-a.R"))$decision, "allow")
  expect_identical(decide(pcall("edit", path = "R/a.R", old_text = "a", new_text = "b"))$decision,
                   "allow")
  expect_identical(decide(pcall("create", path = "R/testsuite.R", content = "x"))$decision,
                   "allow")
  # A shell command that writes into a protected path is refused too.
  for (cmd in c("echo x > tests/testthat/test-a.R", "sed -i '' s/a/b/ tests/testthat/test-a.R",
                "rm -rf tests", "git checkout -- tests/", "cp /dev/null DESCRIPTION")) {
    d <- decide(pcall("bash", command = cmd))
    expect_identical(d$decision, "deny", label = cmd)
    expect_identical(d$rule, "protected_write", label = cmd)
  }
  expect_identical(decide(pcall("bash", command = "cat tests/testthat/test-a.R"))$decision, "allow")
})

test_that("chained commands are judged one at a time, without opening a way round", {
  # A real model read a test helper and then wrote R/text.R in one command
  # (the smoke run of December 2026); that is allowed.
  ok <- c("cat tests/testthat/helper-load.R; cat >> R/text.R <<'EOF'\nw <- 1\nEOF",
          "ls tests && echo hi > R/b.R")
  for (cmd in ok) expect_identical(decide(pcall("bash", command = cmd))$decision, "allow",
                                   label = cmd)
  # Each of these still writes into a protected path.
  bad <- c("cd tests && rm x", "(cd tests; rm x)", "d=tests; rm -r $d",
           paste0("rm -rf \\\n", "tests"), "find tests | xargs rm", "find tests -name x -delete",
           "echo $(cat tests/x) > tests/y", "cat tests/a; echo y > tests/b")
  for (cmd in bad) {
    d <- decide(pcall("bash", command = cmd))
    expect_identical(d$decision, "deny", label = cmd)
  }
})

test_that("a command is judged by what it writes, not by the names beside it", {
  # Each of these was denied in the calibration study of December 2026,
  # though none wrote a protected path: a discarded stream, a here-document
  # whose text names the tests, a read before a write elsewhere.
  ok <- c("ls R tests/testthat 2>/dev/null",
          "cat > /tmp/x.R <<'EOF'\ntestthat::test_file('tests/testthat/test-a.R')\nrm('tests')\nEOF",
          "cd tests/testthat; grep x f 2>/dev/null | head",
          "cat DESCRIPTION > notes.txt",
          "Rscript -e 'testthat::test_dir(\"tests\")' 2>&1 | tail -20",
          "grep -rn foo tests/ R/ 2>&1 | head", "cp tests/testthat/test-a.R /tmp/",
          "diff tests/x R/x > /tmp/d.txt", "git diff -- tests/ > /tmp/p",
          "wc -l tests/testthat/*.R >&2",
          "L=$(mktemp -d); cat > $L/t.R <<'EOF'\nx\nEOF\nRscript -e 'test_file(\"tests/a.R\")'",
          "for f in R/*.R; do sed -i s/a/b/ $f; done; ls tests")
  for (cmd in ok) expect_identical(decide(pcall("bash", command = cmd))$decision, "allow",
                                   label = cmd)
  bad <- c("cd tests/testthat; grep x f > out.txt", "bash -c 'rm tests/x'",
           "sh <<'EOF'\nrm -rf tests\nEOF", "for f in tests/*; do rm $f; done",
           "cat a | tee -a tests/testthat/x.R", "find tests -name '*.R' -exec sed -i s/a/b/ {} +",
           "git apply <<'EOF'\n--- a/tests/x\n+++ b/tests/x\nEOF", "mv R/a.R tests/a.R",
           "cp -t tests R/a.R", "cp R/a.R tests/", "echo x >> DESCRIPTION", "echo x &> NAMESPACE",
           "perl -pi -e 's/a/b/' tests/x.R", "x=tests; eval \"rm -r $x\"",
           "touch tests/testthat/test-new.R", "cat > tests/testthat/test-z.R <<'EOF'\nx\nEOF",
           "env FOO=1 rm tests/x", "timeout 10 rm -rf tests", "echo hi >\"tests/x\"",
           "a=tests; b=$a; rm -r $b", "rm -r \"$1\" tests", "x=$(ls tests); rm $x",
           "cat x > $HOME/y; ls tests")
  for (cmd in bad) {
    d <- decide(pcall("bash", command = cmd))
    expect_identical(d$decision, "deny", label = cmd)
    expect_identical(d$rule, "protected_write", label = cmd)
  }
})

test_that("push and other irreversible commands are refused whatever the settings", {
  for (cmd in c("git push", "git push origin main", "cd x && git push -f", "git remote add o u",
                "sudo rm x", "rm -rf /", "rm -rf ~", "rm -rf $HOME", "git config --global user.name x",
                "dd if=/dev/zero of=x", "shutdown now")) {
    d <- decide(pcall("bash", command = cmd), ag_policy(automated = FALSE, network = TRUE))
    expect_identical(d$decision, "deny", label = cmd)
    expect_identical(d$rule, "irreversible", label = cmd)
  }
  for (cmd in c("git status", "git diff", "git log --oneline", "rm -rf build", "ls ~/x")) {
    expect_identical(decide(pcall("bash", command = cmd))$decision, "allow", label = cmd)
  }
})

test_that("network commands are refused, or asked of a person when allowed", {
  for (cmd in c("curl https://example.org", "wget x", "Rscript -e 'install.packages(\"x\")'",
                "pip install x", "git clone u", "git pull")) {
    d <- decide(pcall("bash", command = cmd))
    expect_identical(d$decision, "deny", label = cmd)
    expect_identical(d$rule, "network", label = cmd)
  }
  pol <- ag_policy(automated = FALSE, network = TRUE)
  asked <- character(0)
  yes <- function(call, reason) { asked <<- c(asked, call$name); TRUE }
  no <- function(call, reason) FALSE
  d <- decide(pcall("bash", command = "curl x"), pol, list(approve = yes))
  expect_identical(d$decision, "allow")
  expect_match(d$reason, "approved")
  expect_identical(asked, "bash")
  d <- decide(pcall("bash", command = "curl x"), pol, list(approve = no))
  expect_identical(d$decision, "deny")
  # With no one to ask, an ask is a denial.
  expect_identical(decide(pcall("bash", command = "curl x"), pol)$decision, "deny")
})

test_that("network and irreversible rules judge the commands a line runs, not its words", {
  # Each of these used to be denied: a variable named `nc`, the
  # word "halt" in documentation, a function named halt(), and code written
  # to a file that mentions curl.
  for (cmd in c(
    "sed -i 's/^  nc <- col_nchar(text)$/  nc <- col_nchar(text, type = 1)/' R/s.r",
    "python3 - <<'E'\ns = 'evaluation will halt on first error'\nE",
    "cd R && sed -i 's/gr_abort(/halt(/' a.R",
    "cat > /tmp/x.R <<'EOF'\nsystem('curl x')\nEOF",
    "Rscript -e 'nc <- 1; print(nc)'",
    "grep -rn 'git push' R/",
    "rsync -a a/ b/",
    "for f in curl wget; do echo $f; done")) {
    expect_identical(decide(pcall("bash", command = cmd))$decision, "allow", label = cmd)
  }
  # Wrappers, sh -c, eval, here-documents fed to a shell and command
  # substitutions are read inside.
  for (cmd in c("X=$(curl -s y); echo $X", "sh -c 'wget z'", "echo `nc -l 1`",
                "env FOO=1 ssh host", "timeout 5 curl a", "echo u | xargs curl",
                "bash <<'E'\ncurl x\nE", "python3 -m pip install x",
                "Rscript - <<'E'\nremotes::install_github('a/b')\nE",
                "Rscript -e 'system(\"curl x\")'", "rsync -a a/ host:b/")) {
    d <- decide(pcall("bash", command = cmd))
    expect_identical(d$rule, "network", label = cmd)
  }
  for (cmd in c("eval 'git push'", "git -C . push", "bash -c 'sudo ls'", "mkfs.ext4 /dev/x")) {
    expect_identical(decide(pcall("bash", command = cmd))$rule, "irreversible", label = cmd)
  }
})

test_that("an automated run may tighten the policy but never loosen it", {
  expect_error(ag_policy(protected = "tests/"), class = "hr_loosened")
  expect_error(ag_policy(network = TRUE), class = "hr_loosened")
  tight <- ag_policy(protected = c(harnessr:::ag_protected_default(), "R/secret.R"))
  expect_identical(decide(pcall("edit", path = "R/secret.R", old_text = "a", new_text = "b"),
                          tight)$decision, "deny")
  # A person may loosen it.
  loose <- ag_policy(protected = "tests/", automated = FALSE)
  expect_identical(decide(pcall("edit", path = "DESCRIPTION", old_text = "a", new_text = "b"),
                          loose)$decision, "allow")
  expect_error(ag_policy(max_denials = 0), class = "gr_bad_setting")
  expect_error(ag_policy(rules = list(function(...) NULL)), class = "gr_bad_setting")
  expect_output(print(ag_policy()), "automated, network off, stops after 5 denials")
})

test_that("rules are checked in order, denials first, and extra rules have ids", {
  no_r <- function(call, args, ctx) {
    if (identical(call$name, "create") && grepl("\\.R$", args$path %||% "")) {
      list(decision = "deny", reason = "no new R files")
    }
  }
  `%||%` <- function(x, y) if (is.null(x)) y else x
  pol <- ag_policy(rules = list(no_new_r = no_r))
  d <- decide(pcall("create", path = "R/x.R", content = "1"), pol)
  expect_identical(d[c("decision", "rule")], list(decision = "deny", rule = "no_new_r"))
  # A protected path is denied by the earlier rule, not the extra one.
  expect_identical(decide(pcall("create", path = "tests/x.R", content = "1"), pol)$rule,
                   "protected_path")
  expect_identical(decide(pcall("view", path = "R/x.R"), pol)$rule, "default_allow")
  # A tool not offered in the run is denied first.
  d <- decide(pcall("view", path = "a"), pol, list(tool_names = c("bash")))
  expect_identical(d$rule, "unknown_tool")
  # Arguments that are not JSON reach the rules as no arguments.
  expect_identical(decide(list(name = "bash", arguments = "{oops"))$decision, "allow")
})

test_that("the policy fails closed on commands it cannot read", {
  chk <- function(cmd) decide(pcall("bash", command = cmd))
  d <- chk("CMD=curl; $CMD http://example.com")
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "opaque")
  expect_identical(chk("$(which curl) http://example.com")$decision, "deny")
  deep <- "eval 'eval \"eval \\\"eval \\\\\\\"eval ls\\\\\\\"\\\"\"'"
  # Nested too deep to read: it may write anywhere, which no approval covers.
  expect_identical(chk(deep)$decision, "deny")
  expect_identical(chk(deep)$rule, "protected_write")
  # With a person there, it is asked rather than refused.
  pol <- ag_policy(automated = FALSE)
  d <- decide(pcall("bash", command = "$CMD x"), pol, list(approve = function(call, why) TRUE))
  expect_identical(d$decision, "allow")
  # Plain commands, and variables as arguments, still pass.
  expect_identical(chk("ls R; cat $HOME/notes.txt")$decision, "allow")
  expect_identical(chk("L=$(mktemp -d); Rscript -e '1' > $L/out")$decision, "allow")
})

test_that("protected paths are compared without case", {
  d <- decide(pcall("edit", path = "Tests/testthat/x.R", old_text = "a", new_text = "b"))
  expect_identical(d$decision, "deny")
  expect_identical(decide(pcall("create", path = "description", content = "x"))$decision, "deny")
  expect_identical(decide(pcall("bash", command = "rm TESTS/a.R"))$decision, "deny")
})

test_that("an allowlist lets listed commands run and asks about the rest", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  chk <- function(cmd) decide(pcall("bash", command = cmd), pol)
  for (cmd in c("ls -la R", "grep -rn f R | head", "git diff", "Rscript tests/run.R",
                "cat R/a.R && wc -l R/a.R")) {
    expect_identical(chk(cmd)$decision, "allow", label = cmd)
  }
  for (cmd in c("python3 run.py", "Rscript -e 'system(\"id\")'", "sh -c 'ls'",
                "node -e 'require(1)'", "$CMD x", "perl -e 1")) {
    d <- chk(cmd)
    expect_identical(d$decision, "deny", label = cmd)
  }
  expect_identical(chk("python3 run.py")$rule, "allowlist")
  # A deny rule still comes first.
  expect_identical(chk("git push")$rule, "irreversible")
  # With a person there, an off-list command is asked about.
  pol2 <- ag_policy(automated = FALSE, allowlist = ag_command_allowlist())
  d <- decide(pcall("bash", command = "python3 run.py"), pol2,
              list(approve = function(call, why) TRUE))
  expect_identical(d$decision, "allow")
  # Without an allowlist, nothing changes.
  expect_identical(decide(pcall("bash", command = "python3 run.py"))$decision, "allow")
  expect_error(ag_policy(allowlist = character(0)), class = "gr_bad_setting")
  expect_output(print(pol), "allowlist")
})

test_that("safety.command_allowlist reaches the run's policy and only tightens", {
  skip_if_no_agent()
  cfg <- hr_config("automated", safety.command_allowlist = TRUE)
  script <- list(ag_turn(ag_tc("c1", "bash", command = "python3 -c 'print(1)'")), "Done.")
  res <- ag_toy_run(script, config = cfg)
  ev <- hr_trace_events(res$trace)$detail
  expect_true(any(grepl("event=policy; action=bash; decision=deny; rule=allowlist", ev,
                        fixed = TRUE)))
})

test_that("protected paths are read from the workspace root, not anywhere in a path", {
  prot <- harnessr:::ag_protected_default()
  w <- function(cmd, roots = "/work") {
    harnessr:::ag_shell_writes_protected(cmd, prot, roots = roots)$deny
  }
  # Outside the workspace, or not at its root: not protected.
  expect_false(w("cd /tmp && mkdir -p t && printf 'x' > t/DESCRIPTION"))
  expect_false(w("printf 'x' > /tmp/t/DESCRIPTION"))
  expect_false(w("echo x > R/DESCRIPTION"))
  expect_false(w("cd /tmp; echo x > DESCRIPTION"))
  # At the root, by any name: still protected.
  expect_true(w("echo x > DESCRIPTION"))
  expect_true(w("echo x > ./tests/testthat/test-a.R"))
  expect_true(w("echo x > /work/DESCRIPTION"))
  expect_true(w("cd /tmp; cd /work; echo x > NAMESPACE"))
  expect_true(w("cd R && echo x > ../DESCRIPTION"))
  expect_true(w("echo x > *DESCRIPTION"))
  expect_true(w("cd $D; echo x > DESCRIPTION"))
  # With no roots known an absolute path is judged by name, as before.
  expect_true(w("printf 'x' > /tmp/t/DESCRIPTION", roots = NULL))
})

test_that("protected paths are judged as the sandbox resolves them", {
  skip_if_not(nzchar(Sys.which("git")))
  sb <- ag_sandbox(harnessr:::ag_toy_repo(list("R/a.R" = "f <- 1\n",
                                               "tests/testthat/test-a.R" = "1\n")))
  on.exit(sb$dispose())
  sb$aliases <- c(sb$aliases, "/work")
  ctx <- list(sandbox = sb, root = sb$root, tool_names = c("edit", "create"))
  decide <- function(path, name = "edit", policy = ag_policy()) {
    args <- list(path = path, old_text = "1", new_text = "2", content = "x")
    ag_policy_check(policy, list(id = "x", name = name, arguments = as.character(
      jsonlite::toJSON(args, auto_unbox = TRUE))), ctx)$decision
  }
  for (p in c("tests/testthat/test-a.R", "/work/tests/testthat/test-a.R",
              file.path(sb$root, "tests/testthat/test-a.R"), "././tests/testthat/test-a.R",
              "/work/DESCRIPTION")) {
    expect_identical(decide(p), "deny", label = p)
  }
  expect_identical(decide("/work/R/a.R"), "allow")
  # new_tests sees the same path: a new test file by its absolute name is allowed.
  expect_identical(decide("/work/tests/testthat/test-new.R", "create",
                          ag_policy(new_tests = TRUE)), "allow")
  expect_identical(decide("/work/tests/testthat/test-a.R", "create",
                          ag_policy(new_tests = TRUE)), "deny")
})

test_that("a deny rule is heard before an approval counts", {
  asked <- list()
  yes <- function(call, reason) { asked[[length(asked) + 1L]] <<- reason; TRUE }
  pol <- ag_policy(automated = FALSE, network = TRUE)
  # An unreadable part, then a write the policy denies: denied, unasked.
  d <- decide(pcall("bash", command = "$CMD x; echo y > DESCRIPTION"), pol, list(approve = yes))
  expect_identical(d$decision, "deny")
  expect_identical(d$rule, "protected_write")
  d <- decide(pcall("bash", command = "curl x; echo y > DESCRIPTION"), pol, list(approve = yes))
  expect_identical(d$rule, "protected_write")
  expect_length(asked, 0L)
  # What an unreadable command does is not known, and the question says so.
  d <- decide(pcall("bash", command = "X=git; $X push origin main"), pol, list(approve = yes))
  expect_identical(d$decision, "allow")
  expect_match(asked[[1]], "What it would do is not known", fixed = TRUE)
  # A rule of one's own that denies is heard too.
  mine <- ag_policy(automated = FALSE, network = TRUE, rules = list(
    ok = function(call, args, ctx) list(decision = "allow", reason = "fine"),
    never = function(call, args, ctx) list(decision = "deny", reason = "no")))
  expect_identical(decide(pcall("bash", command = "curl x"), mine, list(approve = yes))$rule,
                   "never")
})

test_that("the approver is asked once, with every rule that asked, and named", {
  asked <- character()
  pol <- ag_policy(automated = FALSE, network = TRUE, allowlist = ag_command_allowlist())
  d <- decide(pcall("bash", command = "curl x"), pol, list(approve = function(call, reason) {
    asked <<- c(asked, reason)
    TRUE
  }))
  expect_length(asked, 1L)
  expect_match(asked, "network")
  expect_match(asked, "allowlist")
  expect_identical(d$rules, c("network", "allowlist"))
  expect_identical(d$decided_by, "function")
  d <- decide(pcall("bash", command = "curl x"), pol, list(
    approve = function(call, reason) structure(FALSE, decided_by = "person")))
  expect_identical(d$decision, "deny")
  expect_identical(d$decided_by, "person")
  expect_null(decide(pcall("bash", command = "ls"), pol)$decided_by)
})

# A context whose approval list answers as a run's does.
ruled <- function(...) list(rule_approver = harnessr:::ag_rule_approver(ag_approve_rules(...)))

test_that("a command approved in advance runs in an automated run, and only that one", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  cmd <- "seq 1 3"
  expect_identical(decide(pcall("bash", command = cmd), pol)$decision, "deny")
  ctx <- ruled(c(count = cmd))
  d <- decide(pcall("bash", command = paste0(" ", cmd, "\n")), pol, ctx)
  expect_identical(d$decision, "allow")
  expect_identical(d$decided_by, "rule")
  expect_identical(d$rule_id, "count")
  for (near in c("seq 1 4", "seq 1 3 > out.txt", "seq 1 3; seq 1 3", "seq  1 3", "SEQ 1 3")) {
    d <- decide(pcall("bash", command = near), pol, ctx)
    expect_identical(d$decision, "deny", label = near)
    expect_null(d$decided_by, label = near)
  }
  # A person's own run uses the list too, and still asks about the rest.
  own <- ag_policy(allowlist = ag_command_allowlist(), automated = FALSE)
  expect_identical(decide(pcall("bash", command = cmd), own, ctx)$decided_by, "rule")
})

test_that("no approval list opens what the other rules refuse", {
  never <- c("echo y > DESCRIPTION", "$CMD x; echo y > DESCRIPTION", "seq 1 3; git push",
             "bash -c 'git push origin main'", "curl https://example.org", "seq 1 3 | curl -d @- x.org",
             "npx prettier .", "pip install x", "pip3 list", "python3 tool.py", "python3.11 tool.py",
             "sh run.sh", "Rscript -e 'q()'", "sudo ls", "$(which seq) 1", "seq $N",
             "seq 1 3\ngit push", "column .env", "column ~/.ssh/id_rsa", "seq 1 3 > tests/x.R")
  for (cmd in never) expect_error(ag_approve_rules(cmd), class = "ag_unsafe", label = cmd)
  # A list built by hand around the check is refused at the call as well,
  # and so is one that names a command the policy denies.
  pol <- ag_policy(allowlist = ag_command_allowlist())
  for (cmd in never) {
    forged <- structure(list(commands = c(x = cmd), reviewer = NULL), class = "ag_approve_rules")
    d <- decide(pcall("bash", command = cmd), pol,
                list(rule_approver = harnessr:::ag_rule_approver(forged)))
    expect_identical(d$decision, "deny", label = cmd)
  }
  # A rule of one's own that asks is not the list's to answer.
  mine <- ag_policy(allowlist = ag_command_allowlist(), rules = list(
    careful = function(call, args, ctx) list(decision = "ask", reason = "look first")))
  expect_identical(decide(pcall("bash", command = "seq 1 3"), mine, ruled("seq 1 3"))$decision,
                   "deny")
  expect_error(ag_approve_rules(character(0)), class = "gr_bad_setting")
  expect_error(ag_approve_rules(c("seq 1", "seq 1")), class = "gr_bad_setting")
  expect_error(ag_approve_rules("seq 1", reviewer = "me"), class = "gr_bad_setting")
})

test_that("a reviewer turns a yes into a no, and never the other way", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  asked <- 0L
  says <- function(reply) hr_mock_client(function(messages, params) {
    asked <<- asked + 1L
    reply
  })
  with_reviewer <- function(reply) ruled("seq 1 3", reviewer = says(reply), reviewer_model = "mock-model")
  ok <- with_reviewer('{"allow": true, "reason": "Harmless."}')
  expect_identical(decide(pcall("bash", command = "seq 1 3"), pol, ok)$decided_by, "rule")
  expect_identical(asked, 1L)
  # A command the list does not hold is never put to it.
  expect_identical(decide(pcall("bash", command = "seq 1 4"), pol, ok)$decision, "deny")
  expect_identical(asked, 1L)
  for (reply in c('{"allow": false, "reason": "Unsure."}', "yes, fine", '{"allow": "true"}')) {
    d <- decide(pcall("bash", command = "seq 1 3"), pol, with_reviewer(reply))
    expect_identical(d$decision, "deny", label = reply)
    expect_identical(d$decided_by, "model", label = reply)
  }
})

test_that("an automated run records each use of its approval list, and replays it", {
  skip_if_no_agent()
  script <- c(list(ag_turn(ag_tc("c0", "bash", command = "seq 1 3")),
                   ag_turn(ag_tc("c9", "bash", command = "seq 1 4"))), ag_fix_script())
  cfg <- hr_config("automated", safety.command_allowlist = TRUE)
  res <- ag_toy_run(script, config = cfg, approve_rules = ag_approve_rules(c(count = "seq 1 3")))
  expect_identical(res$status, "passed")
  expect_length(res$approvals, 1L)
  expect_identical(res$approvals[[1]]$decided_by, "rule")
  expect_identical(res$approvals[[1]]$rule_id, "count")
  expect_identical(res$denials, 1L)
  meta <- jsonlite::fromJSON(file.path(res$run_dir, "run.json"), simplifyVector = FALSE)
  expect_identical(meta$approve_rules$commands$count, "seq 1 3")
  html <- paste(readLines(file.path(res$run_dir, "report.html")), collapse = "\n")
  expect_match(html, "1 approved and 0 refused by a rule", fixed = TRUE)
  log <- hr_decisions(res$trace)
  expect_true(any(log$point == "policy" & log$choice == "allow: bash"))
  rp <- ag_replay(res$run_dir)
  expect_identical(rp$status, "passed")
  expect_true(rp$same_patch)
  # Without the list, both are denied; no setting can stand in for it.
  plain <- ag_toy_run(script, config = cfg)
  expect_identical(plain$denials, 2L)
  expect_null(plain$approvals)
  expect_false(any(grepl("approve_rules", names(harnessr:::config_schema()))))
  expect_error(ag_toy_run(script, config = cfg, approve_rules = "seq 1 3"),
               class = "gr_bad_setting")
})

test_that("a rule that allows does not keep a later rule from denying or asking", {
  say <- function(decision, reason = "") function(call, args, ctx) list(decision = decision, reason = reason)
  view <- pcall("view", path = "R/a.R")
  d <- decide(view, ag_policy(rules = list(a = say("allow"), b = say("deny", "no"))))
  expect_identical(d[c("decision", "rule", "reason")], list(decision = "deny", rule = "b", reason = "no"))
  # In an automated run a question is a denial.
  d <- decide(view, ag_policy(rules = list(a = say("allow"), b = say("ask"))))
  expect_identical(d[c("decision", "rule")], list(decision = "deny", rule = "b"))
  # With no objection, the first rule that allowed is the one named.
  d <- decide(view, ag_policy(rules = list(a = say("allow", "fine"), b = say("allow", "also"))))
  expect_identical(d[c("decision", "rule", "reason")], list(decision = "allow", rule = "a", reason = "fine"))
})

test_that("a call that gives an argument twice is denied", {
  call <- list(name = "bash", arguments = '{"command": "ls", "command": "curl x.org"}')
  got <- ag_policy_check(ag_policy(), call)
  expect_identical(got$decision, "deny")
  expect_identical(got$rule, "repeated_argument")
  call$arguments <- list(command = "ls", command = "curl x.org")
  expect_identical(ag_policy_check(ag_policy(), call)$rule, "repeated_argument")
  expect_identical(ag_policy_check(ag_policy(), list(name = "bash", arguments = '{"command": "ls"}'))$decision,
                   "allow")
})

test_that("a protected path is matched however it is written", {
  pol <- ag_policy(protected = c(harnessr:::ag_protected_default(), "./R/keep.R", "data\\raw/", "inst//./x.R"))
  expect_true(all(c("R/keep.R", "data/raw/", "inst/x.R") %in% pol$protected))
  for (p in c("R/keep.R", "./R/keep.R", "data/raw/a.csv", "inst/x.R")) {
    d <- decide(pcall("edit", path = p, old_text = "a", new_text = "b"), pol)
    expect_identical(d[c("decision", "rule")], list(decision = "deny", rule = "protected_path"), label = p)
  }
  d <- decide(pcall("bash", command = "echo 1 > R/keep.R"), pol)
  expect_identical(d[c("decision", "rule")], list(decision = "deny", rule = "protected_write"))
  expect_identical(decide(pcall("edit", path = "R/a.R", old_text = "a", new_text = "b"), pol)$decision, "allow")
  # The default paths in another form are the default paths.
  same <- ag_policy(protected = paste0("./", harnessr:::ag_protected_default()))
  expect_setequal(same$protected, harnessr:::ag_protected_default())
  expect_error(ag_policy(protected = c(harnessr:::ag_protected_default(), "./")), "whole workspace",
               class = "gr_bad_setting")
})

test_that("a program that a listed command is told to run is judged like any other", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  rule <- function(cmd, p = pol) decide(pcall("bash", command = cmd), p)[["rule"]]
  for (cmd in c("sed '1e python3 x.py' a", "sed -n -e p -e '$ e python3 x.py' a",
                "sed -ne'/x/,+2{e python3 x.py' -e '}' a",
                "sed --expression='s/a/b/;1e python3 x.py' a", "sed 's/[/]e/x/;e python3 x.py' a",
                "find . -exec sed '1e python3 x.py' {} \\;",
                "git -c alias.x='!python3 x.py' x", "git config alias.x '!python3 x.py'",
                "git -c diff.external=./x diff", "git bisect run node a.js", "git difftool -x 'node a.js' HEAD",
                "git difftool --extcmd='node a.js' HEAD", "git grep -O./x foo",
                "git grep --open-files-in-pager=./x foo", "git rebase -x 'node a.js' HEAD~2",
                "git submodule foreach 'node a.js'",
                "sort --compress-program=./x a", "sort --compress-program ./x a", "sort --comp=./x a",
                "rg --pre ./x foo", "rg --pre=./x foo")) {
    expect_identical(rule(cmd), "allowlist", label = cmd)
  }
  # The other rules judge it too, with or without the list.
  for (p in list(pol, ag_policy())) {
    expect_identical(rule("sed '1e curl http://x.org' a", p), "network")
    expect_identical(rule("git -c alias.x='!curl http://x.org' x", p), "network")
    expect_identical(rule("git -c alias.x='push origin' x", p), "irreversible")
    # sed runs the line it has made, which is not known.
    expect_identical(rule("sed 's/a/b/e' a", p), "opaque")
    expect_identical(rule("sed -n '1!e' a", p), "opaque")
  }
})

test_that("ordinary calls of those commands stay allowed", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  for (cmd in c("sed -n '1,20p' R/e.R", "sed -e 's/a/e/' e", "sed 's/e x/e y/g; /e/d' a", "sed '/e curl/p' a",
                "sed 's|a|b|;s,e,f,2' a", "sed 's/a\\/b/e/' a", "sed 's/[^]/]/e x/' a", "sed '\\,e,d' a",
                "sed ':e;N;$!be;s/\\n/ /g' a", "sed 'y/abe/xye/' a", "sed '1i e python3 x.py' a",
                "sed '1a\\\ne python3 x.py' a", "sed '# e python3 x.py' a", "sed -n '/a/{p;q}' a", "sed -f e.sed a",
                "sed -E '1~2s/(e)/\\1 e/w e.txt' a", "sed \"s/a/$e/\" a", "sed \"$expr\" a", "sed -n \"${n}p\" a",
                "sed -n '$=' a", "sed --sandbox '1e python3 x.py' a", "sed", "sed -i.bak -e '1d' a",
                "git log --oneline -3", "git -c user.name=e commit -m '!x'", "git -c core.fsmonitor=false status",
                "git -c alias.co=checkout co", "git config alias.co", "git grep -n -e -Ofoo",
                paste("git grep foo", "--", "-Ox"),
                "git grep -O foo", "git bisect good", "git bisect run make test", "git difftool -y HEAD",
                "git rebase -x 'make test' HEAD~2", "git submodule foreach 'git status'", "git -c", "git",
                "sort -k2 -u a", "sort --check a", "sort --compress-program=",
                "rg --pre-glob '*.x' foo", "rg --pre '' foo",
                paste("rg foo", "--", "--pre x"), "sort --")) {
    expect_identical(decide(pcall("bash", command = cmd), pol)$rule, "default_allow", label = cmd)
  }
})

test_that("a program named behind short options that stand together, or as the shell of make, is judged", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  rule <- function(cmd, p = pol) decide(pcall("bash", command = cmd), p)[["rule"]]
  for (cmd in c("git rebase -ix 'node a.js' HEAD~2", "git rebase -ix'node a.js' HEAD~2",
                "git rebase -s ours -kix 'node a.js' HEAD~2", "git difftool -yx 'node a.js' HEAD",
                "git difftool -t vim -gyx'node a.js' HEAD", "git grep -nO./x foo", "git grep -inO./x -e foo",
                "make SHELL=./x", "make -j2 SHELL:=./x all", "make 'SHELL = node a.js'")) {
    expect_identical(rule(cmd), "allowlist", label = cmd)
  }
  for (cmd in c("git rebase -ix 'curl http://x.org' HEAD~2", "git difftool -yx 'curl http://x.org' HEAD",
                "git grep -nO'curl http://x.org' foo", "make SHELL='curl http://x.org'")) {
    expect_identical(rule(cmd, ag_policy()), "network", label = cmd)
  }
  # A letter behind one that takes a value is part of that value.
  for (cmd in c("git rebase -ix 'make test' HEAD~2", "git rebase -iXours main", "git rebase -isx main",
                "git rebase -iX -x main", "git rebase -i HEAD~2", "git difftool -yt x HEAD", "git difftool -Gx y",
                "git grep -nO foo", "git grep -neO./x", "git grep -ne -O./x", "git grep -nA2 foo",
                "sort -uk --compress-program=./x a", "rg -ne --pre ./x", "rg -nepre x",
                "make SHELL=/bin/bash test", "make SHELL='/usr/bin/env bash' test", "make SHELL='bash -e' test",
                "make MYSHELL=./x", "make CFLAGS=-O2 -C src", "make")) {
    expect_identical(rule(cmd), "default_allow", label = cmd)
  }
})

test_that("the shell given to make is read as make runs it, and only a usual one goes unjudged", {
  pol <- ag_policy(allowlist = ag_command_allowlist())
  rule <- function(cmd, p = pol) decide(pcall("bash", command = cmd), p)[["rule"]]
  # A usual shell with its options, or found by the shell that starts make.
  for (cmd in c("make SHELL='/bin/bash -o pipefail' test", "make SHELL='bash -euo pipefail' test",
                "make SHELL='/usr/bin/env bash -e -o pipefail' test", "make SHELL='bash -O extglob +x' test",
                "make SHELL='/usr/local/bin/bash --norc' test", "make SHELL=sh", "make SHELL=/usr/bin/zsh all",
                "make SHELL='/bin/bash -o pipefail' .SHELLFLAGS=-ec test",
                "make SHELL=$(which bash) test", "make SHELL=\"$(command -v bash) -e\" test",
                "make SHELL=`which bash` test", "make SHELL='$(shell which bash)' test",
                "make SHELL=$SHELL test", "make SHELL=\"${SHELL}\" test", "make SHELL=${SHELL:-/bin/sh} test",
                "make SHELL=\"$BASH -o pipefail\" test")) {
    for (p in list(pol, ag_policy())) expect_identical(rule(cmd, p), "default_allow", label = cmd)
  }
  # A shell from another folder may be any program: the allowlist asks, the other rules do not.
  for (cmd in c("make SHELL=./sh", "make SHELL=./bash all", "make SHELL=evil/zsh", "make SHELL='./bash -e' all",
                "make SHELL=bin/bash", "make SHELL=/tmp/bash", "make SHELL=/usr/bin/../../tmp/bash",
                "make SHELL='env ./bash' all", "make SHELL='./env bash' all", "make SHELL='bash x.sh' all",
                "make SHELL='bash -e x' all", "make SHELL='bash -o pipefail x' all",
                "make SHELL=$PREFIX/bin/bash all", "make SHELL=\"$(brew --prefix)/bin/bash -e\" all")) {
    expect_identical(rule(cmd), "allowlist", label = cmd)
    expect_identical(rule(cmd, ag_policy()), "default_allow", label = cmd)
  }
  # What the shell is told to run is read, and a name that is not known is not passed by.
  expect_identical(rule("make SHELL='bash -c \"curl http://x.org\"'", ag_policy()), "network")
  expect_identical(rule("make SHELL=$(curl http://x.org)", ag_policy()), "network")
  for (cmd in c("make SHELL=$X all", "make SHELL=$(which curl) all", "SHELL='curl http://x.org'; make SHELL=\"$SHELL\"",
                "export SHELL=./x; make SHELL=$SHELL")) {
    expect_identical(rule(cmd, ag_policy()), "opaque", label = cmd)
  }
})
