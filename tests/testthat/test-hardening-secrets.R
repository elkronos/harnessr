# Credentials: hr_step_command() hides variables that look like credentials
# from the program it runs, and mask_secrets masks key-shaped strings in the
# copies harnessr stores and prints.

sec_rscript <- file.path(R.home("bin"), "Rscript")

# A step that prints the named variables, each as NAME=value, one a line.
sec_env_step <- function(vars) {
  code <- sprintf("for (v in c(%s)) cat(v, '=', Sys.getenv(v), '\\n', sep = '')",
                  paste0("'", vars, "'", collapse = ", "))
  hr_step_command("env", c(sec_rscript, "-e", code))
}

sec_seen <- function(out) {
  lines <- strsplit(out$check$stdout, "\n", fixed = TRUE)[[1]]
  vals <- sub("^[^=]*=", "", lines)
  stats::setNames(vals, sub("=.*$", "", lines))
}

test_that("a variable matching each pattern is hidden from the program, and put back", {
  vars <- c(HRT_SVC_API_KEY = "v-api-key-1", HRT_SVC_TOKEN = "v-token-2",
            HRT_SVC_SECRET = "v-secret-3", HRT_SVC_PASSWORD = "v-password-4",
            HRT_SVC_PAT = "v-pat-5", HRT_SVC_SECRET_ACCESS_KEY = "v-sak-6",
            hrt_lower_token = "v-lower-7", HRT_PLAIN = "plain-8")
  withr::local_envvar(vars)
  seen <- sec_seen(sec_env_step(names(vars))(list(), list()))
  expect_identical(unname(seen[setdiff(names(vars), "HRT_PLAIN")]), rep("", 7L))
  expect_identical(unname(seen["HRT_PLAIN"]), "plain-8")
  expect_identical(Sys.getenv("HRT_SVC_TOKEN"), "v-token-2")
  expect_identical(Sys.getenv("HRT_SVC_API_KEY"), "v-api-key-1")
})

test_that("names ending in _SECRET_KEY, _PASSWD and _CREDENTIALS are hidden by default", {
  vars <- c(STRIPE_SECRET_KEY = "sk-stripe-made-up-1", DB_PASSWD = "made-up-passwd-2",
            AWS_CREDENTIALS = "made-up-creds-3", HRT_SVC_CREDENTIAL = "made-up-cred-4",
            hrt_lower_passwd = "made-up-lower-5", HRT_SECRET_KEYRING = "keyring-6",
            HRT_CREDENTIALS_DIR = "creds-dir-7")
  withr::local_envvar(vars)
  seen <- sec_seen(sec_env_step(names(vars))(list(), list()))
  expect_identical(unname(seen[names(vars)[1:5]]), rep("", 5L))
  # Only the end of the name counts.
  expect_identical(unname(seen[c("HRT_SECRET_KEYRING", "HRT_CREDENTIALS_DIR")]),
                   c("keyring-6", "creds-dir-7"))
  # Put back after the call.
  expect_identical(Sys.getenv("STRIPE_SECRET_KEY"), "sk-stripe-made-up-1")
  expect_identical(Sys.getenv("DB_PASSWD"), "made-up-passwd-2")
  expect_identical(Sys.getenv("AWS_CREDENTIALS"), "made-up-creds-3")
})

test_that("a URL with a password is visible by default and hidden when asked", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  vars <- c(DATABASE_URL = "postgres://u:p@h/db", HRT_PLAIN_URL = "https://example.org/x",
            HRT_USER_URL = "https://u@example.org/x", HRT_PORT_URL = "postgres://h:5432/db")
  withr::local_envvar(vars)
  step <- sec_env_step(names(vars))
  expect_identical(sec_seen(step(list(), list())), vars)
  hr_options(command_hide_url_credentials = TRUE)
  tr <- hr_trace()
  seen <- sec_seen(step(list(), list(trace = tr)))
  expect_identical(unname(seen["DATABASE_URL"]), "")
  # A URL with no user, a user and no password, or a port is not hidden.
  expect_identical(seen[-1], vars[-1])
  expect_identical(Sys.getenv("DATABASE_URL"), "postgres://u:p@h/db")
  expect_false(grepl("u:p@h", as.character(as_json(tr)), fixed = TRUE))
  expect_identical(hr_options("command_hide_url_credentials"), TRUE)
  expect_error(hr_options(command_hide_url_credentials = NA), class = "gr_bad_option")
  expect_error(hr_options(command_hide_url_credentials = "yes"), class = "gr_bad_option")
  expect_error(hr_options(command_hide_url_credentials = c(TRUE, FALSE)),
               class = "gr_bad_option")
})

