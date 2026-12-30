# test-fix5-shell.R: commands the reader of shell lines judged wrongly, both
# ways. Each table lists lines the policy must refuse and lines of the same
# kind it must let through. The lines are only text here: none is run.

f5_wrong <- function(cmds, want, pol = ag_policy(), root = "/work") {
  got <- vapply(cmds, function(cmd) {
    ag_policy_check(pol, list(name = "bash", arguments = list(command = cmd)),
                    list(root = root))$decision
  }, "")
  names(got)[got != want]
}
f5_table <- function(deny, allow, ...) {
  expect_identical(f5_wrong(deny, "deny", ...), character(0), label = "refused lines let through")
  expect_identical(f5_wrong(allow, "allow", ...), character(0), label = "honest lines refused")
}

test_that("a process substitution gives the rest of its command back", {
  f5_table(deny = c(
    "bash -c 'mv <(echo 1) NAMESPACE'", "bash -c 'cat <(date) > tests/x.R'",
    "bash -c 'sort R/a.R | tee >(cat) tests/x.R'", "bash -c 'cp <(echo hi) <(echo b) tests/'",
    "bash -c 'diff <(rm tests/a.R) x'", "bash -c 'diff <(git push) x'",
    "bash -c 'bash <(cat x) a'", "bash -c 'source <(cat x)'", "bash -c 'cat <(curl http://x) y'",
    "bash -c 'cp <(cd /tmp; ls) DESCRIPTION'", "bash -c 'cp <(cat <(echo 1)) tests/a.R'",
    "bash -c 'diff <(ls) <(ls) | sh'", "bash -c 'cat <(x) y && git push'",
    "bash -c 'cp <(a) R/x <(b) tests/'",
    "bash -c 'case x in x) diff <(a) <(b); rm tests/a.R;; esac'",
    "bash -c 'cat <(a <(b) c) d; git push'", "bash -c 'cat <(cd tests; rm x) y'",
    # xargs takes its words from the substitution, or from the pipeline
    # around it.
    "bash -c 'xargs rm < <(ls tests/a.R)'", "bash -c 'xargs rm -f < <(cat <(git ls-files tests))'",
    "bash -c 'cat <(ls tests) | xargs rm'", "bash -c 'ls tests/* | tee >(xargs rm)'",
    "bash -c 'echo tests/a.R > >(cat; xargs rm)'"),
  allow = c(
    "bash -c 'diff <(ls R) <(ls man)'", "bash -c 'paste <(cut -f1 a) <(cut -f2 b)'",
    "bash -c 'diff <(sort a) b'", "bash -c 'join <(sort a) <(sort b) > out.txt'",
    "bash -c 'comm -23 <(git ls-files) <(ls)'",
    "bash -c 'diff -u <(cat tests/a.R) <(cat R/a.R)'",
    "bash -c 'while read l; do echo $l; done < <(ls R)'",
    "bash -c 'cat x | tee >(wc -c) out.txt'", "bash -c 'cat <(echo a) tests/a.R'",
    "bash -c 'wc -l <(ls) && ls R'", "bash -c 'diff <(sort a) <(sort b) | head -5'",
    "bash -c 'if diff <(ls) <(ls R); then echo same; fi'",
    "bash -c 'diff <(case x in x) ls;; esac) <(ls)'",
    "bash -c 'diff <(cd /tmp; ls) <(ls); rm -f R/x.o'",
    "bash -c 'for f in <(a) <(b); do cat $f; done'",
    "bash -c 'diff <(cd tests; ls) <(cd R; ls) > R/o'",
    "bash -c 'xargs rm < <(ls R/x.o)'", "bash -c 'xargs grep a < <(ls tests/a.R)'",
    "bash -c 'cat <(ls tests); ls R/x.o | xargs rm'",
    "bash -c 'diff <(ls tests; ls) x; xargs rm < f'"))
})

test_that("a `cd` out of the workspace after `&&` still counts", {
  f5_table(deny = character(0),
  allow = c(
    "mkdir -p /tmp/b && cd /tmp/b; rm -rf tests", "cd /tmp/a && cd /tmp/b; rm -rf tests",
    "cd /tmp; rm -rf tests", "mkdir -p /tmp/x && cd /tmp/x && git init && echo 1 > DESCRIPTION",
    "cd /tmp && mkdir -p tests && touch tests/a.R", "[ -d /tmp/b ] && cd /tmp/b && rm -rf tests"))
})

