# test-agent-sandbox-container.R: the container sandbox. These tests need a
# running Docker daemon (colima start) and an image, so they skip on CRAN and
# wherever docker does not answer. The mechanics (no network, the workspace
# the only writable mount, files kept yours, a timeout that removes the
# container) need only a shell, so they run in the image named by the
# HARNESSR_TEST_IMAGE variable when it is set, and in the sandbox's own image
# otherwise. Nothing here downloads an image.

container_image <- function() {
  img <- Sys.getenv("HARNESSR_TEST_IMAGE", harnessr:::ag_image_default())
  ok <- tryCatch({
    harnessr:::sandbox_container_preflight()
    harnessr:::sandbox_container_has_image(img)
  }, ag_no_container = function(e) FALSE)
  if (!ok) skip(sprintf("no Docker daemon, or the image '%s' is not built", img))
  img
}

ctoy <- function() harnessr:::ag_toy_repo(list("README.md" = "Toy.\n"))

test_that("without a daemon or image the container sandbox says how to get one", {
  skip_on_cran()
  expect_error(harnessr:::sandbox_container_preflight("no-such-docker-program"),
               class = "ag_no_container")
  expect_error(ag_sandbox(ctoy(), kind = "container", image = "harnessr-none:never",
                          docker = if (nzchar(Sys.which("docker"))) "docker" else "no-such"),
               class = "ag_no_container")
})

test_that("commands run in the workspace with no network, and files written stay yours", {
  skip_on_cran()
  img <- container_image()
  sb <- ag_sandbox(ctoy(), kind = "container", image = img)
  withr::defer(sb$dispose())
  expect_true(sb$isolates)
  res <- sb$exec(c("sh", "-c", "pwd; cat README.md; echo made > made.txt"), timeout = 60)
  expect_identical(res$status, "passed")
  expect_match(res$stdout, "/work")
  expect_match(res$stdout, "Toy.")
  expect_identical(sb$read("made.txt"), "made\n")
  expect_identical(unname(file.info(file.path(sb$root, "made.txt"))$uid),
                   as.integer(system2("id", "-u", stdout = TRUE)))
  expect_match(sb$diff(), "made.txt", fixed = TRUE)
  # No network: only the loopback device exists.
  net <- sb$exec(c("sh", "-c", "ls /sys/class/net"), timeout = 60)
  expect_identical(trimws(net$stdout), "lo")
  # The root is read-only; /tmp is writable and empty each time.
  ro <- sb$exec(c("sh", "-c", "touch /etc/x"), timeout = 60)
  expect_identical(ro$status, "failed")
  # Variables of this machine do not reach the container.
  withr::local_envvar(OPENAI_API_KEY = "sk-test-not-a-real-key")
  env <- sb$exec(c("sh", "-c", "echo key=${OPENAI_API_KEY:-none}"), timeout = 60)
  expect_match(env$stdout, "key=none")
})

test_that("a timeout removes the container", {
  skip_on_cran()
  img <- container_image()
  sb <- ag_sandbox(ctoy(), kind = "container", image = img)
  withr::defer(sb$dispose())
  started <- Sys.time()
  res <- sb$exec(c("sh", "-c", "sleep 60"), timeout = 3)
  took <- as.numeric(difftime(Sys.time(), started, units = "secs"))
  expect_true(took < 30, label = sprintf("took %.1f s", took))
  expect_false(identical(res$status, "passed"))
  left <- system2("docker", c("ps", "-q", "--filter", paste0("name=harnessr-", basename(sb$dir))),
                  stdout = TRUE)
  expect_identical(length(left), 0L)
})