test_that("the provider variables and api_headers values are hidden", {
  withr::local_envvar(c(GITHUB_PAT = "gh-pat-value", OPENAI_API_KEY = "sk-not-real",
                        HRT_GATEWAY = "gateway-secret-value"))
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  hr_options(api_headers = c("api-key" = Sys.getenv("HRT_GATEWAY")))
  seen <- sec_seen(sec_env_step(c("GITHUB_PAT", "OPENAI_API_KEY", "HRT_GATEWAY"))(list(), list()))
  expect_identical(unname(seen), c("", "", ""))
})

test_that("a short api_headers value hides no variable", {
  withr::local_envvar(c(HRT_FLAG = "true", HRT_TEAM = "finance", HRT_GW = "gateway-key-0123"))
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  hr_options(api_headers = c("X-Debug" = "true", "X-Team" = "finance",
                             "api-key" = "gateway-key-0123"))
  seen <- sec_seen(sec_env_step(c("HRT_FLAG", "HRT_TEAM", "HRT_GW"))(list(), list()))
  expect_identical(unname(seen), c("true", "finance", ""))
})

test_that("the variable behind options(harnessr.api_key) is hidden", {
  withr::local_envvar(c(HRT_LLM_KEY = "sk-live-0123456789abcdefghij", HRT_SHORT = "abc"))
  withr::local_options(harnessr.api_key = Sys.getenv("HRT_LLM_KEY"))
  seen <- sec_seen(sec_env_step(c("HRT_LLM_KEY", "HRT_SHORT"))(list(), list()))
  expect_identical(unname(seen), c("", "abc"))
  # A key shorter than 8 characters hides nothing.
  withr::local_options(harnessr.api_key = "abc")
  seen <- sec_seen(sec_env_step("HRT_SHORT")(list(), list()))
  expect_identical(unname(seen), "abc")
})

test_that("an api_headers value that is not valid UTF-8 does not stop a command step", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  bad <- rawToChar(as.raw(c(0xff, 0xfe, 0x41:0x47)))
  hr_options(api_headers = list(z = bad))
  out <- hr_step_command("echo", c(sec_rscript, "-e", "cat('hi')"))(list(), list())
  expect_identical(out$check$status, "passed")
  expect_identical(out$check$stdout, "hi")
})

test_that("a name the user adds is hidden, and the count is recorded", {
  withr::local_envvar(c(HRT_REGION = "eu-west", HRT_OTHER = "kept", HRT_X_TOKEN = "t-1"))
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  step <- sec_env_step(c("HRT_REGION", "HRT_OTHER"))
  tr <- hr_trace()
  out <- step(list(), list(trace = tr))
  expect_identical(unname(sec_seen(out)), c("eu-west", "kept"))
  before <- tr$steps[[1]]$detail$hidden_env
  hr_options(command_hide_env = "^hrt_region$")
  tr <- hr_trace()
  out <- step(list(), list(trace = tr))
  expect_identical(unname(sec_seen(out)), c("", "kept"))
  expect_identical(tr$steps[[1]]$detail$hidden_env, before + 1L)
  expect_identical(tr$steps[[1]]$detail$hidden_env, length(harnessr:::command_hidden_env()))
  # The count only: no name and no value reaches the trace.
  txt <- as.character(as_json(tr))
  expect_false(grepl("HRT_REGION", txt, fixed = TRUE))
  expect_false(grepl("eu-west", txt, fixed = TRUE))
  expect_null(out$check$hidden_env)
  expect_error(hr_options(command_hide_env = "("), class = "gr_bad_option")
  expect_error(hr_options(command_hide_env = NA_character_), class = "gr_bad_option")
})

test_that("command_temp_home gives the program an empty HOME and puts HOME back", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  home <- Sys.getenv("HOME")
  step <- hr_step_command("home", c(sec_rscript, "-e",
    "h <- Sys.getenv('HOME'); cat(h, length(list.files(h, all.files = TRUE, no.. = TRUE)), sep = '|')"))
  out <- step(list(), list())$check$stdout
  expect_identical(sub("\\|.*$", "", out), home)
  hr_options(command_temp_home = TRUE)
  out <- step(list(), list())$check$stdout
  parts <- strsplit(out, "|", fixed = TRUE)[[1]]
  expect_false(identical(parts[1], home))
  expect_identical(parts[2], "0")
  expect_false(dir.exists(parts[1]))
  expect_identical(Sys.getenv("HOME"), home)
})

