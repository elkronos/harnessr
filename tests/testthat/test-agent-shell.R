# test-agent-shell.R: the reader of shell command lines the policy judges
# by. It finds the commands a line runs (through wrappers, sh -c, eval and
# command substitutions), the risks they carry, and the writes they make to
# protected paths, and it fails closed on what it cannot read.

cmds <- function(x) harnessr:::ag_shell_commands(x)
verbs <- function(x) vapply(cmds(x), function(c) c$verb, "")
risks <- function(x) harnessr:::ag_shell_risks(x)
writes <- function(x, protected = c("tests/", "DESCRIPTION")) {
  harnessr:::ag_shell_writes_protected(x, protected)$deny
}

test_that("the commands of a line are found through wrappers and nesting", {
  expect_identical(verbs("ls -l | grep R && echo done"), c("ls", "grep", "echo"))
  expect_true("curl" %in% verbs("env A=1 timeout 5 curl x.org"))
  expect_true("curl" %in% verbs("sh -c 'curl x.org'"))
  expect_true("curl" %in% verbs("eval \"curl x.org\""))
  expect_true("curl" %in% verbs("echo $(curl x.org)"))
  expect_true("curl" %in% verbs("X=`curl x.org`"))
  # Words in a here-document and in code are not commands.
  expect_false("curl" %in% verbs("cat > notes.txt <<'EOF'\ncurl x.org\nEOF"))
  expect_false("nc" %in% verbs("Rscript -e 'nc <- 1; print(nc)'"))
})

test_that("a command whose name is left to the shell is marked", {
  d <- cmds("$CMD x")
  expect_true(d[[1]]$dyn)
  expect_identical(risks("$CMD x")$opaque, "dynamic_command")
  expect_true(is.na(risks("ls $HOME")$opaque))
})

test_that("nesting past three levels is not read, and counts against the line", {
  deep <- "eval 'eval \"eval \\\"eval \\\\\\\"eval ls\\\\\\\"\\\"\"'"
  expect_identical(risks(deep)$opaque, "nested_too_deep")
  expect_true(writes(deep))
})

test_that("risks are named by rule", {
  expect_identical(risks("git push origin main")$irreversible, "git_push")
  expect_identical(risks("sudo ls")$irreversible, "sudo")
  expect_identical(risks("rm -rf /")$irreversible, "rm_root")
  expect_identical(risks("curl x.org")$network, "fetch")
  expect_identical(risks("pip install x")$network, "install")
  expect_identical(risks("Rscript -e 'install.packages(\"x\")'")$network, "install")
  expect_identical(risks("git -C repo fetch")$network, "git_fetch")
  ok <- risks("ls; git status; Rscript -e 'testthat::test_dir(\"tests\")'")
  expect_true(is.na(ok$irreversible) && is.na(ok$network) && is.na(ok$opaque))
})

test_that("writes are judged by target, and protected names without case", {
  expect_true(writes("echo x > tests/a.R"))
  expect_true(writes("echo x > TESTS/a.R"))
  expect_true(writes("sed -i '' s/a/b/ DESCRIPTION"))
  expect_true(writes("cd tests && rm a.R"))
  expect_false(writes("cat DESCRIPTION > notes.txt"))
  expect_false(writes("cp tests/a.R /tmp/a.R"))
  expect_false(writes("ls tests 2>&1 > /dev/null"))
})

test_that("backticks and $( in single quotes are text, not commands", {
  # R code in backticks inside a single-quoted sed
  # argument was read as a command substitution and denied as opaque.
  lit <- c("sed -i '2a * Method calls like `foo$bar()` now work.' NEWS.md",
           "sed -i 's/`x$included`/`screened`/' README.md",
           "echo '$(rm -rf x)' > notes.txt",
           "cat > e.R <<'EOF'\nx <- `a$b`\nEOF")
  for (cmd in lit) expect_true(is.na(risks(cmd)$opaque), info = cmd)
  # A live substitution is still read, and an unknown one is still opaque.
  expect_identical(risks("echo \"$(curl x.org)\"")$network, "fetch")
  expect_identical(risks("echo `curl x.org`")$network, "fetch")
  expect_false(is.na(risks("$CMD --force")$opaque))
  expect_false(is.na(risks("eval \"$x\"")$opaque))
})

