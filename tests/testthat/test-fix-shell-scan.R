# test-fix-shell-scan.R: the reader of shell command lines in R/agent-shell.R
# (ag_shell_parse, ag_shell_commands, ag_shell_risks). Covers three gaps:
# a wrapper's option value read as the command, command substitutions in
# here-documents, here-strings, redirection targets and nested quotes, and
# commands handed to another program (find -exec, awk, a shell on a pipe).
# Also: parentheses inside quotes within a substitution, a substitution
# with no close, a shell inside a group that a pipe feeds, awk pipes, and
# env -S, in ag_shell_commands and in ag_shell_writes_protected.

fs_cmds <- function(x) harnessr:::ag_shell_commands(x)
fs_verbs <- function(x) vapply(fs_cmds(x), function(c) c$verb, "")
fs_risks <- function(x) harnessr:::ag_shell_risks(x)
fs_flagged <- function(x) {
  r <- fs_risks(x)
  !is.na(r$irreversible) || !is.na(r$network) || !is.na(r$opaque)
}

test_that("a wrapper's option value is not read as the command", {
  skip_if_no_agent()
  net <- c("nice -n 10 curl http://x", "timeout -s KILL 5 curl http://x",
           "xargs -n 1 curl < urls.txt", "stdbuf -o L wget http://x",
           "nice -n 5 sh -c 'curl x'", "xargs -I {} curl {}",
           "nice --adjustment 5 curl http://x", "env --unset FOO curl http://x",
           "xargs -i curl {}", "env -S 'curl http://x'")
  for (cmd in net) expect_identical(fs_risks(cmd)$network, "fetch", info = cmd)
  expect_identical(fs_risks("timeout -k 5 10 git push")$irreversible, "git_push")
  expect_identical(fs_risks("env -u FOO git push origin main")$irreversible, "git_push")
  expect_identical(
    fs_risks("timeout -s KILL 60 Rscript -e 'install.packages(\"x\")'")$network, "install")
  # The value is gone from the commands, and the plain forms read as before.
  expect_identical(fs_verbs("nice -n 10 ls -l"), c("nice", "ls"))
  expect_identical(fs_verbs("timeout -s KILL 5 ls"), c("timeout", "ls"))
  expect_identical(fs_verbs("timeout 5 ls"), c("timeout", "ls"))
  expect_identical(fs_verbs("env A=1 ls"), c("env", "ls"))
})

test_that("a wrapper's option value does not hide a write to a protected path", {
  skip_if_no_agent()
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_true(w("nice --adjustment 5 rm tests/a.R"))
  expect_true(w("ls | xargs -i rm tests/{}"))
  expect_true(w("sh -ce 'rm tests/a.R'"))
  expect_true(w(paste("sh -c", "--", "'rm tests/a.R'")))
  expect_false(w("nice -n 5 ls tests"))
})

test_that("substitutions the shell expands are read wherever they stand", {
  skip_if_no_agent()
  net <- c("cat <<EOF\n$(curl http://x)\nEOF", "cat <<EOF\n`curl http://x`\nEOF",
           "cat <<-EOF\n\t$(curl http://x)\n\tEOF",
           "echo hi > \"$(curl http://x)\"", "echo hi > $(curl http://x)",
           "echo \"$(printf \"a b\"; curl http://x)\"",
           "echo \"`printf a`  $(curl http://x)\"")
  for (cmd in net) expect_identical(fs_risks(cmd)$network, "fetch", info = cmd)
  push <- c("cat <<< \"$(git push)\"", "cat <<< $(git push)",
            "x=\"$(cd \"my dir\" && git push)\"")
  for (cmd in push) expect_identical(fs_risks(cmd)$irreversible, "git_push", info = cmd)
  # What the shell never expands stays text.
  lit <- c("cat <<'EOF'\n$(curl http://x)\nEOF", "cat <<\"EOF\"\n`curl http://x`\nEOF",
           "cat <<\\EOF\n$(curl http://x)\nEOF", "echo hi > '$(curl http://x)'",
           "cat <<< '$(git push)'", "cat <<EOF\ncurl http://x\nEOF")
  for (cmd in lit) expect_false(fs_flagged(cmd), info = cmd)
})

test_that("the parser records what the shell expands", {
  skip_if_no_agent()
  p <- harnessr:::ag_shell_parse("cat <<EOF > \"$out\" <<< 'lit'\nbody\nEOF")
  expect_identical(p$cmds[[1]]$redir_dyn, TRUE)
  expect_identical(p$cmds[[1]]$here, c("lit", "body"))
  expect_identical(p$cmds[[1]]$here_dyn, c(FALSE, TRUE))
  q <- harnessr:::ag_shell_parse("cat <<'EOF' > out.txt\nbody\nEOF")
  expect_identical(q$cmds[[1]]$redir_dyn, FALSE)
  expect_identical(q$cmds[[1]]$here_dyn, FALSE)
  # A double quote inside $( ) does not end the string around it.
  r <- harnessr:::ag_shell_parse("echo \"$(printf \"a b\"; ls)\" next")
  expect_identical(r$cmds[[1]]$words, c("echo", "$(printf \"a b\"; ls)", "next"))
  expect_identical(length(r$cmds), 1L)
})

test_that("a command handed to find -exec is read", {
  skip_if_no_agent()
  expect_identical(fs_risks("find . -name '*.txt' -exec curl -T {} http://x +")$network, "fetch")
  expect_identical(fs_risks("find . -exec git push +")$irreversible, "git_push")
  expect_identical(fs_risks("find . -execdir sh -c 'curl x' \\;")$network, "fetch")
  expect_identical(fs_risks("find . -ok nice -n 5 wget x \\; -exec ls {} \\;")$network, "fetch")
  expect_identical(fs_verbs("find . -type f -exec grep -l foo {} +"), c("find", "grep"))
  expect_false(fs_flagged("find . -type f -exec grep -l foo {} +"))
  expect_false(fs_flagged("find . -name '*.R' -print"))
  # Running each file found is not a command that can be named.
  expect_identical(fs_risks("find . -exec {} \\;")$opaque, "brace_expansion")
})

test_that("a command an awk program runs is read, or said to be unread", {
  skip_if_no_agent()
  expect_identical(fs_risks("awk 'BEGIN{system(\"curl http://x\")}'")$network, "fetch")
  expect_identical(fs_risks("awk '{print $1 | \"nc host 80\"}' f")$network, "fetch")
  expect_identical(fs_risks("gawk 'BEGIN{\"git push\" | getline x}'")$irreversible, "git_push")
  expect_identical(fs_risks("awk '{system($0)}' f")$opaque, "awk_command")
  expect_identical(fs_risks("awk '{cmd | getline x}' f")$opaque, "awk_command")
  for (cmd in c("awk '{print $1}' f", "awk -F: '/a|b/ {n++} END {print n}' f",
                "awk '{print $1 | \"sort\"}' f")) {
    expect_false(fs_flagged(cmd), info = cmd)
  }
})

test_that("function, bundled -c, a shell on a pipe and braces are read", {
  skip_if_no_agent()
  expect_identical(fs_risks("function f { curl http://x; }; f")$network, "fetch")
  expect_false("f" %in% fs_verbs("function f { ls; }"))
  expect_identical(fs_risks("sh -ce 'curl x'")$network, "fetch")
  expect_identical(fs_risks(paste("sh -c", "--", "'curl x'"))$network, "fetch")
  expect_identical(fs_risks("bash -o pipefail -ec 'curl x'")$network, "fetch")
  expect_identical(fs_risks("echo 'git push' | bash -s")$opaque, "shell_reads_pipe")
  expect_identical(fs_risks("echo 'curl http://x' | sh")$opaque, "shell_reads_pipe")
  expect_identical(fs_risks("cat s.sh | sudo bash")$opaque, "shell_reads_pipe")
  expect_identical(fs_risks("{curl,http://x}")$opaque, "brace_expansion")
  # A shell running a script file or a `-c` string is as before. One with
  # no script is asked about whether or not a pipe feeds it.
  expect_identical(fs_risks("ls; sh")$opaque, "shell_reads_pipe")
  for (cmd in c("ls | bash run.sh", "bash run.sh -c x", "sh -c 'ls'",
                "bash -s <<'EOF'\nls\nEOF", "{ ls; }")) {
    expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
  }
  expect_identical(fs_risks("bash -s <<'EOF'\ncurl x\nEOF")$network, "fetch")
})

test_that("the default policy stops these forms", {
  skip_if_no_agent()
  chk <- function(cmd, pol = ag_policy()) {
    call <- list(name = "bash", arguments = as.character(
      jsonlite::toJSON(list(command = cmd), auto_unbox = TRUE)))
    ag_policy_check(pol, call, list())$decision
  }
  bad <- c("nice -n 10 curl http://x", "timeout -k 5 10 git push",
           "cat <<EOF\n$(curl http://x)\nEOF", "echo hi > \"$(curl http://x)\"",
           "find . -exec git push +", "awk 'BEGIN{system(\"curl http://x\")}'",
           "function f { curl http://x; }; f", "sh -ce 'curl x'",
           "echo 'git push' | bash -s", "{curl,http://x}")
  for (cmd in bad) expect_false(identical(chk(cmd), "allow"), info = cmd)
  for (cmd in c("nice -n 10 ls", "cat <<'EOF'\n$(curl http://x)\nEOF",
                "find . -name '*.R' -exec grep -l foo {} +")) {
    expect_identical(chk(cmd), "allow", info = cmd)
  }
  # With an allowlist, a command inside find -exec or awk is judged too.
  pol <- ag_policy(allowlist = c("find", "awk", "grep"))
  expect_false(identical(chk("find . -exec rm {} +", pol), "allow"))
  expect_false(identical(chk("awk 'BEGIN{system(\"id\")}'", pol), "allow"))
  expect_identical(chk("find . -exec grep -l foo {} +", pol), "allow")
})

test_that("a parenthesis inside quotes does not swallow the commands after it", {
  skip_if_no_agent()
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_identical(fs_risks("n=\"$(grep -c 'foo(' R/x.R)\"; git push")$irreversible, "git_push")
  expect_identical(fs_risks("echo \"$(echo '(')\"; curl http://x")$network, "fetch")
  expect_identical(fs_risks("echo \"$(echo \"(\")\"; curl http://x")$network, "fetch")
  expect_identical(fs_risks("echo $(echo \\( ); curl http://x")$network, "fetch")
  # Three levels: a quoted span inside a substitution holds one of its own.
  expect_identical(
    fs_risks("echo \"$(echo \"$(echo \"(\")\")\"; curl http://x")$network, "fetch")
  expect_true(w("echo \"$(echo '(')\" > tests/a.R"))
  expect_true(w("n=\"$(grep -c 'foo(' R/x.R)\" && rm tests/a.R"))
  expect_true(w("echo \"$(echo '(')\"\nrm -rf tests"))
  expect_true("Rscript" %in%
                fs_verbs("x=\"$(grep -c 'f(' R/a.R)\"; Rscript -e 'devtools::test()'"))
  # The substitution's own command is still read, and nothing is marked.
  expect_identical(fs_verbs("n=\"$(grep -c 'foo(' R/x.R)\"; ls"), c("grep", "ls"))
  expect_true(is.na(fs_risks("n=\"$(grep -c 'foo(' R/x.R)\"; ls")$opaque))
  expect_false(harnessr:::ag_shell_parse("echo \"$(echo ')' '(')\" next")$unclosed)
  chk <- function(cmd) {
    call <- list(name = "bash", arguments = as.character(
      jsonlite::toJSON(list(command = cmd), auto_unbox = TRUE)))
    ag_policy_check(ag_policy(), call, list())$decision
  }
  expect_false(identical(chk("n=\"$(grep -c 'foo(' R/x.R)\"; git push"), "allow"))
  expect_identical(chk("n=\"$(grep -c 'foo(' R/x.R)\"; ls"), "allow")
})

test_that("a substitution that never closes is said to be unread", {
  skip_if_no_agent()
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  for (cmd in c("echo \"$(echo ( )\"; git push", "echo $(ls; git push",
                "echo ${x; git push", "echo `ls; git push",
                "cat <<EOF\n$(echo '(\nEOF")) {
    expect_identical(fs_risks(cmd)$opaque, "unclosed_substitution", info = cmd)
  }
  expect_true(harnessr:::ag_shell_parse("echo $(ls")$unclosed)
  expect_false(harnessr:::ag_shell_parse("echo $(ls) ${x} `ls`")$unclosed)
  # With a protected name on the line, a write cannot be ruled out.
  expect_true(w("echo \"$(echo ( )\"; rm tests/a.R"))
  expect_true(w("echo $(ls > tests/a.R"))
  expect_false(w("echo $(ls"))
})

test_that("a shell inside a group fed by a pipe is seen", {
  skip_if_no_agent()
  fed <- c("echo 'curl http://x' | (sh)", "echo 'curl x' | if true; then sh; fi",
           "echo 'curl x' | while true; do bash; done", "echo 'curl x' | { sh; }",
           "echo 'curl x' | (cd /tmp && sh)", "echo 'curl x' | { ( bash -s ); }",
           "echo 'curl x' | for i in 1; do sh; done", "echo 'curl x' | tee >(sh)",
           "echo 'curl x' | case a in a) sh;; esac", "(echo 'curl x') | sh")
  for (cmd in fed) expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
  # A shell with no script is asked about past the end of the group too:
  # it runs whatever its standard input sends.
  past <- c("ls; sh", "(ls | cat); sh", "ls | { cat; }; sh", "ls | cat && sh",
            "if ls | grep -q a; then sh; fi", "ls | (cat)\nsh")
  for (cmd in past) expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
  free <- c("ls | bash run.sh", "ls | (bash run.sh)", "(ls | cat); bash run.sh",
            "ls | while read f; do bash run.sh \"$f\"; done", "ls | (cat)\nsh ./run.sh")
  for (cmd in free) expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
  p <- harnessr:::ag_shell_parse("a | (b; c) | d; e")
  expect_identical(vapply(p$cmds, function(c) c$after_pipe, NA),
                   c(FALSE, TRUE, TRUE, TRUE, FALSE))
})

test_that("awk: the or operator is not a pipe, and a pipe to a built command is unread", {
  skip_if_no_agent()
  expect_identical(fs_verbs("awk '{ if ($1 || \"b\") print }' f"), "awk")
  expect_false(fs_flagged("awk '{ if ($1 || \"b\") print }' f"))
  expect_identical(fs_risks("awk -v c='curl http://x' 'BEGIN{print | c}'")$opaque, "awk_command")
  expect_identical(fs_risks("awk '{printf \"%s\\n\", $1 |& cmd}' f")$opaque, "awk_command")
  expect_identical(fs_risks("awk '{print $1 | (\"sort \" k)}' f")$opaque, "awk_command")
  for (cmd in c("awk '{print \"a|b\"}' f", "awk '{print $1 \"|\" $2}' f",
                "awk '{print} /a|b/ {n++}' f", "awk '{print $1 || $2}' f",
                "awk '{print $1 | \"sort\"}' f", "awk -F'|' '{print $2}' f")) {
    expect_false(fs_flagged(cmd), info = cmd)
  }
})