# Planted keys of the common shapes, each built here so no file holds one.
sec_keys <- function() {
  c(openai = paste0("sk-proj-", strrep("a1B2", 12)),
    anthropic = paste0("sk-ant-api03-", strrep("Xy9_", 10)),
    github = paste0("ghp_", strrep("Ab3d", 9)),
    github_pat = paste0("github_pat_", strrep("11AbC", 6)),
    aws = paste0("AKIA", "IOSFODNN7EXAMPLE"),
    google = paste0("AIza", strrep("Sy9-", 8), "abc"),
    slack = paste0("xoxb-", "1234567890-abcdefghij"),
    hf = paste0("hf_", strrep("qWeR", 9)),
    jwt = paste0("eyJ", strrep("hbGciOi", 2), ".", strrep("eyJzdWIi", 2), ".",
                 strrep("SflKxwRJ", 2)),
    bearer = paste0("Bearer ", strrep("tOkEn.", 5)))
}

test_that("masking replaces planted keys of common shapes and leaves ordinary text alone", {
  keys <- sec_keys()
  for (nm in names(keys)) {
    m <- harnessr:::mask_secrets(paste("before", keys[[nm]], "after"))
    expect_identical(m$n, 1L, info = nm)
    expect_false(grepl(sub("^Bearer ", "", keys[[nm]]), m$text, fixed = TRUE), info = nm)
    expect_match(m$text, "^before .*<masked> after$", info = nm)
  }
  plain <- c("The task-management-system-overview has a risk-free path.",
             "Revenue was 45.2 million dollars in 2024; ask the AKIA team.",
             "sk-short and ghp_tiny and Bearer abc are not keys.",
             "eyJ alone is not a token, nor is hf_x.")
  m <- harnessr:::mask_secrets(plain)
  expect_identical(m$text, plain)
  expect_identical(m$n, 0L)
  # A hidden variable's value is masked wherever it appears.
  m <- harnessr:::mask_secrets("value=gateway-secret-value!", values = "gateway-secret-value")
  expect_identical(m$text, "value=<masked>!")
})

test_that("command output is masked only when asked, and the hash is of the output as printed", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  key <- sec_keys()[["openai"]]
  step <- hr_step_command("leak", c(sec_rscript, "-e",
    sprintf("cat('key %s here'); message('err %s')", key, key)))
  tr <- hr_trace()
  plain <- step(list(), list(trace = tr))$check
  expect_identical(plain$stdout, sprintf("key %s here", key))
  expect_null(tr$steps[[1]]$detail$masked)
  hash <- tr$steps[[1]]$detail$stdout_hash
  hr_options(mask_secrets = TRUE)
  tr <- hr_trace()
  masked <- step(list(), list(trace = tr))$check
  expect_identical(masked$stdout, "key <masked> here")
  expect_false(grepl(key, masked$stderr, fixed = TRUE))
  expect_identical(tr$steps[[1]]$detail$masked, 2L)
  expect_identical(tr$steps[[1]]$detail$stdout_hash, hash)
})

test_that("a saved trace and a printed trace are masked only when asked", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  key <- sec_keys()[["anthropic"]]
  cl <- hr_mock_client(function(m, p) stop(sprintf("Incorrect API key provided: %s", key)))
  tr <- hr_trace()
  hr_call(cl, sprintf("my key is %s", key), trace = tr)
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  # Off: the file is what as_json() writes plus the session's utc_offset, byte
  # for byte, and the print shows the text.
  hr_trace_save(tr, f)
  expect_identical(paste(readLines(f), collapse = "\n"),
                   as.character(as_json(c(harnessr:::trace_as_list(tr),
                                          list(utc_offset = tr$utc_offset)))))
  expect_true(any(grepl(key, capture.output(print(tr)), fixed = TRUE)))
  hr_options(mask_secrets = TRUE)
  hr_trace_save(tr, f)
  saved <- jsonlite::read_json(f)
  expect_false(any(grepl(key, readLines(f), fixed = TRUE)))
  expect_identical(saved$masked, 3L)
  expect_identical(saved$steps[[1]]$prompt[[1]]$content, "my key is <masked>")
  # The trace in the session, and the step's replay key, are as they were.
  expect_identical(tr$steps[[1]]$prompt[[1]]$content, sprintf("my key is %s", key))
  expect_identical(saved$steps[[1]]$replay_key, tr$steps[[1]]$replay_key)
  out <- capture.output(print(tr))
  expect_false(any(grepl(key, out, fixed = TRUE)))
  expect_true(any(grepl("^  masked: 1 key-shaped string\\(s\\)$", out)))
})

