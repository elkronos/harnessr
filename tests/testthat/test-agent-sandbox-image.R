# test-agent-sandbox-image.R: the container sandbox against the sandbox
# kind's rules, in the sandbox's own image. The rules run Rscript, which only
# that image has, so this needs a running Docker daemon and the image
# ag_sandbox_image() builds; it skips otherwise. The CI container job runs
# test-agent-sandbox-container.R in a small stock image instead, and fails on
# any skip, so this test lives in its own file. Nothing here downloads an
# image.

test_that("the container sandbox passes the sandbox kind's rules in its own image", {
  skip_on_cran()
  img <- harnessr:::ag_image_default()
  ok <- tryCatch({
    harnessr:::sandbox_container_preflight()
    harnessr:::sandbox_container_has_image(img)
  }, ag_no_container = function(e) FALSE)
  if (!ok) skip(sprintf("no Docker daemon, or the image '%s' is not built", img))
  res <- harnessr:::check_kind("sandbox", "container")
  expect_true(all(res$ok[!is.na(res$ok)]))
})