test_that("a file another command only takes its times or mode from is not written", {
  protected <- c("DESCRIPTION", "tests/")
  hit <- function(cmd) harnessr:::ag_shell_writes_protected(cmd, protected)$deny
  for (cmd in c("touch -r DESCRIPTION out.txt", "touch -cr DESCRIPTION out.txt",
                "touch --reference DESCRIPTION out.txt", "touch --reference=DESCRIPTION out.txt",
                "chmod --reference DESCRIPTION out.txt", "chown --reference DESCRIPTION out.txt",
                "truncate --reference DESCRIPTION out.txt")) {
    expect_false(hit(cmd), label = cmd)
  }
  for (cmd in c("touch DESCRIPTION", "touch -r out.txt DESCRIPTION", "touch -c DESCRIPTION",
                "touch -d today tests/a.R", "touch -rout.txt tests/a.R", "chmod 600 DESCRIPTION",
                "chmod --reference out.txt DESCRIPTION", "truncate -s 0 DESCRIPTION")) {
    expect_true(hit(cmd), label = cmd)
  }
})

test_that("an option with a value behind the paths does not hide where a copy goes", {
  hit <- function(cmd) harnessr:::ag_shell_writes_protected(cmd, "tests/")$deny
  for (cmd in c("cp a tests/ -S .bak", "cp a tests/ --suffix .bak", "install a tests/ -m 644 -S .bak",
                "ln a tests/b -S .bak", "cp -S a tests/b", "rsync -a a tests/ --exclude x",
                "rsync -a a tests/ -e ssh", "rsync a tests/ -ave ssh", "rsync a tests/ --files-from list",
                "scp host:a tests/ -P 22", "rsync --exclude x a tests/", "cp a tests/ -r",
                "cp --target-directory tests a")) {
    expect_true(hit(cmd), label = cmd)
  }
  for (cmd in c("cp a b -S .bak", "cp tests/a b -S .bak", "rsync -a a b --exclude tests/",
                "rsync -a tests/ b --exclude x", "rsync -a --exclude tests/ a b",
                "scp -P 22 tests/a host:b")) {
    expect_false(hit(cmd), label = cmd)
  }
})

test_that("an edit in place is seen however its script is given", {
  hit <- function(cmd) harnessr:::ag_shell_writes_protected(cmd, "tests/")$deny
  for (cmd in c("sed -i --expression='s/a/b/' tests/t.R", "sed -i -es/a/b/ tests/t.R",
                "sed -i -fs.sed tests/t.R", "sed -i --file=s.sed tests/t.R",
                "sed -i 's/a/b/' -E tests/t.R", "perl -pi -es/a/b/ tests/t.R",
                "sed -i 's/a/b/' tests/t.R", "sed -i -E 's/a/b/' tests/t.R",
                "sed -i -e 's/a/b/' tests/t.R", "sed -i -Ee 's/a/b/' tests/t.R",
                "sed -i --exp 's/a/b/' tests/t.R", "sed -i.bak 's/a/b/' tests/t.R",
                "sed -i '' 's/a/b/' tests/t.R", "sed -i tests/t.R -e 's/a/b/'",
                "sed -i -- 's/a/b/' tests/t.R", "perl -i -pe 's/a/b/' tests/t.R",
                "perl -pie 's/a/b/' tests/t.R", "perl -pi -E 's/a/b/' tests/t.R",
                "perl -i -f -pe 's/a/b/' tests/t.R", "perl -pi fix.pl tests/t.R",
                "ruby -pi -es tests/t.R", "ruby -i -E utf-8 -pe 'x' tests/t.R")) {
    expect_true(hit(cmd), label = cmd)
  }
  # A script that names a protected path is no file, and one that is read is
  # not written.
  for (cmd in c("sed -i 's/tests/checks/' R/a.R", "sed -i -e 's|tests/|checks/|' R/a.R",
                "sed -i -es/tests/checks/ R/a.R", "sed -i -E 's/tests/checks/' R/a.R",
                "sed -i -f tests/s.sed R/a.R", "sed -i --file tests/s.sed R/a.R",
                "perl -pi -e 's/tests/checks/' R/a.R", "perl -i -ne 'print if /tests/' R/a.R",
                "sed -n -e 's/a/b/p' tests/t.R")) {
    expect_false(hit(cmd), label = cmd)
  }
})

