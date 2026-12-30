# test-fix4-agent-policy.R: defects a fourth review found in the reader of
# shell command lines and in the rules that use it.

f4_check <- function(cmd, pol = ag_policy(), ctx = list(root = "/work")) {
  d <- ag_policy_check(pol, list(name = "bash", arguments = list(command = cmd)), ctx)
  if (identical(d$decision, "allow")) "allow" else d$rule
}
f4_all <- function(cmds, want, ...) {
  for (cmd in cmds) expect_identical(f4_check(cmd, ...), want, label = cmd)
}

test_that("a long double-quoted text is read as fast as a single-quoted one", {
  text <- strrep("abcd efgh\n", 4000)
  took <- function(q) system.time(harnessr:::ag_shell_parse(paste0("echo ", q, text, q)))[["elapsed"]]
  # The reading that copied the text at each character took 10 s or more.
  expect_lt(took("\""), max(3, 20 * took("'")))
  # What is read has not changed.
  p <- harnessr:::ag_shell_parse("echo \"a $HOME `id` $(date) \\\"q\\\" b\" $'a\\tb\\x41' \"\" x")
  expect_identical(p$cmds[[1]]$words, c("echo", "a $HOME `id` $(date) \"q\" b", "a\tb\\x41", "", "x"))
})

test_that("awk strings that hold a bar are not commands, and real pipes still are", {
  f4_all(c("awk '{print $1 \"|\" $2 \"|\" $3}' f", "awk '{print \"| \" $1 \" |\"}' f",
           "awk 'BEGIN{FS=\"|\"} $1==\"a\" {print $2}' f",
           "awk '/foo/ {print $1 \"|\" $2/2 \"|\" $3}' f"), "allow")
  f4_all(c("awk '{print $1 \"|\" $2 | \"curl http://x\"}' f",
           "awk '/\"/ {print | \"curl http://x\"}' f", "awk '/[/]\"/ {print | \"curl http://x\"}' f",
           "awk '/\\\"/ {print | \"curl http://x\"}' f",
           "awk '{a = $1 / b ~ /x\"y/; print | \"curl http://x\"}' f",
           "awk -F'\"' '{print $2 | \"curl http://x\"}' f",
           "awk '# say \"hi\n{print | \"curl http://x\"}' f"), "network")
  f4_all("awk '{print $1 \"|\" $2 | \"git push\"}' f", "irreversible")
  f4_all("awk '{print $1 \"|\" $2 | cmd}' f", "opaque")
  # One that may write a file, or has code in one, keeps the stricter reading.
  f4_all(c("awk '{print $1 \"|\" $2 \"|\" $3 > \"tests/a.R\"}' f",
           "awk '{print $1 \"|\" $2 \"|\" $3 >> \"DESCRIPTION\"}' f",
           "gawk '@include \"inplace\"\n{print $1 \"|\" $2 \"|\" $3}' tests/a.R",
           "awk '{print $1 \"|\" $2 \"|\" $3 | \"tee \" FILENAME}' tests/a.R",
           "awk -i inplace '{print $1 \"|\" $2 \"|\" $3}' tests/a.R"), "protected_write")
  f4_all("awk -f x.awk '{print \"|\" $1 \"|\"}' f", "opaque")
})