test_that("a `cd` to a protected folder held in a variable is seen", {
  f5_table(deny = c(
    "p=tests/testthat; cd $p; touch new.R", "x=.github; cd \"${x}\" && rm -r workflows",
    "for d in tests; do cd $d; rm a.R; done"),
  allow = c(
    "d=R; cd $d; rm a.R", "d=$(mktemp -d); cd $d; touch tests.txt", "env -C R ls",
    "env -C R touch b.R", "env -C tests ls", "d=tests; cd $d; ls", "env FOO=1 Rscript run.R",
    "cd \"$HOME\" && ls tests", "d=tests; cd $d && cat a.R", "d=$(mktemp -d); cd $d; ls tests",
    "cd \"$(git rev-parse --show-toplevel)\" && touch R/b.R; ls tests"))
})

test_that("the folder of `-t` is the target for cp, ln, install and mv, and not for rsync", {
  f5_table(deny = c(
    "cp -at tests R/a.R", "cp -fvt .github x.yml", "ln -sft tests R/a.R",
    "install -m 644 -Dt tests a.R", "cp -ttests/testthat x.R", "mv -vt tests a.R",
    "mv -t tests a.R", "mv --target-directory=tests a.R", "mv -ttests a.R",
    "rsync -t a.R tests/", "rsync -r -t R/ tests/"),
  allow = c(
    "cp -vt R tests/a.R", "cp -at /tmp/b tests", "cp -rT R R2", "cp -r tests /tmp/tcopy",
    "rsync -rt tests/ /tmp/t", "rsync -avt tests/ out/", "ln -st R ../a.R",
    "install -m 644 a.R R/a.R", "cp -t R tests/a.R", "mv -t R a.R", "mv -vt /tmp/x a.R",
    "rsync -r -t tests/ /tmp/t", "rsync -t DESCRIPTION out/"))
})

test_that("a pattern is protected when it can match a protected path", {
  f5_table(deny = c(
    "rm -rf test*", "rm -r t?sts", "rm -f [DN]*", "mv DESC* /tmp/", "rm -rf .git*",
    "chmod -R 777 test*", "rm tests*/a.R", "sed -i 's/a/b/' DESCR*", "echo 1 > DESCRIPTIO?",
    "rm /work/test*", "rm /WORK/DESC*", "rm -rf /wor*/tests", "rm [!a]ests/a.R", "rm .Rpro*"),
  allow = c(
    "rm -f *.o", "rm -rf R/*.bak", "rm -f *.tmp *.log", "rm -f src/*.so", "touch R/x*",
    "rm -rf man/*", "cp tests/* /tmp/x", "ls tests*", "rm -f *.Rout", "rm -rf *.Rcheck",
    "rm -f test-output*.txt", "rm -f *~", "rm -f .Rhistory*", "rm -f D*.log", "rm -rf doc*",
    "rm -f t*.csv", "cd /tmp && rm -rf tests/*", "rm -rf /tmp/pkg/tests/*", "rm -f R/tests/*",
    "mkdir -p /tmp/p/tests && rm -f /tmp/p/tests/*.R", "rm x[", "rm t[", "rm 'a[1].R'",
    "rm -rf *", "rm -f */*.o"))
})

test_that("a pattern cannot match a protected file the workspace does not have", {
  skip_if_no_agent()
  check <- function(sb, cmd) {
    ag_policy_check(ag_policy(), list(name = "bash", arguments = list(command = cmd)),
                    list(root = sb$root, sandbox = sb))$decision
  }
  some <- c("sed -i 's/teh/the/' *.md", "mv *.md docs/",
            "find . -name '*.md' -print0 | xargs -0 sed -i 's/a/b/'")
  bare <- ag_sandbox(harnessr:::ag_toy_repo(list("README.md" = "a\n", "tests/a.R" = "1\n")))
  withr::defer(bare$dispose())
  for (cmd in some) expect_identical(check(bare, cmd), "allow", label = cmd)
  # What it has is still protected, and so is a name written out.
  for (cmd in c("rm -rf te*", "rm AGENTS.md", "sh -c 'rm -rf te*'")) {
    expect_identical(check(bare, cmd), "deny", label = cmd)
  }
  full <- ag_sandbox(harnessr:::ag_toy_repo(list("AGENTS.md" = "a\n")))
  withr::defer(full$dispose())
  for (cmd in some) expect_identical(check(full, cmd), "deny", label = cmd)
})