test_that("a protected file found by name, or in a folder put back whole, is a write", {
  protected <- c("DESCRIPTION", "tests/")
  hit <- function(cmd, ...) harnessr:::ag_shell_writes_protected(cmd, protected, ...)$deny
  for (cmd in c("find . -name DESCRIPTION -delete", "find -name DESCRIPTION -delete",
                "find . -name DESCRIPTION -exec sed -i s/a/b/ {} \\;", "find . -iname description -delete",
                "find . -name 'DESC*' -delete", "find . -path './tests/*' -delete",
                "find . -wholename ./DESCRIPTION -exec rm {} +", "find ./ -type f -name DESCRIPTION -delete",
                "git checkout HEAD~1 .", "git checkout HEAD~1 -- .", "git checkout main -- ./",
                "git restore --source HEAD~1 .", "git restore --source=HEAD~1 .", "git restore -s main .",
                "git restore -SWs main .", "git checkout HEAD~1 :/", "git checkout HEAD~1 -- DESCRIPTION")) {
    expect_true(hit(cmd), label = cmd)
  }
  for (cmd in c("find . -name '*.o' -delete", "find . -name DESCRIPTION", "find src -name DESCRIPTION -delete",
                "find . -name DESCRIPTION -exec cat {} \\;", "find . ! -name DESCRIPTION -name '*.o' -delete",
                "find . -path ./tests -prune -o -name '*.o' -delete",
                "find /tmp/x -name DESCRIPTION -delete",
                "L=$(mktemp -d); find $L -name DESCRIPTION -delete",
                "git checkout .", "git checkout -- .", "git checkout HEAD .", "git checkout HEAD -- .",
                "git restore .", "git restore --source=HEAD .", "git restore --staged .",
                "git checkout -b topic", "git checkout -b topic origin/main", "git checkout main",
                "git checkout HEAD~1 R", "git checkout HEAD~1 -- R/a.R", "rm -rf *")) {
    expect_false(hit(cmd, roots = "/work"), label = cmd)
  }
  expect_true(hit("find /work -name DESCRIPTION -delete", roots = "/work"))
  expect_true(hit("git -C /work checkout HEAD~1 .", roots = "/work"))
  expect_false(hit("cd /tmp && find . -name DESCRIPTION -delete", roots = "/work"))
})

test_that("the command behind a less common wrapper is judged", {
  inside <- c("xvfb-run -a %s", "xvfb-run -s '-screen 0 1024x768x24' %s", "xvfb-run %s",
              "xvfb-run --server-args='-screen 0' %s", "strace %s", "strace -f -o log %s",
              "strace -e trace=file %s", "ltrace -o log %s", "fakeroot %s", "fakeroot -- %s",
              "setarch x86_64 -R %s", "setarch -R %s", "setarch x86_64 %s", "unshare -rn %s",
              "unshare --map-user 0 %s", "numactl --cpunodebind=0 %s", "numactl -N 0 -m 0 %s",
              "prlimit --nofile=10 %s", "systemd-run --user --pipe %s", "systemd-run -p A=b %s",
              "pkexec %s", "pkexec --user joe %s", "runuser -u joe %s", "runuser -u joe -- %s",
              "su -c '%s'", "su joe -c '%s'", "su - joe -c '%s'", "su -l joe --command='%s'",
              "su -lc '%s' joe", "runuser joe -c '%s'", "runuser -l joe --session-command '%s'",
              "env A=1 xvfb-run -a %s", "xvfb-run -a timeout 5 %s")
  for (form in inside) {
    line <- function(cmd) sub("%s", cmd, form, fixed = TRUE)
    expect_identical(risks(line("git push"))$irreversible, "git_push", label = form)
    expect_identical(risks(line("curl x.org"))$network, "fetch", label = form)
    expect_identical(risks(line("rm -rf ~"))$irreversible, "rm_root", label = form)
    expect_true(writes(line("rm tests/a.R")), label = form)
    expect_false(writes(line("cat tests/a.R")), label = form)
    expect_identical(risks(line("ls R")), list(irreversible = NA_character_, network = NA_character_,
                                               opaque = NA_character_), label = form)
  }
  # With no command they start a shell, which runs what it is sent.
  expect_identical(risks("echo 'git push' | su joe")$opaque, "shell_reads_pipe")
  expect_identical(risks("echo 'git push' | unshare -r")$opaque, "shell_reads_pipe")
  expect_true(is.na(risks("su joe run.sh")$opaque))
  # A name that is only mentioned runs nothing.
  expect_true(is.na(risks("grep -r su R/ && echo strace git push")$irreversible))
})