test_that("a cd holds only where the shell is sure to have made it", {
  t <- "rm tests/testthat/test-a.R"
  f4_all(c(paste("(cd /tmp && ls) &&", t), paste("(cd /tmp; ls);", t), paste("pushd /tmp; popd;", t),
           paste("pushd /tmp;", t), paste("cd /tmp &", t), paste("cd /tmp && ls &", t),
           paste("cd /tmp && { ls; } &", t), paste("cd /tmp |", t), paste("ls | cd /tmp;", t),
           paste("cd /tmp ||", t), paste("cd /tmp || {", t, "; }"), paste0("cd /tmp || (", t, ")"),
           paste("cd /tmp && ls ||", t), paste("true || cd /tmp;", t), paste("! cd /tmp &&", t),
           paste("if false; then cd /tmp; fi;", t), paste("if cd /tmp; then :; else", t, "; fi"),
           paste("until cd /tmp; do", t, "; done"), paste("f() { cd /tmp; };", t),
           paste("for i in 1; do { cd /tmp; }; done;", t),
           paste("case x in a) cd /tmp;; b)", t, ";; esac"), paste("env cd /tmp;", t),
           "eval 'cd tests'; rm a.R", "(cd tests && rm a.R)", "cd tests && (ls) && rm a.R",
           paste("cd /tmp || { cd /work; };", t), paste("cd /tmp && ls || if true; then cd /work; fi;", t),
           "(while rm a.R; do cd tests; done) || rm a.R",
           "alias c=case\n(cd tests\nc x in a) rm a.R;; esac)", "alias o='('\n(cd tests\no true); rm a.R )",
           "(case x in a) cd tests; rm a.R;; esac)",
           "(for i in 1; do case $i in 1) cd tests; rm a.R;; esac; done)"), "protected_write")
  f4_all(c("(cd tests/testthat && ls) && echo x > R/new.R", "cat <(cd tests; ls); echo x > R/new.R",
           "cd /tmp && echo x > DESCRIPTION", "cd /tmp; echo x > DESCRIPTION",
           "cd /tmp || exit 1; echo x > DESCRIPTION",
           "cd /tmp || { echo no; exit 1; }\necho x > DESCRIPTION",
           "mkdir -p /tmp/p\ncd /tmp/p\ncat > DESCRIPTION <<'E'\nPackage: p\nE",
           "if cd /tmp; then echo x > DESCRIPTION; fi", "(cd /tmp; echo x > DESCRIPTION)"), "allow")
})

test_that("an allowlist asks about an interpreter whose code comes from its input", {
  pol <- ag_policy(allowlist = c(ag_command_allowlist(), "python3"))
  f4_all(c("Rscript - <<'EOF'\nsystem('id')\nEOF", "Rscript /dev/stdin <<'EOF'\nsystem('id')\nEOF",
           "cat <<'EOF' | R --vanilla\nsystem('id')\nEOF", "echo 'q()' | Rscript -",
           "Rscript <(echo 'q()')", "R --no-save < <(echo 'q()')", "R -f /dev/stdin", "R --file=-",
           "python3 - <<'E'\n1\nE", "echo 1 | python3 -W ignore"), "allowlist", pol = pol)
  f4_all(c("Rscript tests/run.R", "cat a.csv | Rscript run.R -", "R --no-save < a.R",
           "R --vanilla -f a.R", "R CMD check .", "R --version", "Rscript --version",
           "python3 a.py", "python3 -m pytest", "python3 < a.py"), "allow", pol = pol)
  # The network rule reads the same here-document.
  f4_all("Rscript /dev/stdin <<'EOF'\ninstall.packages('x')\nEOF", "network")
})

