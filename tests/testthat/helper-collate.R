# helper-collate.R: the same code run under several orders of text.

# The results of f() under the C order and under each other order this machine
# has, the C order's first. Names this R does not know are passed over.
in_collations <- function(f) {
  old <- Sys.getlocale("LC_COLLATE")
  on.exit(Sys.setlocale("LC_COLLATE", old))
  out <- list()
  for (loc in c("C", "C.UTF-8", "en_US.UTF-8", "English_United States.1252")) {
    if (nzchar(suppressWarnings(Sys.setlocale("LC_COLLATE", loc)))) out[[loc]] <- f()
  }
  out
}