test_that("the everyday commands that fetch are network commands", {
  for (cmd in c("git submodule update --init --recursive", "git submodule add u", "git ls-remote http://x",
                "git -C sub submodule --quiet update")) {
    expect_identical(risks(cmd)$network, "git_fetch", label = cmd)
  }
  for (cmd in c("npm ci", "npm i", "npm add x", "npm --prefix web ci", "npm install", "yarn add x", "yarn",
                "yarn --frozen-lockfile", "pnpm install", "pnpm add x", "bun add x", "uv pip install x",
                "uv sync", "uv add x", "conda install x", "conda create -n e r-base", "mamba install x",
                "dnf install x", "dnf -y upgrade", "yum install x", "apk add x", "apk --no-cache add x",
                "apt-get update", "apt-get -y update", "pip download x", "pip3 wheel x",
                "python -m pip download x", "python3 -m pip install x", "python3 -mpip install x",
                "brew upgrade", "cargo fetch", "go get x", "bundle install", "poetry install")) {
    expect_identical(risks(cmd)$network, "install", label = cmd)
  }
  # These work with what is there, or only name such a word.
  for (cmd in c("npm run build", "npm test", "npm ls", "npm run ci", "yarn test", "yarn run add",
                "yarn --version", "pnpm run i", "uv pip list", "cargo build", "cargo test", "go build ./...",
                "go mod tidy -h", "conda list", "conda run -n e make install", "apk info", "dnf list installed",
                "pip list", "pip show wheel", "python -m pytest", "python x.py pip download",
                "git submodule status", "git submodule foreach ls", "git log update", "make install")) {
    expect_true(is.na(risks(cmd)$network), label = cmd)
  }
})

test_that("braces do not hide the folder a removal reaches", {
  for (cmd in c("rm -rf /{etc,usr}", "rm -rf {/etc,/usr}", "rm -rf {/,x}", "rm {-rf,/etc}",
                "rm -rf /{e,x}{tc,y}", "rm -rf ~/{Documents,Downloads}", "sh -c 'rm -rf /{etc,usr}'",
                "find /{etc,usr} -delete", "rm -rf /{1..100000}",
                "rm -rf x/{..,1..100000}/..")) {
    expect_identical(risks(cmd)$irreversible, "rm_root", label = cmd)
  }
  expect_identical(risks("chmod -R 000 /{etc,usr}")$irreversible, "chmod_root")
  expect_identical(risks("dd of=/dev/{sda,null}")$irreversible, "disk")
  for (cmd in c("rm -rf {a,b}", "rm -rf build/{x,y}", "rm -rf x{1..9}", "rm x{1..100000}.txt",
                "rm -rf /tmp/x{1..100}",
                "rm -rf \"/{etc,usr}\"",
                "rm -rf '/{etc,usr}'", "rm a/{b}", "chmod -R 700 {a,b}", "echo /{etc,usr}")) {
    expect_true(is.na(risks(cmd)$irreversible), label = cmd)
  }
})