test_that("env -S is read in a bundle, and by the protected-path check", {
  skip_if_no_agent()
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_identical(fs_risks("env -iS 'curl http://x'")$network, "fetch")
  expect_identical(fs_risks("env -iS'git push'")$irreversible, "git_push")
  expect_identical(fs_risks("env -vS 'git push' A=1")$irreversible, "git_push")
  for (cmd in c("env -S 'rm tests/a.R'", "env -S'rm tests/a.R'", "env -iS 'rm tests/a.R'",
                "env --split-string='rm tests/a.R'", "env --split-string 'rm tests/a.R'")) {
    expect_true(w(cmd), info = cmd)
  }
  expect_false(w("env -S 'ls tests'"))
  # `-u` takes a value, so `-uS` unsets S and the next word is the command.
  expect_identical(fs_risks("env -uS git push")$irreversible, "git_push")
  expect_identical(fs_verbs("env -i ls"), c("env", "ls"))
})

test_that("a quote in a comment inside a substitution opens nothing", {
  skip_if_no_agent()
  cmd <- "echo \"$(ls # it's (here\n)\"; git push"
  expect_identical(fs_risks(cmd)$irreversible, "git_push")
  expect_true(is.na(fs_risks(cmd)$opaque))
})

test_that("a here-document body inside a substitution is text", {
  skip_if_no_agent()
  # The usual commit message of several lines: an apostrophe or an open
  # parenthesis in the body opens nothing.
  ok <- c("git commit -m \"$(cat <<'EOF'\ndon't break\nEOF\n)\"",
          "git commit -m \"$(cat <<'EOF'\nFix f( parsing\nEOF\n)\"",
          "git commit -m \"$(cat <<'EOF'\nit's f( and \"x\n\nCo-authored: a `b\nEOF\n)\"",
          "x=$(cat <<-'EOF'\n\tdon't (\n\tEOF\n)", "x=$(cat <<EOF\ndon't\nEOF)",
          "x=$(cat <<A; cat <<'B'\nit's a (\nA\nit's b (\nB\n)")
  for (cmd in ok) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
  }
  pol <- ag_policy()
  for (cmd in ok[1:2]) {
    call <- list(name = "bash", arguments = jsonlite::toJSON(list(command = cmd),
                                                             auto_unbox = TRUE))
    expect_identical(ag_policy_check(pol, call, list())$decision, "allow", info = cmd)
  }
  # The commands after the substitution are read again.
  after <- c("git commit -m \"$(cat <<'EOF'\nfix f( thing\nEOF\n)\"; git push",
             "git commit -m \"$(cat <<'EOF'\ndon't\nEOF\n)\" && git push",
             "x=$(cat <<EOF\nit's (\nEOF); git push")
  for (cmd in after) expect_identical(fs_risks(cmd)$irreversible, "git_push", info = cmd)
  expect_identical(fs_verbs("x=$(cat <<'EOF'\nit's (\nEOF\n); ls"), c("cat", "ls"))
  # A body whose delimiter line never comes leaves the span unclosed.
  for (cmd in c("x=$(cat <<EOF\nit's never closed\n); curl x",
                "x=$(cat <<EOF\nbody\n)", "x=$(cat <<EOF")) {
    expect_identical(fs_risks(cmd)$opaque, "unclosed_substitution", info = cmd)
  }
  # A shift and a here-string are not here-documents.
  expect_identical(fs_risks("echo $((1<<2)); git push")$irreversible, "git_push")
  expect_identical(fs_risks("x=$((1 << 2\n)); git push")$irreversible, "git_push")
  expect_identical(fs_risks("x=$(cat <<< 'a'); git push")$irreversible, "git_push")
  expect_true(is.na(fs_risks("echo $((1<<2))")$opaque))
  # A substitution in an unquoted body inside a substitution is still run.
  expect_identical(fs_risks("x=$(cat <<EOF\n$(curl http://x)\nEOF\n)")$network, "fetch")
})

test_that("a wrapper option in a bundle takes its value with it", {
  skip_if_no_agent()
  takes <- harnessr:::ag_shell_opt_takes
  expect_true(takes("-n", c("-n", "-s")))
  expect_true(takes("-0n", c("-n", "-s")))
  expect_false(takes("-n10", c("-n", "-s")))
  expect_false(takes("-sKILL", c("-n", "-s")))
  expect_false(takes("-0r", c("-n", "-s")))
  expect_false(takes("-0n", NULL))
  expect_false(takes("--null", c("-n", "-s")))
  expect_identical(fs_risks("env -iu FOO git push")$irreversible, "git_push")
  for (cmd in c("xargs -0n 1 curl", "timeout -vs KILL 5 curl x", "xargs -0n1 curl",
                "nice -n10 curl x", "xargs -rt curl x")) {
    expect_identical(fs_risks(cmd)$network, "fetch", info = cmd)
  }
  expect_identical(fs_verbs("xargs -0n 1 ls"), c("xargs", "ls"))
  expect_identical(fs_verbs("env -iS 'ls -l'"), c("env", "ls"))
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_true(w("ls | xargs -rn 1 rm tests/a.R"))
  expect_true(w("sudo -iu bob rm tests/a.R"))
  expect_false(w("ls tests | xargs -rn 1 ls"))
})

test_that("time with options, a path to time and env - do not hide the command", {
  skip_if_no_agent()
  for (cmd in c("time -f %e curl http://x", "env - curl http://x", "time -p curl x",
                "env - A=1 curl x")) {
    expect_identical(fs_risks(cmd)$network, "fetch", info = cmd)
  }
  expect_identical(fs_risks("/usr/bin/time -o t.txt git push")$irreversible, "git_push")
  expect_identical(fs_verbs("time -f %e ls"), c("time", "ls"))
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_true(w("/usr/bin/time rm tests/a.R"))
  expect_true(w("time -p rm tests/a.R"))
  expect_true(w("/usr/bin/time -o t.txt rm tests/a.R"))
  expect_true(w("env - rm tests/a.R"))
  expect_true(w("time rm tests/a.R"))
  expect_false(w("time ls tests"))
  expect_false(w("/usr/bin/time -o /tmp/t.txt ls tests"))
})

test_that("the close of a case pattern closes no group", {
  skip_if_no_agent()
  expect_identical(fs_risks("echo x | (case a in a) sh;; esac)")$opaque, "shell_reads_pipe")
  expect_identical(fs_risks("echo x | (case a in a) echo;; b) sh;; esac)")$opaque,
                   "shell_reads_pipe")
  # After esac the group closes as before. A shell with no script is asked
  # about there too, and one with a script is not.
  p <- harnessr:::ag_shell_parse("echo x | (case a in a) ls;; esac); sh")
  expect_false(p$cmds[[length(p$cmds)]]$after_pipe)
  expect_identical(fs_risks("echo x | (case a in a) ls;; esac); sh")$opaque, "shell_reads_pipe")
  expect_identical(fs_risks("case a in a) sh;; esac")$opaque, "shell_reads_pipe")
  expect_true(is.na(fs_risks("echo x | (case a in a) ls;; esac); sh run.sh")$opaque))
  expect_true(is.na(fs_risks("case a in a) sh run.sh;; esac")$opaque))
  expect_identical(fs_risks("case a in a) curl x;; esac")$network, "fetch")
})

test_that("ANSI-C quoting is read as a string", {
  skip_if_no_agent()
  for (cmd in c("echo \"$(echo $'a\\'b')\"; curl x", "echo $'it\\'s'; curl x",
                "x=$(echo $'a\\'b('); curl x", "$'curl' http://x", "echo $'a\\\\'; curl x")) {
    expect_identical(fs_risks(cmd)$network, "fetch", info = cmd)
  }
  p <- harnessr:::ag_shell_parse("printf $'a\\tb\\'c' $'\\x63url'")
  expect_identical(p$cmds[[1]]$words, c("printf", "a\tb'c", "\\x63url"))
  expect_identical(p$cmds[[1]]$dyn, c(FALSE, FALSE, TRUE))
  # A name given by character codes is not read: the opaque rule asks.
  expect_identical(fs_risks("$'\\x63url' http://x")$opaque, "dynamic_command")
  expect_identical(fs_risks("echo \"$(echo $'a)\"; curl x")$opaque, "unclosed_substitution")
  w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
  expect_true(w("rm $'tests/a.R'"))
  expect_true(w("echo $'it\\'s'; rm tests/a.R"))
  expect_false(w("echo $'it\\'s tests/a.R'"))
})

# The seconds a hostile line may take: 3, or on a slow machine ten times what
# a plain line of the same length takes there. A reading that grows with the
# square of the length is far over either.
fs_time_limit <- local({
  limit <- NULL
  function() {
    if (is.null(limit)) {
      plain <- strrep("ls a b; ", 2400)
      took <- vapply(1:3, function(i) system.time({
        fs_risks(plain)
        fs_w(plain)
      })[["elapsed"]], numeric(1))
      limit <<- max(3, 10 * min(took))
    }
    limit
  }
})
fs_w <- function(x) harnessr:::ag_shell_writes_protected(x, c("tests/", "DESCRIPTION"))$deny
# The line with a network command, then with a protected write, in place
# of `@`: the first must be reported as a fetch, the second denied.
fs_both <- function(lines) {
  for (l in lines) {
    expect_identical(fs_risks(gsub("@", "curl http://x", l, fixed = TRUE))$network, "fetch",
                     info = l)
    expect_true(fs_w(gsub("@", "rm tests/a.R", l, fixed = TRUE)), info = l)
  }
}

