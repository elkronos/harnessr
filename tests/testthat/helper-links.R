# Links can be made on macOS and Linux, and on Windows by an account that may.
skip_if_no_links <- function() {
  dir <- tempfile("links-")
  dir.create(dir)
  on.exit(unlink(dir, recursive = TRUE), add = TRUE)
  made <- suppressWarnings(file.symlink(c(dir, file.path(dir, "gone")),
                                        file.path(dir, c("folder", "nowhere"))))
  suppressWarnings(unlink(file.path(dir, c("folder", "nowhere"))))
  testthat::skip_if_not(all(made), "links cannot be made here")
}