test_that("a find that removes files is judged by where it starts, however it removes them", {
  for (cmd in c("find ~/Documents -delete", "find ~/Documents -exec rm -rf {} +", "find / -exec rm -rf {} +",
                "find ~ -type f -exec rm {} +", "find ~ -type f -exec rm {} \\;", "find /etc -execdir unlink {} \\;",
                "find ~ -exec env A=1 rm {} +", "find ~ -exec sh -c 'rm \"$1\"' _ {} \\;",
                "find ~/Documents -type f -print0 | xargs -0 rm -f", "find ~ | grep x | xargs rm",
                "find ~ | xargs -I{} sh -c 'rm {}'", "find ~ | parallel rm", "find /{etc,usr} | xargs rm",
                "sudo -u joe true; find ~ | xargs timeout 5 rm")) {
    expect_false(is.na(risks(cmd)$irreversible), label = cmd)
  }
  for (cmd in c("find . -name '*.o' -exec rm {} +", "find . -name '*.o' | xargs rm", "find build | parallel rm",
                "find ~ -name x -exec cat {} +", "find ~ | xargs ls", "find ~ > list.txt; ls | xargs rm",
                "find ~ -name x | head", "find ~ -exec ls {} \\; ; rm x", "find ~ -name x && echo y | xargs rm")) {
    expect_true(is.na(risks(cmd)$irreversible), label = cmd)
  }
})

test_that("a find by name is judged by the files its actions reach", {
  protected <- c("DESCRIPTION", "NAMESPACE", "tests/", "AGENTS.md")
  hit <- function(cmd, ...) harnessr:::ag_shell_writes_protected(cmd, protected, roots = "/work", ...)$deny
  # These leave the protected files out, or only read them.
  for (cmd in c("find . \\( -path ./tests -o -path ./.git \\) -prune -o -name '*.o' -delete",
                "find . -type f ! \\( -name DESCRIPTION -o -name NAMESPACE \\) -name '*.bak' -delete",
                "find . -path ./tests -a -prune -o -name '*.o' -exec rm {} +",
                "find . -name DESCRIPTION -exec cp {} /tmp/backup/ \\;",
                "find . -name DESCRIPTION -exec cp -t /tmp/backup {} +",
                "find . -name DESCRIPTION -execdir cp {} DESCRIPTION.bak \\;",
                "find . -name DESCRIPTION -exec rsync -a {} /tmp/backup/ \\;",
                "find . -name DESCRIPTION -exec perl -ne print {} \\;",
                "find . -name DESCRIPTION -exec sh -c 'cat \"$1\"' _ {} \\;",
                "find . -name DESCRIPTION -exec rm build.log \\;",
                "find . -name DESCRIPTION -print -o -name '*.o' -delete",
                "find . -name '*.o' -delete -o -name DESCRIPTION -print",
                "find . -name 'DESC*' ! -name DESCRIPTION -delete",
                "find . -not -path './tests/*' -not -name DESCRIPTION -type f -name 'x*' -delete",
                "find . -path ./old/DESCRIPTION -delete", "find . -name DESCRIPTION.bak -delete",
                "find . -newer DESCRIPTION -name '*.o' -delete", "find . -name 'a*' -delete",
                "find . -name '*.md' -delete", "find . -name \"$n\" -delete")) {
    expect_false(hit(cmd), label = cmd)
  }
  for (cmd in c("find . \\( -name DESCRIPTION -o -name '*.o' \\) -delete",
                "find . -name '*.o' -o -name DESCRIPTION -delete",
                "find . ! -name '*.o' -name DESCRIPTION -exec rm {} \\;",
                "find . ! -name DESCRIPTION -o -delete", "find . ! ! -name DESCRIPTION -delete",
                "find . ! \\( ! -name DESCRIPTION \\) -delete",
                "find . -path ./tests -prune -exec rm -rf {} +", "find . -type d -name tests -exec rm -rf {} +",
                "find . -path './tests/*' ! -name 'helper*' -delete", "find . -path '*/tests/*' -delete",
                "find . -path ./tests/testthat/a.R -delete", "find . -regex '.*/DESCRIPTION' -delete",
                "find . -name NAMESPACE -print -exec cp /tmp/n {} \\;", "find . -name DESCRIPTION -exec mv {} /tmp \\;",
                "find . -name DESCRIPTION -exec env sed -i s/a/b/ {} +",
                "find . -name DESCRIPTION -exec sh -c 'rm \"$1\"' _ {} \\;",
                "find . -name DESCRIPTION -exec sh -c 'echo x > {}' \\;", "find . -ipath ./description -delete",
                "find . -name '*.o' -delete , -name DESCRIPTION -delete")) {
    expect_true(hit(cmd), label = cmd)
  }
})