test_that("masking changes no cache or replay key", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  key <- sec_keys()[["github"]]
  cl <- hr_mock_client(function(m, p) "an answer")
  a <- hr_trace()
  hr_call(cl, sprintf("token %s", key), trace = a)
  hr_options(mask_secrets = TRUE)
  b <- hr_trace()
  hr_call(cl, sprintf("token %s", key), trace = b)
  expect_identical(a$steps[[1]]$replay_key, b$steps[[1]]$replay_key)
  expect_identical(a$steps[[1]]$prompt, b$steps[[1]]$prompt)
  # A replay of the masked file finds its reply by the recorded key.
  f <- tempfile(fileext = ".json")
  on.exit(unlink(f), add = TRUE)
  hr_trace_save(b, f)
  rp <- hr_replay_client(f)
  expect_identical(hr_call(rp, sprintf("token %s", key))$text, "an answer")
})

# --- command_env_keep: the program sees only the variables kept ---------------

# A step that prints the name of every variable the program sees, one a line.
sec_names_step <- function() {
  hr_step_command("names", c(sec_rscript, "-e", "cat(names(Sys.getenv()), sep = '\\n')"))
}

test_that("with command_env_keep only the kept variables reach the program", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  vars <- c(HRT_KEEP_A = "kept-a", HRT_DROP_B = "dropped-b", HRT_KEEP_X_TOKEN = "kept-token",
            HRT_KEEPER = "not-whole-name")
  withr::local_envvar(vars)
  # R sets HOME itself on Windows, so there the value must not be this one.
  windows <- .Platform$OS.type == "windows"
  if (windows) withr::local_envvar(c(HOME = "C:/made-up-home"))
  keep <- c("PATH", "R_HOME", "HRT_KEEP_.*")
  hr_options(command_env_keep = keep)
  seen <- sec_seen(sec_env_step(c(names(vars), "HOME"))(list(), list()))
  expect_identical(unname(seen["HRT_KEEP_A"]), "kept-a")
  # A kept name a pattern would hide is shown.
  expect_identical(unname(seen["HRT_KEEP_X_TOKEN"]), "kept-token")
  # The rest are hidden: an entry matches the whole name, and R does not
  # set HOME itself.
  expect_identical(unname(seen[c("HRT_DROP_B", "HRT_KEEPER", if (!windows) "HOME")]), rep("", if (windows) 2L else 3L))
  expect_false(identical(unname(seen["HOME"]), Sys.getenv("HOME")))
  # From inside an R program: no variable of this session that the list does
  # not keep, except the ones R's own start-up sets and the one macOS sets in
  # every process.
  child <- strsplit(sec_names_step()(list(), list())$check$stdout, "\n", fixed = TRUE)[[1]]
  parent <- names(Sys.getenv())
  leaked <- setdiff(intersect(child, parent), parent[harnessr:::command_env_kept(parent, keep)])
  expect_false(any(c(names(vars)[c(2, 4)], if (!windows) "HOME") %in% leaked))
  expect_true(all(grepl("^(R_|_R_)", leaked) |
                    leaked %in% c("EDITOR", "LD_LIBRARY_PATH", "LN_S", "MAKE", "PAGER", "PWD",
                                  "SED", "SHLVL", "TAR", "DYLD_FALLBACK_LIBRARY_PATH",
                                  "R_SESSION_TMPDIR", "__CF_USER_TEXT_ENCODING",
                                  if (windows) c("HOME", "CURL_CA_BUNDLE", "MSYS2_ENV_CONV_EXCL"))), info = paste(leaked, collapse = " "))
  expect_identical(Sys.getenv("HRT_DROP_B"), "dropped-b")
})

test_that("GOOGLE_APPLICATION_CREDENTIALS is hidden by default and shown when kept", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  path <- "/made/up/hrt-service-account.json"
  withr::local_envvar(c(GOOGLE_APPLICATION_CREDENTIALS = path))
  step <- sec_env_step("GOOGLE_APPLICATION_CREDENTIALS")
  expect_identical(unname(sec_seen(step(list(), list()))), "")
  hr_options(command_env_keep = c("PATH", "R_HOME", "GOOGLE_APPLICATION_CREDENTIALS"))
  expect_identical(unname(sec_seen(step(list(), list()))), path)
  expect_identical(Sys.getenv("GOOGLE_APPLICATION_CREDENTIALS"), path)
})

test_that("with command_env_keep a program without R's start-up sees exactly the kept names", {
  # env(1) prints the environment it was given; Windows has no such
  # program, so this part runs on Unix-alikes only.
  skip_on_os("windows")
  env_prog <- Sys.which("env")
  skip_if(!nzchar(env_prog), "no env program")
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  withr::local_envvar(c(HRT_KEEP_A = "kept-a", HRT_DROP_B = "dropped-b"))
  hr_options(command_env_keep = c("PATH", "HRT_KEEP_.*"))
  out <- hr_step_command("env", unname(env_prog))(list(), list())$check
  got <- sub("=.*$", "", strsplit(out$stdout, "\n", fixed = TRUE)[[1]])
  # The shell that starts the program adds PWD, SHLVL and `_`; the step adds
  # the three variables that keep a child R from reading ~/.Renviron and
  # ~/.Rprofile, which hold paths, not secrets.
  expect_setequal(setdiff(got, c("PWD", "SHLVL", "_", "OLDPWD")),
                  c("PATH", "HRT_KEEP_A", "R_ENVIRON_USER", "R_PROFILE_USER", "R_LIBS"))
})