test_that("a file changed on this machine is what the next container command reads", {
  skip_on_cran()
  img <- container_image()
  sb <- ag_sandbox(ctoy(), kind = "container", image = img)
  on.exit(sb$dispose(), add = TRUE)
  # Under colima's virtiofs a file replaced on the host could look old, or
  # missing, to a new container for a few seconds. Same-size edits are the
  # hard case: only the content differs.
  for (i in 1:5) {
    sb$write("R/a.R", sprintf("f <- function(x) x + %d\n", i))
    out <- sb$exec(c("cat", "R/a.R"))
    expect_identical(trimws(out$stdout), sprintf("f <- function(x) x + %d", i))
  }
  sb$remove("R/a.R")
  expect_false(grepl("function", sb$exec(c("sh", "-c", "cat R/a.R 2>/dev/null; true"))$stdout))
  # Changes made through git (a reset) are tracked too.
  sb$write("README.md", "Changed.\n")
  sb$reset()
  expect_identical(trimws(sb$exec(c("cat", "README.md"))$stdout), "Toy.")
})

test_that("a measured command reports its peak, and running out of memory is marked", {
  skip_on_cran()
  img <- container_image()
  sb <- ag_sandbox(ctoy(), kind = "container", image = img, memory = "256m", measure = TRUE)
  withr::defer(sb$dispose())
  small <- sb$exec(c("sh", "-c", "echo hi"), timeout = 60)
  expect_identical(small$status, "passed")
  expect_true(is.numeric(small$memory_peak) && small$memory_peak > 0)
  expect_false(grepl("harnessr-memory-peak", small$stderr, fixed = TRUE))
  # Ask for more than the limit: the kernel kills the command.
  big <- sb$exec(c("sh", "-c", "x=$(head -c 400000000 /dev/zero | tr '\\0' a); echo ${#x}"),
                 timeout = 120)
  expect_identical(big$exit, 137L)
  expect_true(isTRUE(big$oom))
  expect_identical(big$status, "error")
  expect_match(big$stderr, "ran out of memory (limit 256m)", fixed = TRUE)
  expect_identical(sb$resources$memory, "256m")
  expect_true(sb$resources$host_cpus >= 1)
  expect_error(ag_sandbox(ctoy(), kind = "container", image = img, memory = "lots"),
               class = "gr_bad_setting")
  expect_error(ag_sandbox(ctoy(), kind = "container", image = img, cpus = -1),
               class = "gr_bad_setting")
})

test_that("patches merged in a container's workspace are what its next command reads", {
  skip_on_cran()
  img <- container_image()
  sb <- ag_sandbox(ctoy(), kind = "container", image = img)
  withr::defer(sb$dispose())
  part <- function(path, text) {
    sb$write(path, text)
    on.exit(sb$reset())
    sb$diff()
  }
  patches <- list(a = part("R/a.R", "f <- function(x) x + 5\n"), b = part("NOTES.md", "Five.\n"),
                  c = part("R/a.R", "f <- function(x) x + 6\n"))
  got <- harnessr:::ag_merge_patches(sb, patches)
  expect_identical(names(got$left_out), "c")
  sb$reset(got$patch)
  out <- sb$exec(c("cat", "R/a.R", "NOTES.md"))
  expect_identical(trimws(out$stdout), "f <- function(x) x + 5\nFive.")
})

test_that("the patches of a swarm are combined in the container the runs used", {
  skip_on_cran()
  img <- container_image()
  repo <- ctoy()
  client <- function(task) {
    hr_script_client(list(
      list(reply = "", tool_calls = list(list(id = "c1", name = "create", arguments = list(
        path = paste0(task$id, ".txt"), content = "made\n")))), "Done."))
  }
  s <- ag_swarm(list(ag_task(repo, "Make a.txt.", id = "a"), ag_task(repo, "Make b.txt.", id = "b")),
                client, hr_config("automated"), file.path(withr::local_tempdir(), "s"),
                max_usd = 20, workers = 1, sandbox = "container", image = img)
  expect_identical(s$files, c("a.txt", "b.txt"))
  # No network in the merged test either: the container's own shell runs it.
  got <- ag_swarm_combine(s, test = c("sh", "-c", "test -f a.txt && test -f b.txt && pwd | grep -q /work"),
                          test_parse = "exit", image = img)
  expect_identical(got$status, "passed")
  expect_identical(got$sandbox, "container")
})