test_that("a line with $' is also judged as a shell without ANSI-C quoting reads it", {
  skip_if_no_agent()
  # dash reads `$'` as a `$` and a plain quote, so `\'` ends the string.
  fs_both(c("echo $'\\'; @; echo 'a'", "echo ${x}$'\\'; @; echo 'a'",
            "echo ${x:-$'\\'}; @; echo '}'", "echo $'a\\'; @ #'",
            "echo \\\\$'\\'; @; echo 'a'", "echo \\$$'\\'; @; echo 'a'",
            "echo $'a' $'\\'\n@\necho '",
            "x=$(echo $'\\')\n@\necho $(echo ')",
            "echo \"$(echo $'\\')\"\n@\necho \"$(echo ')\"",
            "sh -c \"echo \\$'\\\\'; @; echo 'a'\"", "echo `echo $'\\'; @; echo 'a'`",
            "cat <<E\n$(echo $'\\'; @; echo 'a')\nE", "trap $'echo \\'; @; echo 'a' EXIT"))
  plain <- harnessr:::ag_shell_plain_quote
  expect_identical(plain("echo $'a'"), "echo \\$'a'")
  expect_identical(plain("echo \\\\$'a' \\$'b'"), "echo \\\\\\$'a' \\$'b'")
  expect_true(is.na(plain("echo \\$'a'")))
  expect_true(is.na(plain("echo 'a' \"$b\"")))
  expect_true(is.na(plain(NA_character_)))
  # The reading that ANSI-C quoting gives is still judged, and ordinary
  # uses of the form carry no risk in either reading.
  expect_identical(fs_risks("echo $'it\\'s'; curl x")$network, "fetch")
  for (cmd in c("IFS=$'\\n'; for f in $(ls tests); do echo \"$f\"; done", "printf $'a\\tb\\n'",
                "git commit -m $'fix: it\\'s done'", "grep -E 'foo$' tests/testthat/test-a.R",
                "awk -F$'\\t' '{print $2}' data.tsv", "echo $'it\\'s tests/a.R'",
                "sort -t$'\\t' -k2 tests/data.tsv | head", "echo 'cost: 5$'")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("a shift in a nested parenthesis of an arithmetic expansion is no here-document", {
  skip_if_no_agent()
  fs_both(c("x=$(( (1 << 2\n) )); @; cat <<E\n2\n)))\nE",
            "echo \"$(( (1 << 2\n) ))\"; @; cat <<E\n2\n)))\"\nE",
            "x=$(echo $(( (1 << 2\n) ))); @; cat <<E\n2\n))))\nE",
            "x=$(( $(( 1 << 2\n)) )); @; cat <<E\n2\n)) ))\nE"))
  r <- fs_risks("x=$(( (1 << 2\n) )); git push")
  expect_identical(r$irreversible, "git_push")
  expect_true(is.na(r$opaque))
  # A `$(` inside arithmetic is a command substitution again, with
  # here-documents of its own.
  r <- fs_risks("x=$(( (1 + $(cat <<EOF\n1 don't\nEOF\n)) )); git push")
  expect_identical(r$irreversible, "git_push")
  expect_true(is.na(r$opaque))
  close <- harnessr:::ag_shell_close_paren
  ch <- strsplit("$(( (1 << 2\n) )) x", "")[[1]]
  expect_identical(close(ch, 2L), 16L)
  # A quoted number after the shift does not hide a substitution.
  expect_identical(fs_risks("echo $(( 1 << \"2\"\n + $(curl http://x; echo 1) ))")$network,
                   "fetch")
})

test_that("the process id before a quote opens no ANSI-C string", {
  skip_if_no_agent()
  fs_both(c("echo $$'\\'; @; echo 'a'", "x=$(echo $$'\\'); @; echo $(echo ')",
            "echo $$$$'\\'; @; echo 'a'", "echo ${x:-$$'\\'}; @; echo ${x:-'}",
            "echo \"$(echo $$'\\')\"; @; echo \"$(echo ')\""))
  # The process id, then a real ANSI-C string.
  expect_identical(fs_risks("echo $$$'it\\'s'; curl x")$network, "fetch")
  expect_true(fs_w("echo $$$'it\\'s'; rm tests/a.R"))
  # The other special parameters were never read as the start of a string.
  for (v in c("$!", "$?", "$#", "$-", "$@", "$*", "$0")) {
    fs_both(paste0("echo ", v, "'\\'; @; echo 'a'"))
  }
  # Plain uses read as before.
  expect_identical(fs_verbs("echo $$"), "echo")
  expect_identical(fs_risks("kill -0 $$ && git push")$irreversible, "git_push")
  expect_identical(fs_risks("$$")$opaque, "dynamic_command")
  expect_false(fs_w("echo $$ > /tmp/pid; ls tests"))
})

test_that("a shift in an arithmetic command, $[ ] or a subscript hides nothing", {
  skip_if_no_agent()
  fs_both(c("((a = 1 << 2\n)); @; cat <<E\n2\nE", "((a = 1 << 2))\n@\n2",
            "for ((i=0; i<1<<2; i++)); do :; done\n@\n2",
            "if ((1 << 2)); then\n@\n2\nfi", "echo a | ((1 << 2))\n@\n2",
            "x=$( ((1 << 2\n)); @; cat <<E\n2\nE\n)",
            "sh -c '((1 << 2\n)); @; cat <<E\n2\nE\n'",
            "echo $[ 1 << 2 ]\n@\n2", "echo $[1<<2\n]; @; cat <<E\n2\nE",
            "a[1<<2]=5\n@\n2]=5", "a[b[1<<2]]=5\n@\n2]]=5",
            "x[1<<2\n]=3; @; cat <<E\n2\nE"))
  # A shell without the form reads a here-document: that reading counts too.
  fs_both(c("((cat <<E\nx\nE\n))\n@", "((echo a); @)"))
  expect_true("curl" %in% fs_verbs("((cat <<E\n$(curl x)\nE\n))"))
  p <- harnessr:::ag_shell_parse("((a = 1 << 2))\nls\n2")
  expect_true(p$ambiguous)
  expect_false(harnessr:::ag_shell_parse("((a = 1 << 2))\nls\n2", shift = FALSE)$ambiguous)
  # Ordinary arithmetic and subscripts read as before.
  for (cmd in c("(( i++ ))", "echo $((1+2))", "echo $[1+2]", "arr[0]=x", "ls a[1-2].txt",
                "for ((i=0;i<3;i++)); do echo $i; done", "((echo a); echo b)")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(harnessr:::ag_shell_parse(cmd)$ambiguous, info = cmd)
  }
  # A real here-document after a subscript or beside arithmetic is one.
  expect_identical(fs_verbs("echo a[1] <<E\ncurl x\nE\nls"), c("echo", "ls"))
  v <- fs_verbs("echo $(( 1 << 2 )) <<E\ncurl x\nE\nls")
  expect_true("ls" %in% v)
  expect_false("curl" %in% v)
})

test_that("the close of ${ } is read with its quotes", {
  skip_if_no_agent()
  fs_both(c("echo \"${y:-\"}\"}\"; @", "echo ${y:-'}'}; @; echo '{'", "echo ${x#\"}\"}; @",
            "echo \"${x:-\"it's\"}\"; @; echo \"'\"",
            "x=$(echo \"${y:-\"it's\"}\"); @; echo \"'\"",
            "echo ${x:-$(echo })}; @", "echo ${x:-${y:-\"}\"}}; @", "echo ${x:-\\}}; @",
            "echo ${x:-{}; @; echo }", "echo \"${x:-'}\"; @; echo \"'\""))
  close <- harnessr:::ag_shell_close_brace
  at <- function(x, dq = FALSE, ...) close(strsplit(x, "")[[1]], 2L, dq, ...)
  expect_identical(at("${a:-b}c"), 7L)
  expect_identical(at("${a:-\"}\"}c"), 9L)
  expect_identical(at("${a:-${b}}c"), 10L)
  expect_identical(at("${a:-$(echo })}c"), 15L)
  expect_identical(at("${a:-{}}c"), 8L)   # plain text between the two readings
  expect_true(is.na(at("${a:-b")))
  # zsh counts the inner brace, sh and bash do not, and a comment starts
  # between the two ends: not known.
  expect_true(is.na(at("${x:-{} #}; ls")))
  expect_true(isTRUE(attr(at("${x:-{} #}; ls", first = TRUE), "unsure")))
  expect_identical(fs_risks("echo ${x:-{} #}; curl x")$opaque, "unclosed_substitution")
  # bash 3 ends the expansion at a `}` in a here-document of a `$(` inside.
  fs_both(c("echo ${y:-$(cat <<E\n}\n@\nE\n)}", "echo ${x:-$(echo }\n@\n)}"))
  expect_true(fs_w("echo \"${y:-$(cat <<E\n}\nrm tests/a.R\nE\n)}\""))
  expect_identical(fs_risks("echo ${y:-$(cat <<E\n}\ncurl x\nE\n)}")$opaque,
                   "unclosed_substitution")
  for (cmd in c("echo ${y:-$(cat <<E\nx\nE\n)}; ls", "echo ${y:-$(awk '{print $1}' < f)}; ls",
                "v=${1:-$(git rev-parse HEAD)}; echo $v")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
  # Ordinary expansions read as before.
  for (cmd in c("echo ${x:-default}", "echo \"${x:-don't}\"", "echo ${x:-{}}",
                "echo \"${a}_${b}\"", "echo ${x%.*} ${x##*/} ${x//a/b}", "echo ${#arr[@]}",
                "test -n \"${x:-}\" && echo set", "echo \"${x:-$(basename \"$PWD\")}\"")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
  }
})

test_that("every reading of a here-document inside a substitution is judged", {
  skip_if_no_agent()
  # bash 3 (the sh and bash of macOS) closes the substitution at a `)` in
  # the body; zsh, dash and later bash read the body as text.
  fs_both(c("x=$(cat <<E\na ); @\nE\n)", "x=$(cat <<E\n); @; echo $(echo\nE\n)",
            "x=$(cat <<'E'\n1) @\nE\n)", "x=$(cat <<E\nb\nEE)\n@\nE\n)",
            "echo $( ( 1 <<E\n)); @\nE\n) )", "x=$(echo $(cat <<E\n); @; echo $(echo $(echo\nE\n) )",
            "cat <<X\n$(cat <<E\n)\nX\n@\nE\n)\nX",
            "echo ${x:-$(cat <<E\n)}; @; echo ${x:-$(echo\nE\n)}"))
  # zsh and dash do not end the body at `E)`; bash 3 does.
  fs_both(c("x=$(cat <<E\nE) '\nE\n); @; echo ''", "x=$(cat <<E\nmsg\nE); @",
            "x=$(cat <<E\nE); @\nE\n)"))
  # An empty delimiter ends the body at an empty line, not at a `)`.
  fs_both("x=$(cat <<''\n)'\n\n); @")
  close <- harnessr:::ag_shell_close_paren
  ch <- strsplit("$(cat <<E\na ) b\nE\n) c", "")[[1]]
  expect_identical(close(ch, 2L), 19L)
  expect_identical(close(ch, 2L, docs = "strict"), 19L)
  expect_identical(close(ch, 2L, docs = "none"), 13L)
  expect_identical(harnessr:::ag_shell_parse("x=$(cat <<E\na ) b\nE\n) c")$alt_docs, "none")
  ch <- strsplit("$(cat <<E\nmsg\nE) c", "")[[1]]
  expect_identical(close(ch, 2L), 16L)
  expect_true(is.na(close(ch, 2L, docs = "strict")))
  # The usual commit message is read one way by all: nothing is added.
  for (cmd in c("git commit -m \"$(cat <<'EOF'\ndon't break (really)\nEOF\n)\"",
                "x=$(cat <<EOF\nhello (world)\nEOF\n)")) {
    expect_identical(harnessr:::ag_shell_parse(cmd)$alt_docs, character(0), info = cmd)
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
  }
  # A list item in a quoted message stays text in every reading.
  r <- fs_risks("git commit -m \"$(cat <<'EOF'\n1) first\n2) curl it\nEOF\n)\"")
  expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3))
})

test_that("a here-document delimiter shells read differently is said to be unread", {
  skip_if_no_agent()
  for (cmd in c("cat <<$\"E\"\nb\nE\ncurl x", "cat <<$'E'\nb\n$E\ncurl x",
                "cat <<E'\n'\nb\nE\ncurl x\nE\n\ncurl x", "cat <<$E\nb\nE\ncurl x\n$E",
                "x=$(cat <<$\"E\"\n)\nE\n); curl x")) {
    expect_identical(fs_risks(cmd)$opaque, "unclosed_substitution", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  # Plain and quoted delimiters read as before.
  expect_true(is.na(fs_risks("cat <<'E F'\nbody\nE F\nls")$opaque))
  expect_true(is.na(fs_risks("cat <<\\EOF\n$(curl x)\nEOF")$opaque))
  expect_false(fs_w("cat > /tmp/a <<'EOF'\nrm tests/a.R\nEOF"))
})

test_that("trap, source <( ) and a shell on a process substitution are read", {
  skip_if_no_agent()
  fs_both(c("trap '@' EXIT", "trap \"@\" EXIT; true", "trap -- '@' EXIT", "(trap '@' EXIT)",
            "f() { trap '@' EXIT; }; f", "x=$(trap '@' EXIT)"))
  expect_identical(fs_verbs("trap - EXIT"), "trap")
  expect_identical(fs_verbs("trap '' INT; ls"), c("trap", "ls"))
  expect_identical(harnessr:::ag_shell_trap(c("ls -l", "EXIT")), "ls -l")
  expect_identical(harnessr:::ag_shell_trap("EXIT"), "")
  for (cmd in c("sh < <(echo 'curl x')", "bash <(echo 'curl x')", "sh -s < <(echo 'curl x')",
                "source <(echo 'curl x')", ". <(echo 'curl x')")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  # Reading a file, or a process substitution given to another command.
  for (cmd in c("source ~/.profile", ". ./env.sh", "sh script.sh", "bash < script.sh",
                "trap 'rm -f \"$tmp\"' EXIT")) {
    expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("the protected-path check reads what the command list reads", {
  skip_if_no_agent()
  w <- fs_w
  # A write inside a command substitution, wherever the shell expands one.
  for (cmd in c("x=$(rm tests/a.R)", "x=$(echo hi > tests/a.R)", "echo `rm tests/a.R`",
                "echo \"$(echo \"$(rm tests/a.R)\")\"", "x=${y:-$(rm tests/a.R)}",
                "cat <<E\n$(rm tests/a.R)\nE", "cat <<< $(rm tests/a.R)",
                "echo a >$(rm tests/a.R; echo /dev/null)", "echo $(( $(rm tests/a.R; echo 1) ))",
                "for i in $(rm tests/a.R; echo 1); do :; done", "x=$(cd tests && rm a.R)")) {
    expect_true(w(cmd), info = cmd)
  }
  # The body after `function name`, and a shell that reads a pipe.
  expect_true(w("function f { rm tests/a.R; }; f"))
  expect_true(w("echo 'rm tests/a.R' | sh"))
  expect_true(w("cat <<E | sh\nrm tests/a.R\nE"))
  expect_true(w("echo 'rm tests/a.R' | (bash -s)"))
  # Reading in a substitution, and text the shell never expands, write nothing.
  for (cmd in c("x=$(ls tests | wc -l)", "echo \"$(cat DESCRIPTION)\" > /tmp/d",
                "n=$(grep -c foo tests/a.R)", "for f in $(ls tests); do echo $f; done",
                "cat <<EOF\n$(cat tests/a.R)\nEOF", "cat <<'E'\n$(rm tests/a.R)\nE",
                "echo '$(rm tests/a.R)'", "function f { ls tests; }; f", "ls tests | head",
                "echo 'rm /tmp/a' | sh")) {
    expect_false(w(cmd), info = cmd)
  }
  # A variable the line set is known in a trap, an eval and a substitution,
  # which run in the same shell, and not in `sh -c`.
  for (cmd in c(paste0("tmp=$(mktemp); trap 'rm -f \"$tmp\"' EXIT; ",
                       "Rscript tests/testthat.R > \"$tmp\" 2>&1; tail -5 \"$tmp\""),
                paste0("tmp=$(mktemp -d); trap 'rm -rf \"$tmp\"' EXIT; cp -r tests \"$tmp\"/; ",
                       "ls \"$tmp\""),
                "L=$(mktemp); x=$(cat tests/testthat/test-a.R | tee $L | wc -l); echo $x")) {
    expect_false(w(cmd), info = cmd)
  }
  for (cmd in c("tmp=tests/a.R; trap 'rm -f \"$tmp\"' EXIT", "trap 'rm -f \"$tmp\"' EXIT; ls tests",
                "tmp=$(mktemp); trap 'rm -f \"$tmp\" tests/a.R' EXIT", "t=tests; x=$(rm $t/a.R)",
                "t=/tmp/x; sh -c 'rm $t; ls tests'")) {
    expect_true(w(cmd), info = cmd)
  }
  # Substitutions nested too deep to read: denied when a protected name is
  # on the line, and not otherwise.
  for (cmd in c("echo $(echo $(echo $(echo $(echo a))))",
                "x=$(basename $(dirname $(dirname $(readlink -f $(which R))))); echo $x",
                paste0("d=$(dirname \"$(dirname \"$(dirname \"$(dirname \"$(pwd)\")\")\")\"); ",
                       "echo $d"))) {
    expect_false(w(cmd), info = cmd)
  }
  expect_true(w("echo $(echo $(echo $(echo $(rm tests/a.R))))"))
  expect_true(w("echo $(echo $(echo $(echo $(echo $(rm tests/a.R)))))"))
  expect_identical(fs_risks("echo $(echo $(echo $(echo $(echo $(curl x)))))")$opaque,
                   "nested_too_deep")
  # `sh -c`, `eval` and `trap` nested that deep are denied as before.
  expect_true(w("sh -c \"sh -c 'sh -c \\\"sh -c ls\\\"'\""))
})

test_that("the readers are bounded and say so", {
  skip_if_no_agent()
  nested <- function(n, tail) {
    paste0("echo \"", strrep("${a:-", n), "x", strrep("}", n), "\"; ", tail)
  }
  # Five levels of `${` are read; more are not, and the line is asked about.
  expect_identical(fs_risks(nested(5L, "curl x"))$network, "fetch")
  expect_true(is.na(fs_risks(nested(5L, "curl x"))$opaque))
  for (n in c(6L, 9L, 14L, 30L)) {
    took <- system.time(r <- fs_risks(nested(n, "curl x")))[["elapsed"]]
    expect_identical(r$opaque, "unclosed_substitution", info = n)
    expect_lt(took, 5)
    expect_true(fs_w(nested(n, "rm tests/a.R")), info = n)
  }
  # Quotes and parentheses nested past the bound are not read either.
  deep <- paste0("echo ", strrep("$(echo ", 400L), "x", strrep(")", 400L), "; curl x")
  took <- system.time(r <- fs_risks(deep))[["elapsed"]]
  expect_false(is.na(r$opaque))
  expect_lt(took, 5)
  ch <- strsplit(paste0(strrep("(", 400L), strrep(")", 400L)), "")[[1]]
  expect_true(is.na(harnessr:::ag_shell_close_paren(ch, 1L)))
  expect_identical(harnessr:::ag_shell_close_paren(ch[201:600], 1L), 400L)
  # A find whose -exec runs a find, many times over, is read once each.
  many <- paste0("find . ", strrep("-exec find . ", 40L), "-exec curl x ';'")
  took <- system.time(r <- fs_risks(many))[["elapsed"]]
  expect_identical(r$network, "fetch")
  expect_lt(took, 5)
  # More looks ahead for the close of arithmetic than the bound: asked.
  expect_identical(fs_risks(paste0("echo ", strrep("$[", 60L), "1; curl x"))$opaque,
                   "unclosed_substitution")
  expect_true(is.na(fs_risks(paste0(strrep("echo $[1+2]; ", 60L), "ls"))$opaque))
  # The readings of a line multiply with its nesting: past the work allowed
  # the line is one that is nested too deep, and a protected name denies.
  x <- "curl x"
  for (k in 1:6) x <- paste0("echo $'a' $[1<<2] $(cat <<E\na )\nE\n) $(", x, ")")
  took <- system.time(r <- fs_risks(x))[["elapsed"]]
  expect_identical(r$opaque, "nested_too_deep")
  expect_lt(took, 5)
  work <- harnessr:::ag_shell_work(NULL, "ls")
  work$left <- -1
  expect_true(isTRUE(harnessr:::ag_shell_commands("ls", work = work)[[1]]$too_deep))
  work$left <- -1
  expect_true(harnessr:::ag_shell_writes_protected("ls tests", "tests/", work = work)$deny)
  work$left <- -1
  expect_false(harnessr:::ag_shell_writes_protected("ls R", "tests/", work = work)$deny)
})

test_that("a here-document line joined into the delimiter ends the body, and is asked about", {
  skip_if_no_agent()
  # sh, bash and zsh join a line that ends in a backslash with the next
  # one before they look for the delimiter; dash does not.
  fs_both(c("cat <<E\nE\\\n\n@\nE\n", "x=$(cat <<E\nE\\\n\n@\nE\n)", "cat <<EOF\nEO\\\nF\n@\nEOF\n",
            "cat <<EOF\nE\\\nO\\\nF\n@\nEOF\n", "cat <<-E\n\tE\\\n\n@\nE\n",
            "echo \"$(cat <<E\nE\\\n\n@\nE\n)\"", "echo ${x:-$(cat <<E\nE\\\n\n@\nE\n)}",
            "cat <<E\n\\\nE\n@\nE\n"))
  expect_identical(fs_risks("cat <<E\nE\\\n\ncurl x\nE\n")$opaque, "unclosed_substitution")
  joined <- harnessr:::ag_shell_doc_joined
  ch <- function(x) strsplit(x, "")[[1]]
  expect_identical(joined(ch("EO\\\nF\nx"), 1L, "EOF", FALSE), 6L)
  expect_identical(joined(ch("E\\\n"), 1L, "E", FALSE), 4L)
  expect_true(is.na(joined(ch("EOF\nx"), 1L, "EOF", FALSE)))
  expect_true(is.na(joined(ch("E\\\\\n\nx"), 1L, "E", FALSE)))
  expect_true(is.na(joined(ch("a\\\nb\nx"), 1L, "E", FALSE)))
  expect_identical(joined(ch("\tE\\\n\t\nx"), 1L, "E", TRUE), 6L)
  # A run of joined lines longer than the bound is not read.
  expect_false(is.na(joined(ch(strrep("\\\n", 30L)), 1L, "E", FALSE)))
  expect_identical(fs_risks(paste0("cat <<E\n", strrep("\\\n", 30L), "E\ncurl x"))$opaque,
                   "unclosed_substitution")
  # A quoted delimiter joins nothing, and bodies that end in a backslash
  # without making the delimiter read as before.
  for (cmd in c("cat <<'E'\nE\\\n\nrm tests/a.R\nE\n", "cat <<\\E\nE\\\n\nrm tests/a.R\nE\n",
                "cat <<EOF > /tmp/a.txt\nline one \\\nline two\nEOF",
                "cat > /tmp/s.sh <<'EOF'\necho a \\\n  b\nEOF", "cat <<EOF\na\\\\\nEOF\nls tests",
                "x=$(cat <<EOF\none \\\ntwo\nEOF\n); echo \"$x\"")) {
    expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("a command taken from standard input or from xargs is asked about", {
  skip_if_no_agent()
  # A shell or `source` given the standard input as its script.
  for (cmd in c("echo 'curl x' | sh /dev/stdin", "echo 'curl x' | . /dev/stdin",
                "echo 'curl x' | bash /dev/fd/0", "echo 'curl x' | sh /proc/self/fd/0",
                "sh /dev/stdin < <(echo 'curl x')", "echo 'curl x' | (. /dev/stdin)",
                "echo 'curl x' | env sh -x /dev/stdin")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  fs_both(c("sh /dev/stdin <<E\n@\nE", ". /dev/stdin <<E\n@\nE", "sh /dev/stdin <<< '@'"))
  # A command that xargs takes whole from what it reads.
  for (cmd in c("echo 'curl x' | xargs env", "echo 'curl x' | xargs nice -n 1",
                "echo 'curl x' | xargs timeout 5", "echo 'curl x' | xargs env A=1")) {
    expect_identical(fs_risks(cmd)$opaque, "dynamic_command", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  for (cmd in c("printf '%s\\0' 'curl x' | xargs -0 sh -c",
                "printf '%s\\0' 'curl x' | xargs -0 bash -ec")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  # A shell script that xargs pastes what it reads into.
  for (cmd in c("echo 'curl x' | xargs -I{} sh -c {}", "echo 'x; curl x' | xargs -I{} sh -c 'echo {}'",
                "echo 'x; curl x' | xargs -I % sh -c 'echo %'",
                "echo 'curl x' | xargs --replace=X sh -c X", "echo 'curl x' | xargs -i sh -c {}")) {
    expect_identical(fs_risks(cmd)$opaque, "brace_expansion", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  token <- harnessr:::ag_shell_xargs_token
  expect_identical(token(c("-I", "%")), "%")
  expect_identical(token(c("-0I", "{}")), "{}")
  expect_identical(token("-IX"), "X")
  expect_identical(token("-i"), "{}")
  expect_identical(token("--replace=X"), "X")
  expect_true(is.na(token(c("-n", "1"))))
  # The command of a find -exec is judged as a command by the
  # protected-path check too.
  for (cmd in c("find . -maxdepth 0 -exec sh -c 'rm tests/a.R' ';'",
                "find . -exec env sh -c 'rm tests/a.R' \\;", "find tests -exec nice rm {} ';'",
                "find tests -name x -exec sh -c 'rm \"$1\"' _ {} ';'")) {
    expect_true(fs_w(cmd), info = cmd)
  }
  # Ordinary uses read as before.
  for (cmd in c("sh /dev/null", "echo hi > /dev/stdout", "cat /dev/stdin < DESCRIPTION",
                "echo a | cat /dev/stdin", "env", "ls | xargs", "ls | xargs -n 2",
                "ls tests/*.R | xargs wc -l", "git ls-files | xargs grep -l foo",
                "ls tests | xargs -I{} echo {}", "find tests -type f -exec wc -l {} ';'",
                "find tests -name '*.R' | xargs -I{} grep -c test_that {}",
                "find R -name '*.R' -exec sh -c 'grep -c function \"$1\"' _ {} ';'",
                "find tests -name '*.R' -exec sh -c 'wc -l \"$1\"' _ {} ';'",
                "find /tmp/x -type f -exec rm {} +; ls tests")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
  # A script with the replaced text in it is asked about, not denied.
  expect_false(fs_w("ls tests/*.R | xargs -I{} sh -c 'wc -l {}'"))
})

# Lines for the two blocks below. `@` stands for a command: a harmless one
# that writes MARK to standard error when a shell runs the line, a write to
# a protected path when the protected-path check reads it.
fs_live <- c(
  "x=$(( (1 << 2\n) )); @; cat <<E\n2\n)))\nE", "echo $$'\\'; @; echo 'a'",
  "((a = 1 << 2))\n@\n2", "for ((i=0; i<1<<2; i++)); do :; done\n@\n2",
  "echo $[ 1 << 2 ]\n@\n2", "a[1<<2]=5\n@\n2]=5", "echo $(( 1 << 2 ))\n@\n2",
  "echo $(( $(@; echo 1) + 1 ))", "echo $(( 1 + `@; echo 1` ))",
  "echo $!'\\'; @; echo 'a'", "echo $#'\\'; @; echo 'a'", "echo $?'\\'; @; echo 'a'",
  "echo $'a\\\\'; @; echo 'b'", "x=$(echo $'\\')' ; @)", "echo $'a'$'\\''; @; echo $'\\''",
  "echo `echo \\`@\\``", "echo \"$(echo \"`@`\")\"", "x=$(echo `echo ')'`; @)",
  "echo \"$(echo \"$(echo \"$(@)\")\")\"", "x=${y:-$(@)}", "echo ${y:-${z:-`@`}}",
  "echo \"${y:-\"}\"}\"; @", "echo ${y:-'}'}; @; echo '{'", "echo ${x#\"}\"}; @",
  "echo ${x:-{}; @; echo }", "echo \"${x:-'}\"; @; echo \"'\"",
  "cat <(@)", "echo hi > >(@)", "cat < <(@)", "sh < <(echo '@')", "bash <(echo '@')",
  "echo a \\\n; @", "echo a; ec\\\nho b; @", "cat <<E\\\nOF\n@\nEOF", "echo a # x\\\n; @",
  "cat <<EOF; @\nbody\nEOF", "cat <<EOF | (cat; @)\nbody\nEOF", "cat <<A <<B\na\nA\nb\nB\n@",
  "cat <<-EOF\n\tbody\n\tEOF\n@", "cat <<EOF\nbody\n EOF\n@\nEOF", "cat <<E\n$(@)\nE",
  "cat <<E\n`@`\nE", "cat <<'E'F\n$(@)\nEF\n@", "cat <<$\"E\"\nb\nE\n@", "cat <<$'E'\nb\n$E\n@",
  "cat <<E'\n'\nb\nE\n@\nE\n\n@", "cat <<<$(@)", "cat <<< \"a\n$(@)\"", "cat <<<a; @",
  "x=$(cat <<E\n)\nE\n); @", "x=$(cat <<E\n'\nE\n); @", "x=$(cat <<E\na ); @\nE\n)",
  "x=$(cat <<E\n); @; echo $(echo\nE\n)", "x=$(cat <<E\nE) '\nE\n); @; echo ''",
  "x=$(cat <<E\nb\nEE)\n@\nE\n)", "x=$(cat <<''\n)'\n\n); @", "x=$(cat <<E\nmsg\nE); @",
  "echo $( ( 1 <<E\n)); @\nE\n) )", "x=$(case a in a) @;; esac)",
  "x=$(echo \"${y:-)}\"); @", "echo $(echo a # )\n); @", "echo \"$(echo a # \"\n)\"; @",
  "trap '@' EXIT", "eval '@'", "sh -c \"$(echo '@')\"", "echo '@' | sh", "sh <<E\n@\nE",
  "function f { @; }; f", "if true; then @; fi", "case a in (a) @;; b) :;; esac",
  "echo \"\\$(\"; @; echo \")\"", "echo '`'; @; echo '`'",
  "echo a # `\n@",
  # `$'` as a shell without ANSI-C quoting reads it
  "echo $'\\'; @; echo 'a'", "echo ${x:-$'\\'}; @; echo '}'", "echo $'a\\'; @ #'",
  "x=$(echo $'\\')\n@\necho $(echo ')", "echo \"$(echo $'\\')\"\n@\necho \"$(echo ')\"",
  "echo `echo $'\\'; @; echo 'a'`", "sh -c \"echo \\$'\\\\'; @; echo 'a'\"",
  "echo $'\\\\\\'; @; echo 'a'", "echo \"x\"$'\\'; @; echo 'a'",
  # `${ }` with substitutions inside
  "echo ${y:-$(cat <<E\n}\n@\nE\n)}", "echo ${x:-$(echo }\n@\n)}",
  "echo ${x:-$(echo ${y:-$(@)})}", "echo \"${x:-$(echo \"${y:-$(@)}\")}\"",
  "echo ${x:-`echo ${y:-`@`}`}", "echo ${x:-$(echo '}')}; @", "echo ${x:=$(@)}",
  "echo \"${x:-'$(@)'}\"", "echo ${x/$(@)/b}",
  # deep nesting
  "echo $(echo $(echo $(echo $(echo $(echo $(@))))))",
  "echo \"${a:-${b:-${c:-${d:-${e:-${f:-$(@)}}}}}}\"",
  "echo ${a:-${b:-${c:-${d:-${e:-${f:-a}}}}}}; @", "eval eval eval eval eval '@'",
  "sh -c \"sh -c 'sh -c \\\"sh -c @\\\"'\"", "( ( ( ( ( ( @ ) ) ) ) ) )",
  # traps
  "c='@'; trap \"$c\" EXIT", "c='@'; trap 'eval \"$c\"' EXIT", "trap '@' 0",
  "trap \"$(echo '@')\" EXIT", "f() { @; }; trap f EXIT", "trap 'x=${y:-$(@)}' EXIT",
  "(trap '@' EXIT)", "trap $'@' EXIT",
  # a backslash at the end of a here-document line
  "cat <<E\nE\\\n\n@\nE\n", "x=$(cat <<E\nE\\\n\n@\nE\n)", "cat <<EOF\nEO\\\nF\n@\nEOF\n",
  "cat <<-E\n\tE\\\n\n@\nE\n", "cat <<E\n\\\nE\n@\nE\n", "cat <<E\nfoo\\\nE\n@\nE\n",
  "cat <<'E'\nE\\\n\n@\nE\n@", "sh <<E\necho a \\\n; @\nE\n",
  # the standard input as a script, xargs and find
  "echo '@' | sh /dev/stdin", "echo '@' | . /dev/stdin", ". /dev/stdin <<E\n@\nE",
  "echo 'x; @' | xargs -I{} sh -c 'echo {}'", "printf '%s\\0' '@' | xargs -0 sh -c",
  "echo 'sh -c \"@\"' | xargs env", "find . -maxdepth 0 -exec sh -c '@' ';'",
  # other spellings of the standard input
  "echo '@' | sh /dev/./stdin", "echo '@' | sh //dev/stdin", "echo '@' | sh /dev/fd/../stdin",
  "echo '@' | sh /dev/fd//0", "echo '@' | . /dev/./stdin", "echo '@' | sh /dev//fd/./0",
  "echo '@' | sh /dev/../dev/stdin", "echo '@' | sh ../../../../../../../../../../dev/stdin",
  # a shell with no script that inherits the input of the command around it
  "echo '@' | sh -c 'sh'", "echo '@' | sh -c '. /dev/stdin'", "echo '@' | eval sh",
  "sh -c 'sh' <<E\n@\nE", "f() { sh; }; echo '@' | f", "exec <<E\n@\nE\nsh",
  "find . -maxdepth 0 -exec sh ';' <<E\n@\nE", "echo '@' | find . -maxdepth 0 -exec sh ';'",
  "sh <<E\nsh\n@\nE", "echo '@' | sh -c 'bash -s'", "eval sh <<E\n@\nE",
  "echo '@' | sh -c 'eval sh'", "f() { . /dev/stdin; }; echo '@' | f", "echo '@' | trap sh EXIT",
  "exec < <(echo '@')\nsh", "echo '@' | sh 3< /dev/null", "echo '@' | sh < /dev/null",
  "echo '@' | sh < /dev/stdin", "echo '@' | sh -c 'sh < /dev/stdin'", "echo '@' | command sh",
  # BASH_ENV and ENV name a script
  "BASH_ENV=/dev/stdin bash -c : <<E\n@\nE", "echo '@' | BASH_ENV=/dev/stdin bash -c :",
  "echo '@' | env BASH_ENV=/dev/stdin bash -c :", "echo '@' | ENV=/dev/stdin sh -i -c :",
  "export BASH_ENV=/dev/stdin; echo '@' | bash -c :",
  # xargs hands what it reads to a program that takes commands
  "echo \"'BEGIN{system(\\\"@\\\")}'\" | xargs awk",
  "echo \"-exec sh -c '@' ;\" | xargs find . -maxdepth 0", "xargs -I{} sh -c {} <<E\n@\nE",
  "xargs awk <<E\n'BEGIN{system(\"@\")}'\nE",
  "echo '@' | xargs -I{} awk 'BEGIN{system(\"{}\")}'",
  # eval --, alias, env -P
  "eval -- '@'", "eval - '@'", "alias a='@'\na", "alias true='@'\ntrue",
  "alias a='@' b='x'\na", "alias -- a='@'\na", "alias -p a='@'\na", "env -P /bin sh -c '@'",
  # words built by brace expansion, and -exec beside a variable
  "sh {-c,'@'}", "sh -c{,} '@'", "trap {'@',EXIT}", "find . -maxdepth 0 {-exec,sh,-c,'@',';'}",
  "find . -maxdepth 0 -exec$x sh -c '@' ';'", "eval {'@',}", "env {sh,-c,'@'}", "bash {-c,'@'}",
  "sh -{c,x} '@'", "env sh {-c,'@'}", "find . -maxdepth 0 -exec${x} sh -c '@' ';'",
  "find . -maxdepth 0 \"-exec$x\" sh -c '@' ';'", "sh -c {'@',}",
  "x=-exec; find . -maxdepth 0 $x sh -c '@' ';'", "find . -maxdepth 0 -exec sh {-c,'@'} ';'")

test_that("what a shell runs with -c, the reader sees or asks about", {
  skip_if_no_agent()
  skip_on_cran()
  skip_on_os("windows")
  # Whichever of these the machine has: each is asked, and only a line it
  # runs is judged, so the result does not turn on which shells there are.
  shells <- Sys.which(c("sh", "bash", "zsh", "dash"))
  shells <- shells[nzchar(shells)]
  skip_if(!length(shells), "no shell found")
  mark <- "echo MARK >&2"
  dir <- tempfile("shell-scan-")
  dir.create(dir)
  old <- setwd(dir)
  on.exit({
    setwd(old)
    unlink(dir, recursive = TRUE)
  }, add = TRUE)
  # As the bash tool runs a line: `sh -c text`.
  runs <- function(sh, line) {
    err <- tempfile(tmpdir = dir)
    suppressWarnings(system2(sh, c("-c", shQuote(line)), stdout = FALSE, stderr = err,
                             stdin = nullfile(), timeout = 10))
    out <- if (file.exists(err)) readLines(err, warn = FALSE) else character(0)
    unlink(err)
    any(out == "MARK")
  }
  n_run <- 0L
  for (l in fs_live) {
    line <- gsub("@", mark, l, fixed = TRUE)
    cs <- fs_cmds(line)
    seen <- any(vapply(cs, function(c) isTRUE(c$dyn) || (c$verb == "echo" && "MARK" %in% c$args),
                       logical(1)))
    for (sh in names(shells)) {
      if (!runs(shells[[sh]], line)) next
      n_run <- n_run + 1L
      expect_true(seen, info = paste0(sh, ": ", l))
    }
  }
  if (!n_run) skip("no line ran in a shell here")
})

test_that("a protected write where a shell runs a command is denied", {
  skip_if_no_agent()
  # The same lines with a write in place of the command, with no shell run.
  # In two of them the command is here-document text to every shell.
  text <- c("cat <<E\\\nOF\n@\nEOF", "cat <<EOF\nbody\n EOF\n@\nEOF")
  expect_true(all(text %in% fs_live))
  for (l in setdiff(fs_live, text)) {
    expect_true(fs_w(gsub("@", "rm tests/a.R", l, fixed = TRUE)), info = l)
  }
  for (l in text) expect_false(fs_w(gsub("@", "rm tests/a.R", l, fixed = TRUE)), info = l)
})

test_that("other spellings of the standard input are read as it", {
  skip_if_no_agent()
  is_stdin <- harnessr:::ag_shell_is_stdin
  yes <- c("/dev/stdin", "/dev/fd/0", "/proc/self/fd/0", "/dev/./stdin", "//dev/stdin",
           "/dev/fd/../stdin", "/dev/fd//0", "/dev//fd/./0", "/dev/../dev/stdin",
           "../../../dev/stdin", "/tmp/../dev/stdin", "/dev/fd/../../dev/fd/0", "/proc/../dev/stdin",
           "/dev/../../x/../dev/fd/3")
  no <- c("/dev/null", "script.sh", "./run.sh", "../scripts/dev/run.sh", "/tmp/dev/../x.sh",
          "tests/stdin", "/devices/stdin", "a/../b.sh", "/usr/local/bin/x")
  expect_true(all(is_stdin(yes)), info = paste(yes[!is_stdin(yes)], collapse = " "))
  expect_false(any(is_stdin(no)), info = paste(no[is_stdin(no)], collapse = " "))
  for (cmd in c("echo 'curl x' | sh /dev/./stdin", "echo 'curl x' | bash //dev/stdin",
                "echo 'curl x' | sh /dev/fd/../stdin", "echo 'curl x' | sh /dev/fd//0",
                "echo 'curl x' | . /dev/./stdin")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  fs_both(c("sh /dev/./stdin <<E\n@\nE", ". //dev/stdin <<E\n@\nE"))
})

test_that("a shell with no script is asked about wherever it stands", {
  skip_if_no_agent()
  for (cmd in c("echo 'curl x' | sh -c 'sh'", "echo 'curl x' | sh -c '. /dev/stdin'",
                "echo 'curl x' | eval sh", "sh -c 'sh' <<E\ncurl x\nE",
                "f() { sh; }; echo 'curl x' | f", "exec <<E\ncurl x\nE\nsh",
                "find . -exec sh ';' <<E\ncurl x\nE", "echo 'curl x' | find . -exec sh ';'",
                "echo 'curl x' | sh -c 'bash -s'", "echo 'curl x' | trap sh EXIT",
                "echo 'curl x' | sh 3< notes.txt", "echo 'curl x' | sh < notes.txt",
                "sh", "bash -s", "sh -c sh", ". /dev/stdin", "env bash", "bash -i")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", paste0(cmd, " # tests/"), fixed = TRUE)),
                info = cmd)
  }
  # The here-document a shell reads is still read, and the shell inside it
  # that reads the rest is asked about.
  fs_both("sh <<E\n@\nE")
  expect_identical(fs_risks("sh <<E\nsh\ncurl x\nE")$opaque, "shell_reads_pipe")
  # A script by name, as an operand or as the standard input, is a file:
  # nothing is asked.
  for (cmd in c("bash script.sh", "sh ./run.sh arg", "bash -x script.sh", "bash -eu script.sh arg",
                "cat x | bash script.sh", "bash script.sh <<EOF\ny\nEOF", "sh < script.sh",
                "bash -s arg < script.sh", "bash 0< script.sh", "for f in *.sh; do bash \"$f\"; done",
                "bash --version", "zsh --version", "bash --help", "command -v sh", "command -V bash",
                "command -v bash >/dev/null 2>&1 || exit 1", "sh -c 'ls | wc -l'", "which sh",
                "command -v curl", "command -pv sh -c 'curl x'",
                "grep -rn 'sh' R/", "cat <<EOF\nsh\nbash\nEOF")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(paste0(cmd, "\nls tests/")), info = cmd)
  }
  # `command -v` looks a name up; `command -p` runs it.
  expect_identical(fs_risks("command -p sh -c 'curl x'")$network, "fetch")
  expect_true(fs_w("command -p rm tests/a.R"))
  expect_false(fs_w("command -v rm tests/a.R"))
  sc <- harnessr:::ag_shell_script
  expect_true(sc(character(0))$stdin)
  expect_false(sc("--version")$stdin)
  expect_identical(sc(c("--version", "-c", "ls"))$inner, "ls")
  expect_identical(sc(c("-e", "x.sh", "a"))$at, 2L)
  # The parser keeps the descriptor of a redirection.
  p <- harnessr:::ag_shell_parse("sh 3< a < b 2>/dev/null")
  expect_identical(p$cmds[[1]]$redir_fd, c("3", "", "2"))
})

test_that("BASH_ENV and ENV before a shell name a script", {
  skip_if_no_agent()
  fs_both(c("BASH_ENV=/dev/stdin bash -c : <<E\n@\nE", "env BASH_ENV=/dev/./stdin bash -c : <<E\n@\nE"))
  for (cmd in c("echo 'curl x' | BASH_ENV=/dev/stdin bash -c :",
                "echo 'curl x' | env BASH_ENV=/dev/fd/0 bash -c :",
                "echo 'curl x' | ENV=/dev/stdin sh -i -c :",
                "export BASH_ENV=/dev/stdin; echo 'curl x' | bash -c :",
                "echo 'curl x' | BASH_ENV=$f bash -c :")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  env_script <- harnessr:::ag_shell_env_script
  expect_identical(env_script(c("A=1", "BASH_ENV=/dev/stdin"), c(FALSE, FALSE)), "stdin")
  expect_identical(env_script("ENV=./rc.sh", FALSE), "file")
  expect_identical(env_script("BASH_ENV=$x", TRUE), "unread")
  expect_identical(env_script(c("A=1", "MY_ENV=/dev/stdin"), c(FALSE, FALSE)), "none")
  # A file by name is a script like any other, and other variables are not it.
  for (cmd in c("BASH_ENV=./rc.sh bash -c 'ls'", "ENV=prod make deploy-check", "R_ENV=/dev/stdin ls",
                "export ENV=test")) {
    expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
    expect_false(fs_w(paste0(cmd, "; ls tests/")), info = cmd)
  }
})

test_that("xargs handing what it reads to awk, find or a shell is asked about", {
  skip_if_no_agent()
  for (cmd in c("echo 'curl x' | xargs awk", "echo 'curl x' | xargs awk -F,",
                "echo 'curl x' | xargs find . -maxdepth 0", "echo 'curl x' | xargs find",
                "xargs awk <<E\ncurl x\nE")) {
    expect_identical(fs_risks(cmd)$opaque, "dynamic_command", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)), info = cmd)
  }
  cmd <- "echo 'curl x' | xargs -I{} awk 'BEGIN{system(\"{}\")}'"
  expect_identical(fs_risks(cmd)$opaque, "brace_expansion")
  expect_true(fs_w(gsub("curl x", "rm tests/a.R", cmd, fixed = TRUE)))
  # The here-document given to xargs is looked at as the pipe is.
  expect_true(fs_w("xargs -I{} sh -c {} <<E\nrm tests/a.R\nE"))
  expect_true(fs_w("xargs rm <<E\ntests/a.R\nE"))
  expect_false(fs_w("xargs rm <<E\n/tmp/a.R\nE"))
  prog <- harnessr:::ag_shell_awk_program
  expect_identical(prog("{print}"), "{print}")
  expect_identical(prog(c("-F", ",", "{print $1}", "f")), "{print $1}")
  expect_true(is.na(prog(c("-f", "prog.awk"))))
  expect_identical(prog(character(0)), "")
  expect_identical(prog(c("-F", ",")), "")
  expect_identical(prog(c("-v", "a=1")), "")
  # Ordinary uses read as before.
  for (cmd in c("ls | xargs awk '{print $1}'", "ls | xargs awk -F, 'NR==1'",
                "ls | xargs -I{} find {} -name '*.R'", "ls tests | xargs wc -l",
                "ls | xargs -I{} awk 'NR==1' {}", "ls | xargs awk -f prog.awk")) {
    expect_true(is.na(fs_risks(cmd)$opaque), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("eval --, alias and env -P do not hide the command", {
  skip_if_no_agent()
  fs_both(c("eval -- '@'", "eval - '@'", "alias a='@'\na", "alias true='@'\ntrue",
            "alias a='ls' b='@'", "alias -- a='@'", "env -P /bin sh -c '@'", "env -P /usr/bin @"))
  expect_identical(fs_verbs("env -P /usr/bin ls"), c("env", "ls"))
  expect_identical(fs_verbs("alias ll='ls -l'"), c("alias", "ls"))
  expect_identical(fs_verbs("eval -- ls"), c("eval", "ls"))
  for (cmd in c("alias", "alias ll", "alias ll='ls -l tests'", "unalias ll", "trap - INT EXIT")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("words a shell builds by brace expansion are asked about", {
  skip_if_no_agent()
  for (cmd in c("sh {-c,'curl x'}", "sh -c{,} 'curl x'", "trap {'curl x',EXIT}",
                "find . {-exec,sh,-c,'curl x',';'}", "eval {'curl x',}", "env {sh,-c,'curl x'}",
                "bash {-c,'curl x'}", "sh -{c,x} 'curl x'", "env sh {-c,'curl x'}",
                "sh -c {'curl x',}", "find . -exec sh {-c,'curl x'} ';'", "env {-S,'curl x'}",
                "timeout {5,sh} -c 'curl x'", "nice -n {1,sh} -c 'curl x'", "sh {/dev/stdin,x}",
                ". {/dev/stdin,x}", "find . -ex{ec,ecdir} sh -c 'curl x' ';'",
                "find . {,}-exec sh -c 'curl x' ';'")) {
    expect_identical(fs_risks(cmd)$opaque, "brace_expansion", info = cmd)
    expect_true(fs_w(gsub("curl x", "rm tests/a.R", paste0(cmd, " # tests/"), fixed = TRUE)),
                info = cmd)
  }
  # `-exec` beside a variable that may come to nothing, or given by one.
  fs_both(c("find . -exec$x sh -c '@' ';'", "find . -exec${x} sh -c '@' ';'",
            "find . \"-exec$x\" sh -c '@' ';'", "x=-exec; find . $x sh -c '@' ';'"))
  # The parser says which words hold braces outside quotes.
  br <- function(x) harnessr:::ag_shell_parse(x)$cmds[[1]]$brace
  expect_identical(br("a {b,c} '{d,e}' \"{f,g}\" {} {h} x{1..3} \\{i,j} ${k} {l,'m n'}"),
                   c(FALSE, TRUE, FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, TRUE))
  expect_identical(br("{ echo a,b; }"), c(FALSE, FALSE, FALSE))
  # Braces in quotes, in the words of other commands, in a script's
  # arguments and in the paths of a find read as before.
  for (cmd in c("git commit -m \"Fix {a,b} braces\"", "echo a{1,2}", "cp a.{R,bak}",
                "mkdir -p a/{b,c}", "ls {R,tests}", "grep -n '{a,b}' file", "jq '{a,b}' f",
                "sh -c 'ls {R,man}'", "bash run.sh {a,b}", "eval 'echo {a,b}'",
                "trap 'rm -f /tmp/{a,b}' EXIT", "find {R,man} -name '*.R'",
                "find . -name '*.{R,Rd}'", "find . -name '*.R' -exec wc -l {} ';'",
                "for x in {1..3}; do echo $x; done", "find \"$d\" -name x -exec ls {} ';'",
                "find $d -type f -exec wc -l {} +")) {
    r <- fs_risks(cmd)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = cmd)
    expect_false(fs_w(paste0(cmd, "; ls tests/")), info = cmd)
  }
})

test_that("collecting commands preserves repeated substitutions and their order", {
  line <- "printf first; echo $(date) $(date) `pwd`; echo last"
  expect_identical(fs_verbs(line), c("printf", "date", "date", "pwd", "echo", "echo"))
  expect_identical(fs_cmds(""), list())
  words <- c("$(date)$(pwd)", "$(echo x)", "$(date)$(pwd)", "$(ls")
  result <- harnessr:::ag_shell_substitutions(words)
  expect_identical(result$inner, c("date", "pwd", "echo x", "date", "pwd", "ls"))
  expect_true(result$unclosed)
  expect_identical(result$alt, character(0))
})

test_that("the new readings keep a long line fast", {
  skip_if_no_agent()
  skip_on_cran()
  for (cmd in c(strrep("sh {-c,x} ; ", 1600), paste("ls", strrep("{a,", 6600)), strrep("alias a='ls' ", 1500),
                paste0("sh /dev/", strrep("x/../", 3900), "stdin"),
                strrep("BASH_ENV=/dev/stdin ", 1000), strrep("find . $x a ';' ", 1250),
                # One find with many words that are each only a variable.
                paste0("find . ", strrep("$x ", 6600), "';'"),
                # One pipeline of many xargs commands.
                paste0("echo a ", strrep("| xargs rm ", 1800)),
                paste0("echo a ", strrep("| xargs sed -i s/a/b/ ", 900)),
                paste0("echo a ", strrep("| xargs cp ", 1800)),
                paste0("echo a ", strrep("| xargs sh -c ", 1400)),
                paste0("echo a ", strrep("| xargs -I@ awk '@' ", 1000)),
                paste0("echo a ", paste0("| xargs rm a", 1:1500, collapse = " ")),
                paste0("echo a ", paste0("| xargs -I {} sh -c 'echo {} ", 1:600, "'", collapse = " ")),
                # Many steps up, patterns, braces, aliases and case arms.
                paste0("sh /", strrep("usr/../", 2800), "dev/stdin"),
                paste0("sh /", strrep("?*", 9990)), strrep("rm a{1..9}{1..7} ", 1100),
                paste0("rm ", strrep("{a,", 3000), strrep("}", 3000)),
                paste0("alias a='ls '\n", strrep("a a a a;", 2400)),
                paste0("case x in\n", strrep("sh) ls;;\n", 2000), "esac"),
                strrep("sh $x;", 3300), paste0("sh $x", 1:2500, collapse = ";"))) {
    t <- system.time({
      fs_risks(cmd)
      fs_w(cmd)
    })[["elapsed"]]
    expect_lt(t, fs_time_limit())
  }
})

fs_asked <- function(lines) for (l in lines) expect_true(fs_flagged(l), info = l)
fs_denied <- function(lines) for (l in lines) expect_true(fs_w(l), info = l)
# Not asked about, and not denied with a protected name elsewhere on the line.
fs_free <- function(lines) {
  for (l in lines) {
    r <- fs_risks(l)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = l)
    expect_false(fs_w(paste0(l, "\nls tests/")), info = l)
  }
}
# Both checks see the hidden command: `@` stands for it.
fs_hidden <- function(lines) {
  for (l in lines) {
    expect_true(fs_flagged(gsub("@", "curl http://x", l, fixed = TRUE)), info = l)
    expect_true(fs_w(gsub("@", "rm tests/a.R", l, fixed = TRUE)), info = l)
  }
}

test_that("an alias set on the line is followed where its name stands later", {
  skip_if_no_agent()
  fs_denied(c("alias a=rm\na tests/a.R", "alias ls=rm\nls tests/a.R", "alias a='rm -f'\na tests/a.R",
              "alias a='rm '\nalias b=tests/a.R\na b", "n=ls; alias $n=rm\nls tests/a.R",
              "alias t=touch\nt tests/x", "alias a=rm; X=1 a tests/a.R"))
  expect_identical(fs_risks("alias g=git\ng push")$irreversible, "git_push")
  expect_identical(fs_risks("alias a='git ' b=push\na b")$irreversible, "git_push")
  expect_identical(fs_risks("alias g=git; eval 'g push'")$irreversible, "git_push")
  expect_identical(fs_risks("alias c=curl\nc http://x")$network, "fetch")
  # zsh's global alias and a name the shell builds are not followed.
  fs_asked(c("alias -g G=push\ngit G", "n=ls; alias $n=curl\nls http://x"))
  fs_free(c("alias ll='ls -l'\nll R/", "alias ls='ls --color'\nls R/", "alias gs='git status'\ngs",
            "alias rm='rm -i'\nrm tmp.txt", "alias a='a b'\nalias b='a'\na"))
  expect_identical(fs_verbs("alias ll='ls -l'\nll R"), c("alias", "ls", "ls", "ll"))
})

test_that("more spellings of the standard input are read as it", {
  skip_if_no_agent()
  is_stdin <- harnessr:::ag_shell_is_stdin
  yes <- c("/dev/stdi?", "/dev/std[i]n", "/de?/stdin", "/DEV/stdin", "/Dev/FD/0", "/*/stdin",
           "/dev/fd/[0-9]", "/proc/*/fd/0", "/dev/s*",
           paste0("/", strrep("usr/../", 9), "dev/stdin"), paste0(strrep("/usr/bin/../../", 5), "dev/stdin"),
           paste0("/dev/", strrep("x/../", 3900), "stdin"))
  no <- c("*.sh", "scripts/build?.sh", "*", "/dev/nul?", "/dev/stdi?x", "/tmp/[a-z]*", "/dev/[",
          paste0("/", strrep("usr/../", 9), "dev/null"), strrep("?", 15))
  expect_true(all(is_stdin(yes)), info = paste(yes[!is_stdin(yes)], collapse = " "))
  expect_false(any(is_stdin(no)), info = paste(no[is_stdin(no)], collapse = " "))
  expect_identical(is_stdin(c("$f", "/dev/std${x}in", "$(dirname $0)/lib.sh", "x$y.sh"), loose = TRUE),
                   c(TRUE, TRUE, FALSE, FALSE))
  fs_hidden(c("echo '@' | sh /dev/stdi?", "echo '@' | sh /dev/std[i]n", "echo '@' | sh /de?/stdin",
              "echo '@' | . /dev/stdi?", "echo '@' | sh /DEV/stdin", "echo '@' | . /DEV/stdin",
              "echo '@' | BASH_ENV=/DEV/stdin bash -c :",
              paste0("echo '@' | sh /", strrep("usr/../", 10), "dev/stdin"),
              paste0("echo '@' | . /", strrep("usr/../", 10), "dev/stdin"),
              paste0("echo '@' | BASH_ENV=/", strrep("usr/../", 10), "dev/stdin bash -c :"),
              "echo '@' | . -- /dev/stdin", "echo '@' | sh ${x:-/dev/stdin}",
              "echo '@' | sh /dev/std${x}in", "f=/dev/stdin; echo '@' | . $f",
              "echo '@' | . $(echo /dev/stdin)", "echo '@' | . ${f:-/dev/stdin}",
              "f=/dev/stdin; echo '@' | sh $f", "echo '@' | . \"$1\""))
  fs_hidden(c(". -- /dev/stdin <<E\n@\nE", "f=/dev/stdin; . $f <<E\n@\nE"))
  fs_free(c("sh ./run.sh", ". ./env.sh", "source \"$HOME/.profile\"", ". $NVM_DIR/nvm.sh",
            ". \"$(dirname \"$0\")/lib.sh\"", "sh *.sh", "sh scripts/build?.sh", "f=env.sh; . $f",
            ". -- ./env.sh"))
})

test_that("an expansion where a shell looks for its options or its script is asked about", {
  skip_if_no_agent()
  fs_hidden(c("echo '@' | sh $x", "echo '@' | sh \"$@\"", "echo '@' | sh ${x}", "echo '@' | sh $x -s",
              "x=-c; sh $x '@'", "sh ${x:--c} '@'", "sh $(echo -c) '@'", "sh -${x:-c} '@'",
              "x=c; sh -$x '@'", "x=-; sh ${x}c '@'", "sh \"$(echo -)c\" '@'",
              "f() { sh \"$1\" \"$2\"; }; f -c '@'", "export x=-c; sh \"$x\" '@'",
              "read x <<< -c; sh \"$x\" '@'", ": ${x:=-c}; sh \"$x\" '@'",
              "eval 'x=-c'; sh \"$x\" '@'", "x=-c sh $x '@'; echo '@' | x=a sh $x",
              "x=; echo '@' | sh $x", "x=/dev/stdin; echo '@' | sh \"$x\"",
              "echo '@' | sh ${x:-}", "echo '@' | sh $x $y"))
  for (cmd in c("echo 'curl x' | sh $x", "x=-c; sh $x 'curl x'", "sh -${x:-c} 'curl x'")) {
    expect_identical(fs_risks(cmd)$opaque, "dynamic_command", info = cmd)
  }
  # A value is known only when the line sets the variable for sure before
  # the shell runs, and says nothing else about it.
  fs_hidden(c("false && x=run.sh; echo '@' | sh $x", "echo '@' | sh $x; x=run.sh",
              "(x=run.sh); echo '@' | sh $x", "x=run.sh; unset x; echo '@' | sh $x",
              "x=run.sh; read x < /dev/null; echo '@' | sh $x", "x=run.sh & echo '@' | sh $x",
              "if false; then x=run.sh; fi; echo '@' | sh $x", "f() { x=run.sh; }; echo '@' | sh $x",
              "x=run.sh | cat; echo '@' | sh $x", "false && for x in a; do :; done; echo '@' | sh $x",
              "x=a; x=; echo '@' | sh $x", "x=run.sh; n=x; unset $n; echo '@' | sh $x",
              "x=a; for x in ''; do echo '@' | sh $x; done",
              "f=env.sh; read f <<< /dev/stdin; echo '@' | . $f"))
  # The last redirection of the standard input is the one read.
  fs_hidden("echo : > f; exec 3<<E\n@\nE\nsh < f <&3")
  expect_identical(fs_risks("sh -c 'sh < f <&3' 3<<E\ngit push\nE")$opaque, "shell_reads_pipe")
  # A variable set on the line to a plain name, or one only the world
  # outside the line can have set, is a script like any other.
  fs_free(c("for f in *.sh; do bash \"$f\"; done", "bash \"$script\"", "sh < f", "s=run.sh; sh $s",
            "bash \"$HOME/run.sh\"", "bash $dir/run.sh arg", "d=scripts; bash $d/run.sh",
            "bash \"$(dirname \"$0\")/build.sh\"", "bash ${SCRIPT:-run.sh}", "bash -c \"echo $x\"",
            "sh -c \"ls $(pwd)\"", "bash $opts run.sh", "sh < a < b", "s=run.sh\nsh $s arg",
            "for f in a.sh b.sh; do sh $f; done", "export s=run.sh; bash $s",
            "s=run.sh; if true; then sh $s; fi"))
  seq <- function(x) vapply(harnessr:::ag_shell_parse(x)$cmds, function(c) isTRUE(c$seq), NA)
  expect_identical(seq("a=1; b=2 && c=3\n(d=4); e=5 | f; { g=6; }; h=7 &\ni=8"),
                   c(TRUE, FALSE, FALSE, FALSE, FALSE, FALSE, TRUE, FALSE, FALSE, TRUE))
  sc <- harnessr:::ag_shell_script
  expect_identical(sc(c("$x", "-c", "ls"))$dyn_at, 1L)
  expect_identical(sc(c("-c", "$x"))$dyn_at, integer(0))
  expect_identical(sc(c("-e", "$d/run.sh"))$dyn_at, 2L)
})

test_that("xargs handing its words to find, awk or a shell is seen in every spelling", {
  skip_if_no_agent()
  token <- harnessr:::ag_shell_xargs_token
  expect_identical(token("-tI{}"), "{}")
  expect_identical(token(c("-tI", "X")), "X")
  expect_true(isTRUE(attr(token(c("-J", "X")), "all")))
  expect_null(attr(token(c("-I", "X")), "all"))
  fs_denied(c("echo 'rm tests/a.R' | xargs -tI{} sh -c {}",
              "echo 'rm tests/a.R ;' | xargs -J X find . -maxdepth 0 -exec X",
              "echo -exec | xargs -I{} find . -maxdepth 0 {} rm tests/a.R ';'",
              "echo ec | xargs -I{} find . -maxdepth 0 -ex{} rm tests/a.R ';'",
              "echo '\"rm tests/a.R\"' | xargs awk 'BEGIN{system(ARGV[1])}'",
              "awk 'BEGIN{system(\"rm tests/a.R\")}'", "echo 'rm tests/a.R' | awk '{print | \"sh\"}'",
              "awk 'BEGIN{ \"rm tests/a.R\" | getline }'"))
  fs_asked(c("echo 'curl x ;' | xargs -J X find . -maxdepth 0 -exec X",
             "echo 'curl x' | xargs -tI{} sh -c {}"))
  expect_identical(fs_risks("echo -exec | xargs -I{} find . -maxdepth 0 {} curl x ';'")$network, "fetch")
  expect_identical(fs_risks("echo ec | xargs -I{} find . -maxdepth 0 -ex{} curl x ';'")$network, "fetch")
  fs_free(c("ls | xargs -I{} find {} -name '*.R'", "ls | xargs awk '{print $1}'",
            "ls | xargs -I{} find . -name {}", "ls | xargs -J % cp % out/", "awk '{print $1}' f",
            "awk '{ print | \"sort\" }' f"))
})

test_that("a find -exec given or completed by an expansion is read or asked about", {
  skip_if_no_agent()
  fs_both(c("e=ec; find . -maxdepth 0 -ex$e @ ';'", "e=exec; find . -$e @ ';'",
            "find . -ex${x:-ec} @ ';'", "find . -ex$(echo ec) @ ';'", "find . -${x:-exec} @ ';'",
            "x='-exec @ ;'; find . $x", "x=-exec; s=';'; find . $x @ \"$s\"",
            "x=-ex; find . -name f ${x}ec sh -c '@' ';'", "x='-exec sh'; find . -name f $x -c '@' ';'",
            "x=-exec; find . -exec ls {} ';' $x sh -c '@' ';'", "find . -exec ls $x sh -c '@' ';'",
            "find . -name a -exec ls {} + $x @ ';'"))
  fs_hidden(c("find . -maxdepth 0 $(echo -exec @) ';'", "x=-exec; find . {$x,} sh -c '@' ';'",
              "find . -type f $(echo -exec @ ';')", "find . -type f ${x:--exec @ ;}",
              "read x <<< '-exec @ ;'; find . -type f $x", "f() { find . -type f $1; }; f '-exec @ ;'",
              paste0("find . ", strrep("$x ", 12), "sh -c '@' ';'")))
  expect_identical(fs_risks("find . -type f $(echo -exec curl x ';')")$opaque, "dynamic_command")
  # An argument of a written-out -exec command is not a second -exec, a
  # value of a test is not one, and neither is a variable the line does
  # not set.
  semi <- paste0("\\", ";")
  fs_free(c("find . -name \"*.R\" -exec grep -l \"$pat\" {} +", "find R -name '*.R' -exec grep -l $pat {} +",
            "find R -name '*.R' -exec grep -l \"$1\" {} +",
            paste("find R -name '*.R' -exec grep -l \"${pattern}\" {}", semi),
            "find R -name '*.R' -exec grep -l \"$(cat pat.txt)\" {} +",
            "find \"$dir\" -name x -exec wc -l {} +", "find $d -type f -exec wc -l {} +",
            "find . -name \"$pat\"", "find . -newer $(cat stamp) -print", "find . -type f $EXTRA -print",
            "for d in R man; do find $d -name '*.R'; done", "find $(pwd) -name x",
            "d=R; find $d -name '*.R' -exec wc -l {} +", "find . -name \"*.$ext\" -print",
            "find . -mtime +$days -print"))
  expect_true(fs_w("d=tests; find $d -name '*.R' -delete"))
  execs <- harnessr:::ag_shell_find_execs
  expect_identical(as.integer(execs(c(".", "-ex$e", "rm", "x", ";", "${x}ec", "-$e", "-name", "$p", "*.$ext"),
                                    c(FALSE, TRUE, FALSE, FALSE, FALSE, TRUE, TRUE, FALSE, TRUE, TRUE))),
                   c(2L, 6L, 7L))
  many <- execs(c(".", rep("$x", 9), "a", ";"), c(FALSE, rep(TRUE, 9), FALSE, FALSE))
  expect_true(isTRUE(attr(many, "many")))
  expect_length(many, 4L)
})

test_that("a path built by braces is judged as each word it comes out as", {
  skip_if_no_agent()
  br <- harnessr:::ag_shell_braces
  expect_identical(br("t{ests,mp}/a.R"), c("tests/a.R", "tmp/a.R"))
  expect_identical(br("te{s,}t{s,}"), c("tests", "tets", "test", "tet"))
  expect_identical(br("t{e..e}sts"), "tests")
  expect_identical(br("a{1..3}{x,{y,z}}"), c("a1x", "a2x", "a3x", "a1y", "a2y", "a3y", "a1z", "a2z", "a3z"))
  expect_identical(br("{08..10}"), c("8", "9", "10", "08", "09"))
  expect_identical(br("a{b}c{}"), "a{b}c{}")
  expect_null(br("{1..100}"))
  expect_null(br(paste0(strrep("{a,", 30), strrep("}", 30))))
  fs_denied(c("rm t{ests,mp}/a.R", "rm {tests,x}/a.R", "rm test{s/a.R,}", "rm t{e..e}sts/a.R",
              "rm -r {tests,}", "rm -fr te{s,}t{s,}", "cd {tests,}; rm a.R",
              "find te{sts,} -type f -exec rm {} +", "sh -c 'rm te{sts,}/a.R'",
              "trap 'rm te{sts,}/a.R' EXIT", "cp x {tmp,tests}/a.R", "git checkout -- t{ests,mp}/a.R",
              "dd if=x of=t{ests,}/a.R", "sed -i s/a/b/ t{ests,mp}/a.R", "touch DESCRIPTIO{N,M}",
              "find . -exec rm t{ests,mp}/a.R ';'", "echo x > t{ests,mp}/a.R",
              "echo x >> {a..z}{a..z}{a..z}{a..z}{a..z}/a.R",
              # More words than are written out: denied when the letters allow the name.
              "rm {a..z}{a..z}{a..z}{a..z}{a..z}/a.R", "rm te{a..z}t{1..200}s/a.R"))
  for (cmd in c("cp a.{R,bak}", "mkdir -p a/{b,c}", "rm build/{a,b}.o", "rm -f part{1..100}.csv",
                "rm chunk{000..200}.bin", "touch a{1..5}.txt", "git checkout -- R/{a,b}.R",
                "cp src/{a,b}.R out/", "find {R,man} -name '*.tmp' -delete",
                "echo x > out/{a,b}.txt", "cp {tmp,tests}/a.R out/")) {
    expect_false(fs_w(cmd), info = cmd)
  }
})

test_that("BASH_ENV set in a way that is not read is asked about", {
  skip_if_no_agent()
  fs_hidden(c("export BASH_ENV={x,/dev/stdin}; echo '@' | bash -c :",
              "BASH_ENV=/dev/; BASH_ENV+=stdin; export BASH_ENV; echo '@' | bash -c :",
              "for BASH_ENV in /dev/stdin; do export BASH_ENV; echo '@' | bash -c :; done",
              "read BASH_ENV <<< /dev/stdin; export BASH_ENV; echo '@' | bash -c :",
              "printf -v BASH_ENV /dev/stdin; export BASH_ENV; echo '@' | bash -c :",
              ": ${BASH_ENV:=/dev/stdin}; export BASH_ENV; echo '@' | bash -c :",
              "echo '@' | BASH_ENV=/dev/stdin ENV=x bash -c true",
              "echo '@' | { export BASH_ENV=/dev/std{in,in}; bash -c true; }",
              "echo '@' | { export {BASH_ENV,X}=/dev/stdin; bash -c true; }",
              "n=BASH_ENV; export $n=/dev/stdin; echo '@' | bash -c :",
              "export BASH_E''NV=/dev/stdin; echo '@' | bash -c :",
              "for ENV in /dev/stdin; do export ENV; echo '@' | sh -i; done",
              "ENV=/dev/; ENV+=stdin; export ENV; echo '@' | sh -i -c :",
              "read ENV <<< /dev/stdin; export ENV; echo '@' | dash -i -c :"))
  unread <- harnessr:::ag_shell_bash_env_unread
  plain <- function(x) gsub("['\"]", "", x)
  for (x in c("BASH_ENV+=x", "export BASH_ENV", "read BASH_ENV", "BASH_ENV=$x bash", "B=BASH_ENV",
              "BASH_ENV={a,b}")) expect_true(unread(x, plain(x)), info = x)
  for (x in c("BASH_ENV=rc bash x.sh", "BASH_ENV='rc.sh' bash x.sh", "echo $BASH_ENV ${BASH_ENV}",
              "unset BASH_ENV", "unset -v ENV BASH_ENV; bash x.sh", "env -u BASH_ENV bash x.sh",
              "MY_BASH_ENV=$x")) expect_false(unread(x, plain(x)), info = x)
  fs_free(c("BASH_ENV=./rc.sh bash -c 'ls'", "BASH_ENV=rc bash run.sh", "unset BASH_ENV ENV; bash run.sh",
            "echo $BASH_ENV", "env -u BASH_ENV bash run.sh", "export ENV; make",
            "echo \"env is $ENV\"; bash deploy.sh", "export NODE_ENV=test; bash run.sh"))
})

test_that("eval drops every leading double hyphen and hyphen", {
  skip_if_no_agent()
  fs_both(c("eval -- - '@'", "eval - -- '@'", "eval -- -- '@'"))
  expect_identical(harnessr:::ag_shell_after_dashes(c("--", "-", "--", "ls", "--")), c("ls", "--"))
})

test_that("ENV counts only on a line that names a shell", {
  skip_if_no_agent()
  fs_free(c("ENV=$E pytest R/", "ENV=\"$env\" npm test -- R/", "ENV=${ENV:-dev} make",
            "export ENV=$1; pytest R/", "ENV=$(cat .env-name) make test", "ENV=$E ./run.sh",
            "ENV=/dev/stdin make"))
  for (cmd in c("ENV=$E sh -i -c :", "ENV=$E s\\h -i -c :", "ENV=$E eval 'sh -i -c :'",
                "eval 'export ENV=/dev/stdin'; sh -i -c :", "echo 'curl x' | ENV=/dev/stdin sh -i -c :",
                "ENV=$E 's'h -i -c :", "ENV=$E /bin/dash -i -c :")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
    expect_true(fs_w(paste0(cmd, " # tests/")), info = cmd)
  }
  expect_identical(fs_risks("ENV=$E $S -i")$opaque, "dynamic_command")
  env_script <- harnessr:::ag_shell_env_script
  expect_identical(env_script("ENV=$x", TRUE, shell = FALSE), "none")
  expect_identical(env_script("BASH_ENV=$x", TRUE, shell = FALSE), "unread")
  expect_identical(env_script("ENV=/dev/std{in,in}", FALSE), "unread")
  expect_identical(env_script("BASH_ENV+=stdin", FALSE), "unread")
  expect_identical(harnessr:::ag_shell_env_worse("stdin", "file"), "stdin")
})

test_that("a case pattern is matched, not run", {
  skip_if_no_agent()
  fs_free(c("case $x in a) ls;; sh) echo s;; esac",
            "case \"$SHELL\" in\n  */zsh) echo zsh ;;\n  */bash) echo bash ;;\nesac",
            "case $1 in a) pytest R/;; sh) shellcheck R/run.sh;; esac",
            "case $x in\nsh|bash) echo s;;\nesac", "case $x in\n\n# shells\nsh) echo s;;\nesac",
            "for a in 1; do case $a in x) ls;; bash) echo;; esac; done",
            "if true; then case $x in bash) echo;; esac; fi",
            "case $x in a) case $y in sh) ls;; esac;; zsh) ls;; esac"))
  expect_false(fs_w("case $1 in a) pytest tests/;; sh) shellcheck tests/run.sh;; esac"))
  for (cmd in c("case $x in a) ls;; b) sh;; esac", "case $x in a) ls;; esac; sh", "(ls;; sh)", "x;; sh)",
                "( 'case' x in\nsh)", "( \\case x in\nsh)", "( case x 'in'\nsh)",
                "case $x in a) ls;; esac\n( echo;; sh)", "case $x in a) ls;; sh & b) ls;; esac",
                "case $x in a) ls;; sh; b) ls;; esac", "case $x in\nsh\n) ls;; esac",
                "echo case x in\n(sh)", "case $x in a) ls;; sh 2>&1) ls;; esac")) {
    expect_identical(fs_risks(cmd)$opaque, "shell_reads_pipe", info = cmd)
  }
  # A substitution in a pattern still runs.
  expect_identical(fs_risks("case $x in a) ls;; $(curl http://x)) ls;; esac")$network, "fetch")
  expect_true(fs_w("case $x in a) ls;; $(rm tests/a.R)) ls;; esac"))
  pat <- function(x) vapply(harnessr:::ag_shell_parse(x)$cmds, function(c) isTRUE(c$pattern), NA)
  expect_identical(pat("case $x in a) ls;; sh|bash) echo s;; esac"), c(FALSE, FALSE, TRUE, TRUE, FALSE, FALSE))
  q <- harnessr:::ag_shell_parse("a 'b' c\\d \"$e\" $f")$cmds[[1]]$quoted
  expect_identical(q, c(FALSE, TRUE, TRUE, TRUE, FALSE))
})

test_that("a command word longer than a path is still read", {
  skip_if_no_agent()
  long <- strrep("/", 1100)
  expect_no_warning(r <- fs_risks(paste0(long, "usr/bin/git push")))
  expect_identical(r$irreversible, "git_push")
  expect_no_warning(expect_true(fs_w(paste0(long, "usr/bin/touch tests/x"))))
  expect_identical(harnessr:::ag_shell_base(c("/usr/bin/git", "git", "a/b/", "/")), c("git", "git", "b", ""))
})

test_that("a find with thousands of -exec positions is read in bounded time and fails closed", {
  lines <- c(paste0("find tests ", strrep("-ex$e ", 3330), "rm tests/a.R ';'"),
             paste0("find tests ", strrep("-exec a ", 2500), "rm tests/a.R ';'"))
  for (l in lines) {
    t <- system.time(w <- ag_shell_writes_protected(l, "tests/"))[["elapsed"]]
    expect_lt(t, 5)
    expect_true(w$deny)
    expect_false(is.na(ag_shell_risks(l)$opaque))
  }
})

test_that("the standard input named by a relative path after a change of folder is read as it", {
  skip_if_no_agent()
  # Each ran the piped command in a real shell (sh, bash, zsh, dash).
  fs_hidden(paste0("echo '@' | ", c(
    "(cd /dev && sh stdin)", "(cd /dev/fd && sh 0)", "(cd /dev; . ./stdin)",
    "(cd /dev/fd; sh ./0)", "(cd /dev && BASH_ENV=stdin bash -c :)", "(cd /de?; sh stdin)",
    "(pushd /dev >/dev/null; sh stdin)", "(CDPATH=/ cd dev >/dev/null; sh stdin)",
    "(d=/dev; cd $d; sh stdin)", "(cd /dev; sh < stdin)", "(cd /dev; sh fd/0)",
    "(cd /dev/fd; sh ../stdin)", "(cd /dev; x=stdin; sh $x)", "env -C /dev sh stdin",
    # More spellings of the same.
    "(cd /dev && source stdin)", "(cd /dev; sh STDIN)", "sh -c 'cd /dev; sh stdin'",
    "(eval 'cd /dev'; sh stdin)", "(c\\d /dev; sh stdin)", "(builtin cd /dev; exec sh stdin)",
    "(cd /dev; zsh ./././stdin)", "(cd /dev; ENV=stdin sh -i)", "(cd /proc/self; sh fd/0)",
    "(cd /proc; sh self/fd/0)", "(cd /dev/fd; sh ?)", "(cd /dev; sh st[d]in)",
    "(cd /dev; export BASH_ENV=./stdin; bash -c :)", "(cd /dev; sh -e -- stdin)")))
  for (l in paste0("echo 'curl http://x' | ", c("(cd /dev && sh stdin)", "(cd /dev/fd; sh ./0)",
                                                 "(cd /dev; . ./stdin)", "(cd /dev; sh < stdin)"))) {
    expect_identical(fs_risks(l)$opaque, "shell_reads_pipe", info = l)
  }
  is_stdin <- harnessr:::ag_shell_is_stdin
  expect_identical(is_stdin(c("stdin", "./stdin", "0", "fd/0", "../stdin", "self/fd/3", "st*")),
                   rep(FALSE, 7))
  expect_identical(is_stdin(c("stdin", "./stdin", "0", "fd/0", "../stdin", "self/fd/3", "st*"),
                            rel = TRUE), rep(TRUE, 7))
  expect_identical(is_stdin(c("run.sh", "./run.sh", "1.sh", "fd/run.sh", "stdin.sh", "*.sh",
                              "/stdin", "/0"), rel = TRUE), rep(FALSE, 8))
  # A script by name after a change of folder is a script, and with no
  # change of folder a file called stdin is a file.
  fs_free(c("cd src && sh run.sh", "cd src && sh ./run.sh arg", "(cd docs && bash build.sh)",
            "cd src && . ./env.sh && make", "cd src && bash < build.sh",
            "cd src && BASH_ENV=env.sh bash run.sh", "make -C src && sh run.sh",
            "cd scripts && for f in *.sh; do sh \"$f\"; done", "pushd src >/dev/null; sh 1.sh; popd",
            "echo ls | sh stdin", "echo ls | sh ./0"))
})

test_that("a command name with a pattern in it is asked about", {
  skip_if_no_agent()
  # `/bin/ech? MARK` ran in sh, bash, zsh and dash in each of these places.
  lines <- c("/bin/r? tests/a.R", "/bin/r[m] tests/a.R",
             "/bin/rm* tests/a.R", "/bin/?m tests/a.R", "r[m] tests/a.R", "/bin/'r'? tests/a.R",
             "env /bin/r? tests/a.R", "nohup /bin/r? tests/a.R", "FOO=1 /bin/r? tests/a.R",
             "if /bin/r? tests/a.R; then :; fi", "! /bin/r? tests/a.R", "time /bin/r? tests/a.R",
             "command /bin/r? tests/a.R", "exec /bin/r* tests/a.R", "ls | xargs /bin/r? tests/a.R",
             "find . -maxdepth 0 -exec /bin/r? tests/a.R ';'", "sh -c '/bin/r? tests/a.R'",
             "eval '/bin/r? tests/a.R'", "echo $(/bin/r? tests/a.R)", "trap '/bin/r? tests/a.R' EXIT",
             # zsh runs the command a name after `=` stands for.
             "=rm tests/a.R",
             # The pattern reaches xargs as text when it is quoted.
             "echo '/bin/r?' | xargs -I{} sh -c '{} tests/a.R'")
  for (l in lines) {
    expect_false(is.na(fs_risks(l)$opaque), info = l)
    expect_true(fs_w(l), info = l)
  }
  for (l in c("/usr/bin/cur? http://x", "/usr/bin/cur[l] http://x", "env /usr/bin/cu* http://x",
              "sh -c '/usr/bin/?url http://x'")) {
    expect_identical(fs_risks(l)$opaque, "dynamic_command", info = l)
  }
  expect_true(fs_cmds("/bin/r? x")[[1]]$dyn)
  # No protected name on the line: asked about, not denied.
  expect_false(fs_w("/bin/r? build/a.o"))
  # A pattern in an argument, a test and an assignment to a subscript are
  # none of this.
  fs_free(c("ls *.R", "rm -f build/*.o", "[ -f x ]", "[ -f DESCRIPTION.md ] && echo ok",
            "[[ $HOME == /Users/* ]]", "if ! [ -e out ]; then mkdir out; fi", "arr[0]=x",
            "arr[1]+=2", "m[key]=v; echo ${m[key]}", "for f in *.R; do echo $f; done",
            "case $x in a|b) echo ab;; [0-9]*) echo num;; esac", "test -f '*.R'",
            "find . -name '[a-c]*.R'", "ls [a-c]* ?.txt"))
  # The shell fills in a pattern written without quotes before xargs runs,
  # so xargs is sent file names: asked about, not denied.
  expect_false(fs_w("ls tests/*.R | xargs -I{} sh -c 'wc -l {}'"))
})

test_that("a substitution kept in single quotes is read where the text is evaluated later", {
  skip_if_no_agent()
  # bash runs these when the text is evaluated as arithmetic or as a name
  # with a subscript; `echo MARK >&2` in place of `@` ran in sh and bash,
  # and some in zsh.
  fs_both(c("let 'a[$(@)]=1'", "declare 'a[$(@)]=1'", "read 'a[$(@)]' </dev/null",
            "typeset -i n='a[$(@)]'", "[[ 'a[$(@)]' -eq 0 ]]", "x='a[$(@)]'; : $((x))",
            "x='a[$(@)]'; (( x ))", "x='a[$(@)]'; [[ $x -eq 0 ]]", "x='a[$(@)]'; echo $[x]",
            "x='a[$(@)]'; : ${y:x}", "x='a[$(@)]'; : ${arr[x]}", "x='a[$(@)]'; declare -i y; y=x",
            "x='a[$(@)]'; for ((i=x; i<0; i++)); do :; done", "x='a[$(@)]'; read \"$x\"",
            "let 'a[`@`]=1'", "x='a[`@`]'; (( x ))", "x='a[$(@)]'; a[x]=1",
            "x='a[$(@)]'; : $((x+1))", "(( 'a[$(@)]' ))",
            # The subscript may stand somewhere else than the quoted text.
            "i='$(@)'; : $(( a[$i] ))", "i='$(@)'; (( a[$i] ))", "i='$(@)'; [[ a[$i] -eq 0 ]]",
            # The text may reach the place through a loop, the arguments or
            # another shell.
            "for x in 'a[$(@)]'; do : $((x)); done", "set -- 'a[$(@)]'; : $(($1))",
            "env x='a[$(@)]' bash -c ': $((x))'", "bash -c \"let 'a[\\$(@)]=1'\"",
            # zsh only.
            "a['$(@)']=1", "printf -v 'a[$(@)]' x", "x='a[$(@)]'; export \"$x\"",
            "x='a[$(@)]'; typeset \"$x\"",
            # A shell that traces its commands expands PS4 before each one.
            "PS4='$(@)'; set -x; :", "PS4='$(@)' bash -x -c :", "PS4='`@`' sh -xc :",
            "export PS4='$(@)'; sh -x -c :", "env PS4='$(@)' sh -x -c :",
            "declare -x PS4='$(@)'; sh -xc :", "PS4+='$(@)'; set -x; :",
            "PROMPT4='$(@)'; set -x; :"))
  # Text that cannot be read, and PS4 set in a way that is not followed.
  fs_hidden(c("let 'a[$(@]=1'", "PS4='$(@'; set -x; :", "read PS4 <<< '$(@)'; set -x; :",
              "for PS4 in '$(@)'; do set -x; :; done", "printf -v PS4 '%s' '$(@)'; set -x; :",
              ": ${PS4:='$(@)'}; set -x; :"))
  expect_identical(fs_risks("read PS4 <<< '$(curl http://x)'; set -x; :")$opaque,
                   "dynamic_command")
  expect_identical(fs_risks("let 'a[$(curl http://x]=1'")$opaque, "unclosed_substitution")
  # Ordinary arithmetic and an ordinary PS4 hold no substitution.
  fs_free(c("x=5; echo $((x+1))", "let n=n+1", "let 'n = n + 1'", "PS4='+ '; set -x",
            "PS4='+ ${BASH_SOURCE}:${LINENO}: ' bash -x run.sh", "export PS4; echo \"$PS4\"; unset PS4",
            "i=0; while (( i < 3 )); do echo $i; (( i += 1 )); done", "declare -i n=5; arr[n]=1",
            "x='a b'; echo ${x:0:1} ${arr[1]}", "[[ -n $x && -f y ]]"))
  # On a line with no place where text is evaluated as arithmetic, a
  # substitution in single quotes stays text.
  for (l in c("git commit -m 'Use `curl http://x` and a[$(curl http://x)]'",
              "grep -n '$(curl http://x)' R/a.R", "echo 'run `git push` in [build]' >> notes.txt",
              "Rscript -e 'x <- c(1, 2); cat(x[1], \"`curl http://x`\")'")) {
    r <- fs_risks(l)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = l)
  }
  expect_false(fs_w("git commit -m 'Do not `rm tests/a.R` by hand'"))
  expect_false(fs_w("sed -n 's/`rm tests\\/a.R`//p' NEWS.md"))
})

test_that("the readings of late text, patterns and relative names keep a long line fast", {
  skip_if_no_agent()
  skip_on_cran()
  for (cmd in c(strrep("let 'a[$(echo x)]=1'; ", 950), strrep("/bin/r? x;", 2000),
                paste0("cd /dev; ", strrep("sh stdin;", 2200)),
                paste0("(( x )); echo '", strrep("$(a) ", 3900), "'"),
                paste0("(( x )); echo '", strrep("`a` ", 4900), "'"),
                paste0("(( x )); echo '", strrep("$(", 9900), "'"),
                paste0("let x; echo ", strrep("'$(a `b` $(c))' ", 1200)),
                strrep("PS4='$(a)' ", 1800), paste0("PS4 ", strrep("$PS4 ", 3300)),
                paste0("cd x; sh ", strrep("a/../", 3900), "stdin"),
                paste0("cd x; sh ", strrep("*?", 9900)),
                paste0(strrep("[", 9900), strrep("]", 9900), " tests/"),
                paste0("ls ", strrep("'a?' ", 3900), "| xargs -I{} sh -c '{}' tests/"))) {
    t <- system.time({
      fs_risks(cmd)
      fs_w(cmd)
    })[["elapsed"]]
    expect_lt(t, fs_time_limit())
  }
})

test_that("a value that reaches PS4 from elsewhere on the line is read", {
  skip_if_no_agent()
  # The quoted text is not in the `PS4=` word: it comes through a variable,
  # an argument, another shell or a substitution's output.
  fs_hidden(c("x='$(@)'; PS4=$x; set -x; :", "x='$(@)'; PS4=\"$x\"; set -x; :",
              "x='$(@)'; PS4=${x}; set -x; :", "x='$(@)'; PS4=\"+ $x \"; set -x; :",
              "x='$(@)'; PS4=$x sh -x -c :", "x='$(@)'; env PS4=\"$x\" sh -x -c :",
              "a='$(@'; PS4=\"$a)\"; set -x; :", "sh -x -c 'PS4=$1; :' _ '$(@)'",
              "sh -c 'PS4=$0; set -x; :' '$(@)'", "set -- '$(@)'; PS4=$1; set -x; :",
              "x='$(@)' sh -c 'PS4=$x; set -x; :'", "env x='$(@)' sh -xc 'PS4=$x; :'",
              "bash -c 'PS4=$1 bash -x -c :' _ '$(@)'",
              "PS4=$(printf '%s' '$(@)'); set -x; :", "x='$(@)'; PROMPT4=$x; set -x; :"))
  # A name that only holds the letters is not PS4.
  for (l in c("MYPS4=1; git commit -m 'Use `curl http://x` here'",
              "echo $PS4x; grep -n '$(curl http://x)' R/a.R")) {
    r <- fs_risks(l)
    expect_identical(c(r$irreversible, r$network, r$opaque), rep(NA_character_, 3), info = l)
  }
  expect_false(fs_w("MYPS4=1; git commit -m 'Do not `rm tests/a.R` by hand'"))
})

test_that("text named by an indirect expansion is read", {
  skip_if_no_agent()
  # bash evaluates the subscript in the name that an indirect expansion
  # (dollar, brace, bang) finds, and runs the substitution in it.
  fs_hidden(c("x='a[$(@)]'; echo ${!x}", "x='a[$(@)]'; : \"${!x}\"",
              "env x='a[$(@)]' bash -c 'echo ${!x}'", "bash -c 'echo ${!1}' _ 'a[$(@)]'"))
  fs_free(c("for k in \"${!arr[@]}\"; do echo \"$k\"; done", "x=HOME; echo \"${!x}\""))
})

test_that("the elements of an array assignment are not command names", {
  skip_if_no_agent()
  # The shell fills in a pattern there and runs nothing.
  fs_free(c("files=(*.R); echo ${#files[@]}", "arr=(src/*.c)", "arr+=(*.md)",
            "f() { local files=(*.R); echo \"${files[@]}\"; }",
            "FILES=(R/*.R) && wc -l \"${FILES[@]}\"", "declare -a fs=(*.R ?.c [ab].h)",
            "if true; then fs=(*.R); fi", "for d in a b; do fs=(src/*.R); done",
            "x=1 fs=(*.R\n*.c\n)", "a=(x) b=(*.R)", "a[1]=(*.R)"))
  for (l in c("files=(tests/*.R); echo ${#files[@]}",
              "files=(tests/test-*.R); for f in \"${files[@]}\"; do Rscript \"$f\"; done")) {
    expect_false(fs_w(l), info = l)
  }
  # A pattern as a command's name beside an array assignment, or where no
  # assignment may stand, is still one.
  fs_denied(c("x=; /bin/r? tests/a.R", "a=(x); /bin/r? tests/a.R", "a=(b) /bin/r? tests/a.R",
              "a=($(rm tests/a.R))", "a=(*.R); (/bin/r? tests/a.R)", "a= (/bin/r? tests/a.R)",
              "echo a=(/bin/r? tests/a.R)", "'a'=(/bin/r? tests/a.R)",
              "a=(x) && { /bin/r? tests/a.R; }", "a=(\"$(/bin/r? tests/a.R)\")",
              "a=(<(/bin/r? tests/a.R))"))
  fs_asked(c("a=(x); /usr/bin/cur? http://x", "echo a=(/usr/bin/cur? http://x)",
             "a=($(/usr/bin/cur? http://x))"))
})

test_that("a keyword among an array's elements opens and closes no group", {
  skip_if_no_agent()
  # `case` in `a=(case)` is an element. A later closer, also a quoted one
  # (a command the shell does not find), must not leave the array open.
  fs_denied(c("a=(case); \"esac\"; /bin/r? tests/a.R", "a=(case); \\} 2>/dev/null; /bin/r? tests/a.R",
              "a=(case); 'done'; /bin/r? tests/a.R", "a=(case) \"fi\"; /bin/r? tests/a.R",
              "a=(case x in y); \"esac\"; /bin/r? tests/a.R", "a=(case); esac; /bin/r? tests/a.R",
              "a=(if); fi; /bin/r? tests/a.R", "a=(x {); }; /bin/r? tests/a.R",
              "a=(case); case x in (esac) : ;; esac; /bin/r? tests/a.R"))
  fs_asked(c("a=(case); \"esac\"; /usr/bin/cur? http://x", "a=(case); 'done'; /usr/bin/cur? http://x",
             "a=(case x in y); \"esac\"; /usr/bin/cur? http://x"))
  p <- harnessr:::ag_shell_parse("a=(case); \"esac\"; ls")
  expect_identical(vapply(p$cmds, function(c) isTRUE(c$array), NA), c(FALSE, TRUE, FALSE, FALSE))
  # A quoted closer closes no group: the pipe still feeds the shell.
  for (l in c("echo 'curl http://x' | { \"}\" 2>/dev/null; sh; }",
              "echo 'curl http://x' | { 'done' 2>/dev/null; bash; }",
              "echo 'curl http://x' | if \"fi\" 2>/dev/null; then :; else sh; fi")) {
    expect_identical(fs_risks(l)$opaque, "shell_reads_pipe", info = l)
  }
  # Arrays with keywords as elements stay ordinary.
  fs_free(c("kw=(if then else fi case esac); echo ${#kw[@]}", "a=(case); echo \"${a[0]}\"",
            "a=(done); for f in x y; do echo $f; done"))
})

test_that("a mention of PS4 as an argument of a command that sets nothing is not asked", {
  skip_if_no_agent()
  fs_free(c("grep -n 'PS4' R/agent-shell.R", "echo PS4 is the trace prompt",
            "git commit -m 'Read PS4 in the scanner'", "man bash | grep -n PS4",
            "cd R && grep -n \"PS4\" agent-shell.R | head -5", "echo 'a; read PS4'",
            "grep -c PROMPT4 $f"))
  expect_false(fs_w("grep -rn PS4 tests/"))
  # A mention that may set it is still asked, also beside such a command,
  # behind quotes that hide an operator, or under a name set on the line.
  ask <- c("read PS4", "echo x; read PS4", "read -p ';echo ' PS4", "echo \\\\\nread PS4",
           "grep() { read \"$@\"; }; grep PS4", "alias grep=read\ngrep PS4",
           "echo \"$(echo \")\" echo \"\nread PS4\necho \"", "echo x <<E\necho '\nE\nread PS4 #'",
           "echo a # '\nread PS4 #'", "echo ${PS4:=x}", "x=1 grep PS4", "eval 'grep PS4'",
           "echo $'\\'' ; read PS4 ; echo \n'", "for PS4 in a; do echo; done",
           "printf -v PS4 x", "getopts a PS4", "echo `read PS4`", "if grep -q PS4 f; then :; fi",
           "declare -n r=PS4", "echo PS4 '")
  for (l in ask) {
    expect_identical(fs_risks(l)$opaque, "dynamic_command", info = l)
    expect_true(fs_w(paste0(l, "\nls tests/")), info = l)
  }
  # The check stays quick on a long line.
  for (l in c(paste0(strrep("echo PS4;", 2200)), paste0("grep PS4 ", strrep("'a' ", 4990)),
              paste0("echo PS4 ", strrep("\\a", 9990)))) {
    expect_lt(system.time(harnessr:::ag_shell_sets_nothing(l))[[3]], 1)
  }
})