test_that("a provider variable or a key value is shown only when kept by its exact name", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  withr::local_envvar(c(OPENAI_API_KEY = "sk-not-real-made-up", HRT_GATEWAY = "gateway-made-up-1",
                        HRT_X_TOKEN = "made-up-token", HRT_PLAIN = "plain"))
  hr_options(api_headers = c("api-key" = "gateway-made-up-1"))
  step <- sec_env_step(c("OPENAI_API_KEY", "HRT_GATEWAY", "HRT_X_TOKEN", "HRT_PLAIN"))
  hr_options(command_env_keep = ".*")
  expect_identical(unname(sec_seen(step(list(), list()))),
                   c("", "", "made-up-token", "plain"))
  hr_options(command_env_keep = c(".*", "OPENAI_API_KEY", "HRT_GATEWAY"))
  expect_identical(unname(sec_seen(step(list(), list()))),
                   c("sk-not-real-made-up", "gateway-made-up-1", "made-up-token", "plain"))
  # A pattern that happens to match the name is not its exact name.
  hr_options(command_env_keep = c(".*", "OPENAI_API_KE[Y]", "HRT_GATEWA."))
  expect_identical(unname(sec_seen(step(list(), list())))[1:2], c("", ""))
})

test_that("the keep list ignores case on Windows only", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  nm <- c("HRT_KEEP_A", "hrt_keep_b", "Path")
  kept <- harnessr:::command_env_kept
  expect_identical(kept(nm, c("HRT_KEEP_.*", "PATH"), windows = FALSE), c(TRUE, FALSE, FALSE))
  expect_identical(kept(nm, c("HRT_KEEP_.*", "PATH"), windows = TRUE), c(TRUE, TRUE, TRUE))
  # The exact-name rule for a provider variable follows the same case rule.
  withr::local_envvar(c(OPENAI_API_KEY = "sk-not-real-made-up", HRT_PLAIN = "plain"))
  hr_options(command_env_keep = c("openai_api_key", "hrt_plain"))
  unix <- harnessr:::command_hidden_env(windows = FALSE)
  win <- harnessr:::command_hidden_env(windows = TRUE)
  expect_true(all(c("OPENAI_API_KEY", "HRT_PLAIN") %in% names(unix)))
  expect_false(any(c("OPENAI_API_KEY", "HRT_PLAIN") %in% names(win)))
  # Only the credentials among the hidden variables are marked secret.
  expect_identical(unname(attr(unix, "secret")[names(unix) == "OPENAI_API_KEY"]), TRUE)
  expect_identical(unname(attr(unix, "secret")[names(unix) == "HRT_PLAIN"]), FALSE)
  # command_temp_home points USERPROFILE at the folder too on Windows.
  expect_identical(harnessr:::command_home_vars(windows = TRUE), c("HOME", "USERPROFILE"))
  expect_identical(harnessr:::command_home_vars(windows = FALSE), "HOME")
})

test_that("command_temp_home sets USERPROFILE on Windows and puts it back", {
  # Windows CI exercises the native choice. Elsewhere select the same
  # variables and still run the real child process and restoration code.
  if (.Platform$OS.type != "windows") {
    vars <- harnessr:::command_home_vars
    testthat::local_mocked_bindings(command_home_vars = function() vars(windows = TRUE),
                                    .package = "harnessr")
  }
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  before <- Sys.getenv("USERPROFILE")
  hr_options(command_temp_home = TRUE)
  out <- hr_step_command("up", c(sec_rscript, "-e", "cat(Sys.getenv('USERPROFILE'))"))(
    list(), list())$check$stdout
  expect_true(nzchar(out))
  expect_false(identical(out, before))
  expect_identical(Sys.getenv("USERPROFILE"), before)
})