test_that("a package manager's other ways to fetch are network commands", {
  for (cmd in c("python -m uv pip install x", "python3 -I -m uv sync", "python -m pipenv install",
                "python -muv add x", "python -mconda install x", "python -X dev -m pip download x",
                "python -W ignore -m pip3 install x",
                "go install x@latest", "go install -v example.org/x@v1", "go run x@latest", "go -C sub get x",
                "npx x", "npx -y create-app", "npx -p x y", "bunx x", "uvx ruff", "npm exec x", "npm create vite",
                "npm init vite", "npm --loglevel error ci", "yarn create app", "pnpm -w add x",
                "pnpm --filter web add x", "pipx run x", "uv tool run x", "pipenv install", "pdm add x",
                "poetry lock", "bundle add x", "bundle", "cargo +nightly fetch", "rustup update",
                "yarn --cwd web", "yarn workspace web add x", "composer install", "docker pull x",
                "npx x --offline")) {
    expect_identical(risks(cmd)$network, "install", label = cmd)
  }
  for (cmd in c("go install ./...", "go install", "go run . a@b", "go -C sub build", "npx --no-install eslint .",
                "npx --version", "npm init -y", "npm --prefix web run ci", "yarn --cwd web test",
                "yarn workspace web test", "pipenv run pytest", "pdm run test", "poetry run pytest",
                "poetry build", "bundle exec rake", "bundle --version", "cargo +nightly build", "rustup show",
                "docker build .", "python -m uv pip list", "python -c 'x' -m pip download", "python -m venv x",
                "python -m build --wheel", "python -Wignore x.py")) {
    expect_true(is.na(risks(cmd)$network), label = cmd)
  }
})

test_that("a find whose pattern holds a protected name between wildcards is a write", {
  protected <- c("DESCRIPTION", "NAMESPACE", "tests/", ".github/", "AGENTS.md")
  hit <- function(cmd, ...) harnessr:::ag_shell_writes_protected(cmd, protected, roots = "/work", ...)$deny
  for (cmd in c("find . -name '*DESCRIPTION*' -delete", "find . -name '*NAMESPACE*' -exec sed -i s/a/b/ {} +",
                "find . -name '*tests*' -exec rm -r {} +", "find . -path '*DESCRIPTION*' -delete",
                "find . -regex '.*DESCRIPTION.*' -delete", "find . -iname '*description*' -delete",
                "find . -wholename '*DESCRIPTION*' -exec rm {} +", "find . -name '*AGENTS*' -delete",
                "find . -name '*github*' -exec rm -r {} +", "find . -path '*tests*' -delete",
                "find . -path '*tests*.R' -delete", "find . -name '[D]ESCRIPTION*' -delete",
                "find . -regex '.*/\\(DESCRIPTION\\|NAMESPACE\\)' -delete", "find . -regex './DESC.*' -delete",
                "find . -regextype posix-extended -regex '.*(DESCRIPTION|NAMESPACE).*' -delete",
                "find . -iregex '.*description.*' -delete", "find . -regex '.*tests.*\\.R' -delete",
                "find . -regex '.*/AGENTS[.]md' -delete", "find . -regex '^.*DESCRIPTION$' -delete",
                "find . -path './[t]ests' -exec rm -r {} +", "find . -path './test?' -exec rm -r {} +")) {
    expect_true(hit(cmd), label = cmd)
  }
  # A pattern of wildcards alone, one that matches other files, and one that
  # leaves the protected files out.
  for (cmd in c("find . -name '*.md' -delete", "find . -name '*' -delete", "find . -regex '.*\\.md' -delete",
                "find . -regex '.*' -delete", "find . -regex '.*DESCRIPTION\\.bak' -delete",
                "find . -name '*DESCRIPTION*.bak' -delete", "find . -path '*DESCRIPTION*.bak' -delete",
                "find . -path '*tests_old*' -delete", "find . -regex '.*tests_old/.*' -delete",
                "find . -name '*latests*' -delete", "find . -regex '.*\\.\\(o\\|so\\)' -delete",
                "find . ! -name '*DESCRIPTION*' -name '*.o' -delete", "find . ! -regex '.*DESCRIPTION.*' -delete",
                "find . -path '*tests*' -prune -o -name '*.o' -delete", "find . -name '*DESCRIPTION*' -print",
                "find . -regex '.*/tests.*' -prune -o -name '*.o' -delete",
                "find . -name '*DESCRIPTION*' -exec cat {} +", "find src -name '*DESCRIPTION*' -delete",
                "find . -path './[a]bc' -delete", "find . -regex './abc' -delete", "find . -regex '(((' -delete")) {
    expect_false(hit(cmd), label = cmd)
  }
  # A file known not to be there is matched by no pattern.
  expect_false(hit("find . -name '*AGENTS*' -delete", absent = "AGENTS.md"))
  expect_false(hit("find . -regex '.*AGENTS.*' -delete", absent = "AGENTS.md"))
})