test_that("the root, the home folder and what lies above the workspace are told in any spelling", {
  f5_table(deny = c(
    "rm -rf ///", "rm -r -f /.", "rm -fr ./..", "rm -rf ../..", "rm -rf /etc", "rm -rf ~/.ssh",
    "rm -rf \"$HOME\"/Desktop", "rm -rf ~root", "chmod -Rv 777 /", "chown -R me /",
    "find / -name x -delete", "find ~ -delete", "find .. -name '*.R' -delete", "dd of=/dev/sda",
    "rm -rf /home/me", "rm -rf /Users/me/*", "rm -rf ${HOME}/../", "rm -rf a/../..",
    "find -L / -name x -delete", "rm --recursive /etc", "dd of=/dev/disk2 < x"),
  allow = c(
    "rm -rf /tmp/build", "rm -rf ./build", "rm -rf build", "rm -rf R/../build",
    "rm -rf /work/build", "rm -rf \"$TMPDIR/x\"", "d=$(mktemp -d); rm -rf $d",
    "rm -f /tmp/a.txt", "rm -rf /private/tmp/x", "rm -rf /var/folders/ab/T/x",
    "find . -name '*.o' -delete", "find /tmp/b -delete", "chmod -R u+w build", "rm ../note.txt",
    "cd /tmp && rm -rf *", "rm -rf ../pkg.Rcheck", "rm -rf $HOME/.cache/R", "rm -f ~/x.log",
    "rm -rf /opt/build/x", "dd of=out.bin bs=1 count=1 < x", "rm -rf $d/../..", "rm -rf a/..",
    "rm -f /etc/foo", "dd of=/dev/null < x"))
})

test_that("the names a Mac gives to common programs, and its wrappers, are read", {
  f5_table(deny = c(
    "gtimeout 5 git push", "caffeinate git push", "watch 'git push'",
    "watch -n 5 'curl http://x | head'", "watch -n1 'rm tests/a.R'", "ash -c 'git push'", "arch -x86_64 git push",
    "watch -n 5 curl http://x", "grm tests/a.R", "gcp a.R tests/a.R", "rbash -c 'git push'",
    "arch -arch x86_64 git push", "caffeinate -dimsu -t 5 git push",
    "gtimeout -s KILL 5 git push", "mksh -c 'git push'", "gsed -i s/a/b/ tests/a.R"),
  allow = c(
    "git log --grep=push", "GIT_PAGER=cat git log", "R CMD build .", "r=1; echo $r", "arch",
    "uname -a; arch", "make install", "head -3 R/a.R", "echo CURL", "ls watch", "cat su",
    "git -c core.pager=cat diff", "git -c user.name=x commit -m y", "gls R", "gsed -n 1p R/a.R",
    "HEAD=1; echo $HEAD", "caffeinate -i Rscript run.R", "watch -n1 'ls tests'",
    "gtimeout 60 Rscript run.R"))
})

test_that("another spelling of the workspace is still the workspace", {
  f5_table(deny = c(
    "rm /Work/Tests/a.R", "touch /WORK/DESCRIPTION", "rm //work//tests/a.R",
    "rm /work/./tests/a.R", "echo 1 > /WORK/tests/a.R"),
  allow = c(
    "rm /tmp/tests/a.R", "rm /worker/tests/a.R", "rm /WORKER/tests/a.R", "rm /work/R/a.R",
    "cp /WORK/tests/a.R /tmp/x", "rm /work/build/tests/a.R"))
  # On a Mac /var is a link to /private/var, and $TMPDIR has the short form.
  f5_table(deny = c("rm /var/x/ws/tests/a.R", "rm /private/var/x/ws/tests/a.R",
                    "rm /var/x/ws/test*"),
           allow = c("rm /var/x/ws/R/a.R", "rm /var/x/other/tests/a.R"),
           root = "/private/var/x/ws")
})