test_that("every hidden variable is put back after a run, a timeout and an error", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  withr::local_envvar(c(HRT_KEEP_A = "kept-a", HRT_DROP_B = "dropped-b",
                        STRIPE_SECRET_KEY = "made-up-stripe-key"))
  run <- function(code, timeout = 60) {
    hr_step_command("r", c(sec_rscript, "-e", code), timeout = timeout)(list(), list())$check
  }
  for (keep in list(NULL, c("PATH", "R_HOME", "HRT_KEEP_.*"))) {
    hr_options(command_env_keep = keep, command_temp_home = !is.null(keep))
    info <- if (is.null(keep)) "default" else "keep list"
    env0 <- Sys.getenv()
    expect_identical(run("cat('ok')")$status, "passed", info = info)
    expect_identical(Sys.getenv(), env0, info = info)
    # A program that fails, or stops with an error.
    expect_identical(run("quit(status = 3)")$status, "failed", info = info)
    expect_identical(run("stop('made-up failure')")$status, "failed", info = info)
    expect_identical(Sys.getenv(), env0, info = info)
    # A program stopped at its time limit.
    expect_identical(run("Sys.sleep(30)", timeout = 1)$status, "timeout", info = info)
    expect_identical(Sys.getenv(), env0, info = info)
    # An error in R while the variables are hidden.
    during <- NULL
    with_mocked_bindings(
      expect_error(run("cat('ok')"), "made-up read failure", info = info),
      command_read = function(path) {
        during <<- Sys.getenv(c("STRIPE_SECRET_KEY", "HRT_DROP_B"))
        stop("made-up read failure")
      }, .package = "harnessr")
    expect_identical(unname(during[1]), "", info = info)
    expect_identical(unname(during[2]), if (is.null(keep)) "dropped-b" else "", info = info)
    expect_identical(Sys.getenv(), env0, info = info)
  }
})

test_that("under a keep list only credentials are masked in the output", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  withr::local_envvar(c(HRT_DIR = "/made/up/folder/path", HRT_SVC_TOKEN = "made-up-token-value"))
  hr_options(command_env_keep = c("PATH", "R_HOME"), mask_secrets = TRUE)
  out <- hr_step_command("p", c(sec_rscript, "-e",
    "cat('/made/up/folder/path', 'made-up-token-value')"))(list(), list())$check
  expect_identical(out$stdout, "/made/up/folder/path <masked>")
})

test_that("command_env_keep is checked when it is set", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  expect_null(hr_options("command_env_keep"))
  hr_options(command_env_keep = c(a = "PATH", b = "LC_.*"))
  expect_identical(hr_options("command_env_keep"), c("PATH", "LC_.*"))
  hr_options(command_env_keep = NULL)
  expect_null(hr_options("command_env_keep"))
  for (bad in list(character(0), NA_character_, "", "(", 1, TRUE)) {
    expect_error(hr_options(command_env_keep = bad), class = "gr_bad_option")
  }
})

test_that("failure messages are masked with the output, and stderr is hashed before masking", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  key <- sec_keys()[["github"]]
  f <- tempfile("hr-sec-test-", fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines(sprintf("testthat::test_that('leaks', stop('bad key %s'))", key), f)
  step <- hr_step_command("leak", c(sec_rscript, "-e", sprintf(
    "message('err %s'); testthat::test_file('%s', reporter = 'check')", key,
    gsub("\\\\", "/", f))), parse = "testthat")
  tr <- hr_trace()
  plain <- step(list(), list(trace = tr))$check
  expect_match(plain$failures$message, key, fixed = TRUE)
  hash <- tr$steps[[1]]$detail$stderr_hash
  expect_identical(hash, plain$stderr_hash)
  hr_options(mask_secrets = TRUE)
  tr <- hr_trace()
  masked <- step(list(), list(trace = tr))$check
  expect_identical(masked$failures$test, "leaks")
  expect_false(grepl(key, masked$failures$message, fixed = TRUE))
  expect_match(masked$failures$message, "<masked>", fixed = TRUE)
  expect_false(grepl(key, masked$stderr, fixed = TRUE))
  expect_identical(masked$stderr_hash, hash)
  expect_identical(masked$fingerprint, plain$fingerprint)
})