test_that("a command another command is told to run is read for its name and for what it writes", {
  protected <- c("DESCRIPTION", "tests/")
  hit <- function(cmd) harnessr:::ag_shell_writes_protected(cmd, protected, roots = "/work")$deny
  verbs <- function(cmd) vapply(harnessr:::ag_shell_commands(cmd), `[[`, "", "verb")
  # One table for both readers, so that neither knows a form the other does not.
  forms <- c("sed '1e %s' a", "sed '/x/e %s' a", "git -c alias.x='!%s' x", "git config alias.x '!%s'",
             "git -c core.editor='%s' commit", "git bisect run %s", "git bisect run sh -c '%s'",
             "git difftool -yx '%s'", "git grep -O'%s' x", "git rebase -x '%s' HEAD~2", "git rebase -ix '%s' HEAD~2",
             "git submodule foreach '%s'", "git submodule foreach %s", "make SHELL='%s'",
             "sort --compress-program='%s' a", "rg --pre '%s' x", "timeout 5 git bisect run %s",
             "sh -c \"git -c alias.x='!%s' x\"", "awk 'BEGIN { system(\"%s\") }'", "find . -exec %s {} +",
             "sh -c '%s'")
  for (form in forms) {
    for (do in c("rm", "touch", "tee")) {
      told <- sprintf(form, paste(do, "tests/testthat/test-a.R"))
      expect_true(do %in% verbs(told), label = told)
      expect_true(hit(told), label = told)
    }
    # Reading a protected file, and writing another, are not refused.
    for (do in c("cat tests/testthat/test-a.R", "rm R/old.R")) {
      if (startsWith(form, "find") && startsWith(do, "rm")) next
      expect_false(hit(sprintf(form, do)), label = sprintf(form, do))
    }
  }
  for (cmd in c("cd tests && git bisect run rm testthat/test-a.R", "f=tests/a.R; git bisect run rm $f",
                "git bisect run sh -c \"rm tests/a.R; ls\"", "git bisect run git bisect run rm tests/a.R",
                # The paths come from the pipeline.
                "echo tests/testthat/test-a.R | xargs git bisect run rm",
                "ls tests/testthat/* | xargs git -c alias.z=\"!rm\" z", "ls tests/* | xargs git submodule foreach rm",
                "ls tests/* | xargs -I{} git bisect run rm {}", "xargs git bisect run rm <<< tests/a.R")) {
    expect_true(hit(cmd), label = cmd)
  }
  for (cmd in c("sed -n '1,5p' tests/testthat/test-a.R", "sed 's/e/x/' tests/testthat/test-a.R", "git diff tests/",
                "git log tests/testthat/test-a.R", "git bisect run Rscript tests/testthat.R",
                "git rebase -x 'make test' HEAD~2", "sort tests/testthat/x.txt", "rg foo tests/", "make test",
                "make SHELL='/bin/bash -o pipefail' test", "git add R/a.R && git commit -m 'tests/ fixed'",
                "git bisect run sh -c 'grep x tests/a.R > out.txt'", "git -c core.quotepath=false diff tests",
                "d=out; git bisect run cp tests/a.R $d", "sed -i 's/a/b/' R/a.R",
                "ls tests/* | xargs git bisect run cat", "ls tests/* | xargs git -c alias.z='!wc -l' z",
                "ls tests/* | xargs git add", "ls R/* | xargs git bisect run rm")) {
    expect_false(hit(cmd), label = cmd)
  }
})