test_that("a comparison in awk is not a write", {
  f5_table(deny = c(
    "awk 'NR>1 {print $2 | \"git push\"}' x",
    "awk 'NR>1 {print > \"tests/a.R\" | \"curl http://x\"}' x",
    "awk '$1>2 {system(\"git push\")}' x", "awk 'NR>1{print \"x\" | \"tee tests/a.R\"}' x",
    "awk '{cmd=\"git push\"; print | cmd}' x", "awk 'NR>1 {\"curl http://x\" | getline a}' x",
    "awk '{print $1 > \"o\"; print $2 | \"git push\"}' x"),
  allow = c(
    "awk 'NR>2 {print $1 \"|\" $3 \"|\" $4}' x", "awk '$2>=10 {print $1 \"|\" $3 \"|\" $4}' x",
    "awk -F, 'NR>1 && $3>0 {print $1 \" | \" $2 \" | \" $3}' x", "awk 'NR>1' x",
    "awk 'NR>1 {print $1 \"|\" $2}' x", "awk '{if ($1>5) print $1 \"|\" $2 \"|\" $3}' x",
    "awk 'NR>1 {printf \"%s|%s|%s\\n\", $1, $2, $3}' x",
    "awk '{ if ($1 > m) m = $1 } END {print \"|\" m \"|\" NR \"|\"}' x"))
})

test_that("in-place edits by sed, perl and ruby are told from other options", {
  f5_table(deny = c(
    "sed -i '' 's/a/b/' tests/a.R", "sed -i '' -e 's/a/b/' tests/a.R",
    "sed -i.bak 's/a/b/' tests/a.R", "perl -pi -e 's/a/b/' tests/a.R",
    "perl -i -pe 's/a/b/' tests/a.R", "perl -Mutf8 -i -pe 's/a/b/' tests/a.R",
    "ruby -i -pe 'x' tests/a.R", "sed -Ei 's/a/b/' tests/a.R", "sed -ni 1p tests/a.R",
    "perl -0777 -i -pe 's/a/b/' tests/a.R", "perl -0pi -e 's/a/b/' tests/a.R",
    "perl -lpi.bak -e 's/a/b/' DESCRIPTION", "sed -i -e 's/a/b/' DESCRIPTION",
    "sed --in-place=.b 's/a/b/' tests/a.R", "sed -i '' '/x/d' DESCRIPTION",
    "perl -0777pi -e 's/a/b/g' DESCRIPTION", "sed -I '' 's/a/b/' tests/a.R",
    "sed -I.bak 's/a/b/' tests/a.R"),
  allow = c(
    "perl -Mstrict -ne 'print' tests/a.R", "perl -Ilib -ne 'print' tests/a.R",
    "perl -MFile::Find -e 'print 1' tests/a.R", "perl -MPOSIX=ceil -lane 'print' DESCRIPTION",
    "ruby -rdigest -ne 'print' tests/a.R", "sed -n 1,5p tests/a.R", "sed -i '' 's/a/b/' R/a.R",
    "sed -i '' 's|x.*|tests/|' R/a.R", "sed -i '' '/tests\\/.*/d' .Rbuildignore",
    "perl -i -pe 's/a/b/' R/a.R", "sed -e 's/a/b/' tests/a.R", "ruby -Ilib -e 'p 1' tests/a.R"))
})