test_that("an argument equal to a hidden value never reaches the result or the trace", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  secret <- "made-up-argv-token-value"
  withr::local_envvar(c(HRT_ARGV_TOKEN = secret, HRT_ARGV_PLAIN = "plain-argv-value"))
  argv <- c(sec_rscript, "-e", "cat(commandArgs(TRUE), sep = '|')", secret,
            "plain-argv-value")
  visible <- hr_step_command("look", argv)
  held <- hr_step_command("held", argv, held = TRUE)
  for (mask in c(FALSE, TRUE)) {
    hr_options(mask_secrets = mask)
    info <- sprintf("mask_secrets = %s", mask)
    tr <- hr_trace()
    out <- visible(list(), list(trace = tr))
    out <- held(out, list(trace = tr))
    seen <- list(out$check$argv, attr(out, "hr_held")$held$argv)
    for (a in seen) {
      expect_identical(a[4:5], c("<masked>", "plain-argv-value"), info = info)
      expect_false(any(grepl(secret, a, fixed = TRUE)), info = info)
    }
    # The program got the value as written.
    expected <- if (mask) "<masked>|plain-argv-value" else paste0(secret, "|plain-argv-value")
    expect_identical(out$check$stdout, expected, info = info)
    notes <- Filter(function(s) identical(s$label, "step.command"), tr$steps)
    expect_length(notes, 2L)
    for (n in notes) {
      expect_identical(n$detail$argv_hash, harnessr:::hr_hash(out$check$argv), info = info)
    }
    expect_false(grepl(secret, as.character(as_json(tr)), fixed = TRUE), info = info)
    # With masking on, no stdout or stderr field holds it either.
    if (mask) {
      for (r in list(out$check, attr(out, "hr_held")$held)) {
        expect_false(grepl(secret, r$stdout, fixed = TRUE), info = info)
        expect_false(grepl(secret, r$stderr, fixed = TRUE), info = info)
      }
    }
  }
  # An argument with no hidden value, as before.
  plain <- hr_step_command("p", c(sec_rscript, "-e", "1"))(list(), list())$check
  expect_identical(plain$argv, c(sec_rscript, "-e", "1"))
})

test_that("the digest holds no secret, or part of one, under either setting and any limit", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  hidden <- "QXJ7mZ0pW4vK8rT2yU6eQXJ7"
  withr::local_envvar(c(HRT_DIGEST_TOKEN = hidden))
  keys <- sec_keys()[c("openai", "github", "hf")]
  f <- tempfile("hr-sec-digest-", fileext = ".R")
  on.exit(unlink(f), add = TRUE)
  writeLines(c(sprintf("testthat::test_that('leak %s', stop('bad %s'))", keys[["hf"]],
                       hidden),
               "testthat::test_that('plain', testthat::expect_true(TRUE))"), f)
  # The hidden value reaches the program as an argument, which it prints on
  # stdout and stderr between the key-shaped strings.
  code <- sprintf(paste0(
    "a <- commandArgs(TRUE)[1]; for (i in 1:40) cat('line', i, a, '%s\\n'); ",
    "message('err ', a, ' %s'); testthat::test_file('%s', reporter = 'check')"),
    keys[["openai"]], keys[["github"]], gsub("\\\\", "/", f))
  step <- hr_step_command("leak", c(sec_rscript, "-e", code, hidden), parse = "testthat")
  pieces <- function(x, n = 6L) substring(x, seq_len(nchar(x) - n + 1L),
                                          seq_len(nchar(x) - n + 1L) + n - 1L)
  frag <- unique(c(pieces(hidden), unlist(lapply(sub("^[a-z]+[-_]", "", keys), pieces))))
  for (mask in c(FALSE, TRUE)) {
    hr_options(mask_secrets = mask)
    r <- step(list(), list())$check
    expect_identical(nrow(r$failures), 1L)
    for (m in c(100:140, seq(150, 3000, by = 37))) {
      d <- hr_command_digest(r, max_chars = m)
      expect_lte(nchar(d), m)
      hit <- frag[vapply(frag, grepl, logical(1), x = d, fixed = TRUE)]
      expect(length(hit) == 0L, sprintf("mask_secrets = %s, max_chars = %d: %s", mask, m,
                                        paste(hit, collapse = ", ")))
    }
    expect_match(hr_command_digest(r), "<masked>", fixed = TRUE)
  }
})

test_that("the digest drops the first line of output a step cut to its last 64 KB", {
  secret <- paste0("sk-proj-", strrep("Zt9k", 10))
  # The secret ends 5 characters before the cut, so the stored tail starts
  # with its last 5 characters, which no mask can recognise.
  code <- sprintf("cat('%s', '\\n', strrep('c', 65536 - 11), '\\nEND\\n', sep = '')", secret)
  r <- hr_step_command("big", c(sec_rscript, "-e", code))(list(), list())$check
  expect_identical(nchar(r$stdout, type = "bytes"), 65536L)
  expect_true(startsWith(r$stdout, substring(secret, nchar(secret) - 4L)))
  d <- hr_command_digest(r, max_chars = 70000)
  expect_false(grepl(substring(secret, nchar(secret) - 4L), d, fixed = TRUE))
  expect_true(endsWith(d, "END"))
})