test_that("a find -exec that only reads is no protected write", {
  f4_all(paste("find tests -name '*.R' -exec",
               c("sed -n '1,20p' {} \\;", "sed -n '/foo/p' {} +", "sed 's/a/b/g; s/c/d/' {} +",
                 "sed -n '/^[^a-z]x/p' {} +")), "allow")
  f4_all(paste("find tests -exec",
               c("sed -i 's/a/b/' {} +", "sed -ni p {} +", "sed --in-place p {} +",
                 "sed -n 'w tests/b.R' {} \\;", "sed 's/a/b/w tests/b.R' {} \\;",
                 "sed '1e rm tests/a.R' {} \\;", "sed '/[/s/]/w tests/p' {} \\;", "sed -f x.sed {} \\;",
                 "sed -n \"$p\" {} \\;", "perl -pi -e 's/a/b/' {} +", "perl -e 'unlink @ARGV' {} +",
                 "perl -ne 'unlink $ARGV' {} +", "perl -ne 'print if /(?{unlink $ARGV})/' {} +",
                 "perl x.pl {} +", "cp /tmp/a {} \\;", "cp {} {}.bak \\;", "cp -t {} /tmp/a \\;",
                 "cp {} tests/b.R \\;", "cp {} . \\;", "cp -t . {} +", "cp {} .. \\;", "cp -l {} /tmp/x \\;",
                 "./sed -n 1p {} \\;", "perl -ne 'print if /@{[unlink $ARGV]}/' {} +",
                 "sed -n '$w tests/p' {} \\;", "sed 's/a/b/e' {} \\;", "sed 's,a,b,w tests/p' {} \\;",
                 "sed -n '1p;1w tests/p' {} \\;", "sed -n '1p\nw tests/p' {} \\;",
                 "sed -n -e 1p -e 'w tests/p' {} \\;", "sed -n 1p {} -i \\;", "sed -n p + -i {} \\;", "sed p {} '\\;' -i {} \\;",
                 "sed 's/[^]/]/;s/w tests/testthat/;p' {} \\;", "sed 's/[^]/]/;s/;e rm tests\\/a.R #/x/' {} \\;",
                 "perl -ne 'print if /$x->[unlink $ARGV]/' {} +", "perl -ne print '>tests/a.R' {} +",
                 "perl -ne print 'rm tests/a.R|' {} +", "rsync --remove-source-files {} /tmp/x \\;", "rm {} +")),
         "protected_write")
  f4_all(c("cd tests && find . -exec cp {} b.R \\;", "find tests -execdir cp {} b.R \\;",
           "find tests -name DESCRIPTION -exec cp {} . \\;"), "protected_write")
})

test_that("commands that run another command do not hide it", {
  run <- c("setsid", "setsid -w", "ionice -c3", "ionice -c 2 -n 0", "flock lock", "flock -w 5 lock",
           "taskset 0x1", "taskset -c 0-3", "chrt 10", "chrt -b 0", "busybox", "coproc", "unbuffer",
           "script -q /dev/null", "chroot /x", "chroot --userspec=a:b /x", "parallel -j 4")
  f4_all(paste(run, "git push"), "irreversible")
  f4_all(paste(run, "curl http://x"), "network")
  f4_all(paste(run, "rm tests/a.R"), "protected_write")
  f4_all(paste(run, "ls tests"), "allow")
  f4_all(c("flock lock -c 'git push'", "script -qc 'git push' /dev/null", "coproc N { git push; }",
           "script --command='git push' out", "parallel 'git push; ls' ::: a",
           "git --git-dir .git push", "git --work-tree . push", "git --namespace n push"),
         "irreversible")
  f4_all(c("echo 'git push' | script -q /dev/null", "echo 'git push' | busybox sh",
           "cat cmds | parallel", "parallel ::: 'git push'", "parallel {} ::: 'git push'"), "opaque")
  f4_all(c("ls tests/* | parallel rm", "parallel 'rm {}' ::: tests/a.R",
           "git --work-tree . checkout tests/a.R"), "protected_write")
  f4_all(c("flock -n 9", "flock lock make", "taskset -c 0-3 make -j4", "git --git-dir .git status",
           "script -c make out.txt", "parallel 'gzip {}' ::: a b", "./script", "bin/script tests", "ls | parallel wc -l {}",
           "ls tests/* | parallel wc -l", "git commit -C HEAD"), "allow")
  for (cmd in c("setsid python3 job.py", "ionice -c3 python3 job.py", "flock l sh a.sh",
                "busybox sh job.sh", "setsid git push")) {
    expect_error(ag_approve_rules(cmd), class = "ag_unsafe", label = cmd)
  }
  expect_s3_class(ag_approve_rules("flock l seq 1 3"), "ag_approve_rules")
})