test_that("an interpreter's own options are told from those of its script", {
  f5_table(deny = c(
    "python3 -Bc 'x'", "python3 -c'x'", "python3 -W ignore -c 'x'", "perl -pe 'x' f",
    "perl -lane 'x' f", "perl -E 'x'", "ruby -ne 'x' f", "node -pe 1", "node --print 1",
    "node --eval=1", "Rscript -e '1'", "Rscript --vanilla -e '1'", "R -e '1'",
    "R --slave -e '1'", "bash -lc 'python3 -c x'", "perl -i -pe 'x' R/a.R", "Rscript -",
    "R -q -e 1", "bash -eo pipefail -c ls", "ash -c ls",
    "ruby -r json -e x", "node --input-type module -e x"),
  allow = c(
    "Rscript run.R", "Rscript run.R -e x", "Rscript --vanilla run.R -e 5",
    "Rscript run.R -epochs 5", "python3 a.py -c conf", "python3 a.py -config x",
    "python3 -u a.py", "python3 -m pytest -c x.ini", "node a.js -e prod", "node a.js -p 80",
    "perl a.pl -e 1", "R CMD check -e x.tar.gz", "R CMD build .", "R -f run.R",
    "R --no-save < a.R", "ruby a.rb -e x", "python3 -W ignore a.py", "perl -w a.pl",
    "perl -Ilib a.pl"),
  pol = ag_policy(allowlist = c(ag_command_allowlist(), "python3", "perl", "node", "ruby",
                                 "bash", "ash")))
})

test_that("package installs are told by the function or the module", {
  f5_table(deny = c(
    "Rscript -e 'BiocManager::install(\"a\")'", "Rscript -e 'renv::restore()'",
    "Rscript -e 'update.packages()'", "python -mpip install a", "python3 -Im pip install a",
    "pip3.12 install a",
    "python3.11 -m pip install a", "Rscript -e 'pacman::p_install(x)'",
    "Rscript -e 'system(\n  \"wget http://x\")'",
    "Rscript -e 'devtools::install_github(\"a/b\")'", "Rscript -e 'system2(\n\"curl\", \"x\")'"),
  allow = c(
    "Rscript -e 'renv::status()'", "Rscript -e 'BiocManager::version()'",
    "Rscript -e 'devtools::test()'", "Rscript -e 'installed.packages()'",
    "grep -rn install.packages R", "python3 -m pytest", "python3 -mjson.tool a.json", "pip list",
    "pip3 --version", "Rscript -e 'system(\"ls\")'", "Rscript -e 'devtools::document()'"))
})

test_that("a command that cannot be undone, or a shell, is not approved in advance", {
  for (cmd in c("rm -rf //", "rm -rf ..", "mv -t tests a.R", "ash a.sh", "mksh a.sh", "rbash a.sh")) {
    expect_error(ag_approve_rules(cmd), class = "ag_unsafe", label = cmd)
  }
  expect_s3_class(ag_approve_rules("shellcheck run-tests.sh"), "ag_approve_rules")
})

test_that("a folder option of a wrapper or git counts as a `cd` for its own command", {
  f5_table(deny = c(
    "env -C tests rm a.R", "env --chdir=tests rm a.R", "env --chdir tests rm a.R", "env -iC tests rm a.R",
    "env -Ctests rm a.R", "env -u X -C tests sh -c 'rm a.R'", "sudo -D tests rm a.R",
    "sudo --chdir=tests rm a.R", "git -C tests rm a.R", "git -c a.b=1 -C ./tests checkout -- a.R",
    "git --work-tree=tests checkout -- a.R", "git --work-tree tests checkout -- a.R",
    "env -C tests git rm a.R", "ls R | xargs env -C tests rm", "d=tests; env -C $d rm a.R",
    "parallel --wd tests rm ::: a.R", "parallel --workdir=tests rm ::: a.R",
    # Back in the workspace for one command.
    "cd /tmp && env -C /work rm tests/a.R", "cd /tmp && git -C /work rm tests/a.R"),
  allow = c(
    "env -C R rm x.o", "env -C tests ls", "env -C tests cat a.R > out.txt", "env -C tests ls; rm R/x.o",
    "env -C tests ls && touch R/b.R", "git -C tests log", "git -C tests status; rm x.o", "git -C R rm b.R",
    "git -C tests log | tee log.txt", "cd /tmp && env -C /work ls; rm -f tests/a.R",
    "parallel --wd R rm ::: x.o"))
  # The number of sudo's -C is no folder, and neither is the file of doas's.
  w <- function(cmd) harnessr:::ag_shell_writes_protected(cmd, protected = "tests")$deny
  expect_true(w("sudo -D tests rm a.R"))
  expect_false(w("sudo -C 3 rm a.R"))
  expect_false(w("doas -C tests rm a.R"))
})