test_that("each line of a hidden value that spans lines is masked in failures and the digest", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  lines <- c("AAAAfirstlinesecretAAAA", "BBBBsecondlinesecretBBBB", "CCCCthirdlinesecretCCCC")
  withr::local_envvar(c(HRT_MULTI_SECRET = paste(lines, collapse = "\n")))
  # The program reads the value from a file, since the step hides the variable.
  v <- tempfile("hr-sec-multi-")
  f <- tempfile("hr-sec-multi-", fileext = ".R")
  on.exit(unlink(c(v, f)), add = TRUE)
  writeLines(lines, v)
  read <- sprintf("paste(readLines('%s'), collapse = '\\n')", gsub("\\\\", "/", v))
  writeLines(sprintf("testthat::test_that('t', stop(%s))", read), f)
  step <- hr_step_command("t", c(sec_rscript, "-e", sprintf(
    "testthat::test_file('%s', reporter = 'check')", gsub("\\\\", "/", f))),
    parse = "testthat")
  for (mask in c(FALSE, TRUE)) {
    hr_options(mask_secrets = mask)
    info <- sprintf("mask_secrets = %s", mask)
    r <- step(list(), list())$check
    expect_identical(nrow(r$failures), 1L, info = info)
    d <- hr_command_digest(r)
    for (ln in lines) expect_false(grepl(ln, d, fixed = TRUE), info = info)
    if (mask) {
      expect_false(grepl(lines[1], r$failures$message, fixed = TRUE), info = info)
      expect_match(r$failures$message, "<masked>", fixed = TRUE)
    }
  }
  # The 64 KB cut falls inside the value, so the stored tail starts in it.
  hr_options(mask_secrets = FALSE)
  code <- sprintf("cat(%s, '\\n', strrep('f', 65536 - 30), '\\nEND\\n', sep = '')", read)
  r <- hr_step_command("big", c(sec_rscript, "-e", code))(list(), list())$check
  expect_true(grepl(lines[3], r$stdout, fixed = TRUE))
  d <- hr_command_digest(r, max_chars = 70000)
  for (ln in lines) expect_false(grepl(ln, d, fixed = TRUE))
  expect_true(endsWith(d, "END"))
})

test_that("a hidden variable set again by ~/.Renviron does not reach a child R", {
  home <- withr::local_tempdir()
  renviron <- file.path(home, ".Renviron")
  writeLines("HRT_RENV_API_KEY=from-renviron", renviron)
  withr::local_envvar(c(HRT_RENV_API_KEY = "from-session", R_ENVIRON_USER = renviron))
  seen <- sec_seen(sec_env_step("HRT_RENV_API_KEY")(list(), list()))
  expect_identical(unname(seen["HRT_RENV_API_KEY"]), "")
  # The session's own setting is put back, and the child still finds the
  # packages of this session's library.
  expect_identical(Sys.getenv("R_ENVIRON_USER"), renviron)
  libs <- hr_step_command("libs", c(sec_rscript, "-e",
                                    "cat(requireNamespace('testthat', quietly = TRUE))"))
  expect_identical(libs(list(), list())$check$stdout, "TRUE")
})

test_that("a credential the keep list shows to programs is still masked and guarded", {
  old <- hr_options()
  on.exit(hr_options(old), add = TRUE)
  withr::local_envvar(c(HRT_SVC_TOKEN = "made-up-token-value", HRT_DIR = "/made/up/folder/path"))
  code <- "cat(Sys.getenv('HRT_SVC_TOKEN') == paste0('made-up-', 'token-value'), Sys.getenv('HRT_SVC_TOKEN'))"
  hr_options(command_env_keep = c("PATH", "R_HOME", "SystemRoot", "HRT_SVC_TOKEN", "HRT_DIR"),
             mask_secrets = TRUE, secret_guard = TRUE)
  expect_identical(hr_secrets_found("x made-up-token-value /made/up/folder/path"), "HRT_SVC_TOKEN")
  err <- expect_error(hr_call(hr_mock_client("ok"), "x made-up-token-value"), class = "hr_secret_outbound")
  expect_no_match(conditionMessage(err), "made-up-token-value", fixed = TRUE)
  # The program reads it, and what is kept of its output does not hold it.
  out <- hr_step_command("p", c(sec_rscript, "-e", code, "made-up-token-value"))(list(), list())$check
  expect_identical(out$stdout, "TRUE <masked>")
  expect_identical(out$argv[length(out$argv)], "<masked>")
  expect_false("HRT_SVC_TOKEN" %in% names(harnessr:::command_hidden_env()))
  # The digest masks it too when the result was kept as it was.
  hr_options(mask_secrets = FALSE)
  out <- hr_step_command("p", c(sec_rscript, "-e", code))(list(), list())$check
  expect_identical(out$stdout, "TRUE made-up-token-value")
  expect_no_match(hr_command_digest(out), "made-up-token-value", fixed = TRUE)
})
