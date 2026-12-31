# Links and letters read the way Windows needs, tried on every system.

test_that("a link, a broken link and a plain name are told apart, as on Windows too", {
  skip_if_no_links()
  dir <- withr::local_tempdir()
  outside <- withr::local_tempdir()
  dir.create(file.path(dir, "sub"))
  writeLines("x", file.path(dir, "a.txt"))
  file.create(file.path(dir, "empty.txt"))
  writeLines("y", file.path(outside, "b.txt"))
  file.symlink(outside, file.path(dir, "folder"))
  file.symlink(file.path(outside, "b.txt"), file.path(dir, "file"))
  file.symlink(file.path(outside, "gone"), file.path(dir, "nowhere"))
  # A link made to a folder that is then removed.
  dir.create(file.path(outside, "old"))
  file.symlink(file.path(outside, "old"), file.path(dir, "was_folder"))
  unlink(file.path(outside, "old"), recursive = TRUE)
  at <- c("sub", "a.txt", "empty.txt", "absent", "folder", "file", "nowhere", "was_folder")
  want <- c("none", "none", "none", "none", "link", "link", "broken", "broken")
  # Sys.readlink() itself knows no link on Windows.
  for (windows in unique(c(TRUE, .Platform$OS.type == "windows"))) {
    got <- vapply(file.path(dir, at), harnessr:::path_link, "", windows = windows)
    expect_identical(unname(got), want, info = paste("windows:", windows))
    # The agent layer's own reader agrees.
    link <- harnessr:::ag_readlink(file.path(dir, at), windows = windows)
    expect_identical(!is.na(link) & nzchar(link), want != "none", info = paste("windows:", windows))
  }
})

test_that("links and odd names are removed, and what a link leads to stays", {
  skip_if_no_links()
  for (windows in unique(c(TRUE, .Platform$OS.type == "windows"))) {
    dir <- withr::local_tempdir()
    outside <- withr::local_tempdir()
    writeLines("keep", file.path(outside, "b.txt"))
    dir.create(file.path(outside, "old"))
    file.symlink(outside, file.path(dir, "folder"))
    file.symlink(file.path(outside, "b.txt"), file.path(dir, "file"))
    file.symlink(file.path(outside, "gone"), file.path(dir, "nowhere"))
    file.symlink(file.path(outside, "old"), file.path(dir, "was_folder"))
    unlink(file.path(outside, "old"), recursive = TRUE)
    # Read as a pattern, a[1].R names a1.R.
    for (f in c("a1.R", "a[1].R", "plain.R")) writeLines("x", file.path(dir, f))
    dir.create(file.path(dir, "sub"))
    harnessr:::ag_unlink(file.path(dir, c("folder", "file", "nowhere", "was_folder", "a[1].R",
                                          "plain.R", "absent", "sub")), windows = windows)
    expect_setequal(list.files(dir), c("a1.R", "sub"))
    expect_identical(readLines(file.path(outside, "b.txt")), "keep")
  }
})

test_that("letters past U+FFFF are lowered apart, and other text as before", {
  x <- c(a = "Ab \u00c9", b = NA, c = "", d = intToUtf8(c(0x41, 0x1F600, 0x10428, 0x1F601)))
  # tolower() leaves the accented letter as it is in a C locale.
  near <- if (l10n_info()[["UTF-8"]]) "ab \u00e9" else tolower(x[["a"]])
  expect_identical(unname(harnessr:::lower_plain(x, windows = TRUE)),
                   c(near, NA, "", intToUtf8(c(0x61, 0x1F600, 0x10428, 0x1F601))))
  expect_identical(harnessr:::lower_plain(x, windows = FALSE), tolower(x))
  # Two answers in Deseret capitals that differ stay different.
  up <- vapply(c(0x10400, 0x10401), intToUtf8, "")
  low <- vapply(c(0x10428, 0x10429), intToUtf8, "")
  expect_identical(harnessr:::fold_answer_case(up), low)
  expect_identical(harnessr:::quote_fold(up[1]), low[1])
})