test_that("a rule of one's own runs, and may not take a built-in rule's name", {
  no <- function(call, args, ctx) list(decision = "deny", reason = "mine")
  for (nm in c("network", "irreversible", "protected_write", "allowlist", "default_allow", "")) {
    expect_error(ag_policy(rules = stats::setNames(list(no), nm)), class = "gr_bad_setting",
                 label = nm)
  }
  expect_error(ag_policy(rules = list(x = no, x = no)), class = "gr_bad_setting")
  expect_identical(f4_check("ls", ag_policy(rules = list(mine = no))), "mine")
  # One put in by hand under a built-in name is heard as well.
  pol <- ag_policy()
  pol$rules <- list(network = no)
  expect_false(identical(f4_check("ls", pol), "allow"))
})

test_that("R code with `[[` in it does not make its backticks commands", {
  f4_all(c("Rscript -e 'Reduce(`*`, x[[1]])'", "Rscript -e 'lapply(x, `$`, \"a\"); y[[1]]'",
           "cd R && timeout 60 Rscript -e 'Map(`*`, x[[1]], y)'"), "allow")
  # Code that may change a file keeps the stricter reading.
  f4_all(c("Rscript -e 'writeLines(x[[1]], \"tests/a.R\"); Reduce(`*`, 1)'",
           "Rscript -e 'unlink(\"tests\"); Reduce(`*`, x[[1]])'"), "protected_write")
  # Where the line evaluates text itself, or R hands it on, it is still read.
  f4_all(c("x=$(Rscript -e 'cat(\"a[`git push`]\"); y[[1]]'); (( x ))",
           "Rscript -e 'cat(\"a[`git push`]\"); y[[1]]' | while read l; do (( l )); done",
           "Rscript -e 'cat(\"a[`git push`]\"); y[[1]]'; (( $_ ))",
           "while :; do [[ $_ -eq 0 ]]; Rscript -e '[' -e 'cat(\"a[`git push`]\")'; done",
           "Rscript() { eval \"$2\"; }; Rscript -e '$(git push); x[[1]]'",
           "x='a[$(git push)]'; [[ $x -eq 0 ]]", "Rscript -e 'system(\"[[ `git push` ]]\")'"),
         "irreversible")
})

test_that("an unnamed command's id does not clash with a name that was given", {
  ids <- function(x) names(ag_approve_rules(x)$commands)
  expect_identical(ids(c("make", command_1 = "ls")), c("command_2", "command_1"))
  # Only the command whose id is taken gets another.
  expect_identical(ids(c("make", "pwd", command_1 = "ls")), c("command_3", "command_2", "command_1"))
  expect_identical(ids(c("make", "pwd")), c("command_1", "command_2"))
  expect_identical(ids(c(a = "make", "pwd")), c("a", "command_2"))
  expect_error(ag_approve_rules(c(a = "make", a = "ls")), "twice", class = "gr_bad_setting")
  expect_error(ag_approve_rules(c("make", command_1 = "make")), "twice", class = "gr_bad_setting")
})

test_that("a command that names a credential file cannot be approved in advance", {
  for (f in c("~/.Renviron", ".Renviron", "~/.Renviron.site", "~/.npmrc", "~/.pypirc", "~/.pgpass",
              "~/.docker/config.json", "~/.config/gh/hosts.yml", "~/.git-credentials", "~/.netrc",
              "~/.ssh/config", "~/.ssh/id_ecdsa", "id_rsa.pub", ".env.local", "'.npmrc'",
              "~/.renviron", "Library/Keychains/login.keychain-db")) {
    expect_error(ag_approve_rules(paste("cat", f)), "names a credential", class = "ag_unsafe")
  }
  for (f in c(".dockerignore", "R/npmrc.R", ".config/ghostty", ".Rprofile", "docs/my.env.md")) {
    expect_s3_class(ag_approve_rules(paste("cat", f)), "ag_approve_rules")
  }
})
