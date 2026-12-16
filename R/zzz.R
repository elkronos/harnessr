# zzz.R: package load hooks.
#
# WHY THIS FILE EXISTS
# `packages.R` ran `install.packages()` at source() time, every time, with no
# `repos`, no `dependencies`, and no check that it worked. On a machine without
# a CRAN mirror set it emitted only a warning and then `library()`d packages
# that were never installed, failing with a misleading "there is no package
# called X". It also omitted `jsonlite`, which five files actually needed. And
# `library()` inside a sourced script attaches packages to the user's search
# path whether they want them or not.
#
# A package declares its dependencies in DESCRIPTION and lets the user install
# them. Nothing here installs anything.

.onLoad <- function(libname, pkgname) {
  # Read from inst/extdata/models.csv. A malformed file stops the load with
  # an error of class hr_bad_models_file rather than leave the registry empty.
  hr_state$seed_models <- .gr_seed_models()
  hr_state$model_patterns <- .gr_seed_patterns()
  register_doc_layer()
  register_core_kinds()
  register_builtin_extractors()
  register_builtin_cleaners()
  register_builtin_segmenters()
  register_builtin_readers()
  register_builtin_embedders()
  hr_state$embed_fallback <- registry_get("embedder", "lexical")$fn
  register_builtin_protocols()
  register_builtin_verifiers()
  register_builtin_context_strategies()
  register_builtin_context_cards()
  register_builtin_verifier_cards()
  # The agent layer last: it uses only core exports, all loaded by now.
  register_agent_layer()
  # The document layer's tools for the agent, through the core's tool
  # registry, which exists only once the agent layer has registered its kind.
  register_doc_agent_tools()
  invisible(NULL)
}

.onAttach <- function(libname, pkgname) {
  missing <- Filter(function(p) !requireNamespace(p, quietly = TRUE),
                    c("pdftools", "tesseract", "magick", "xml2"))
  if (length(missing)) {
    packageStartupMessage(sprintf(
      "harnessr: optional packages not installed: %s. PDF, OCR and HTML ingestion need them; everything else works without them.",
      paste(missing, collapse = ", ")))
  }
}

# Development helper: source every R file in dependency order, for working on a
# checkout without installing. Deliberately NOT exported: a user who has the
# package installed should use `library(harnessr)`, and a developer working from
# a checkout can reach this as `harnessr:::gr_load_all()`. It exists because the
# v1 repository was a set of `source()`d scripts with hard-coded `../R/...`
# paths that resolved from exactly one working directory.
#' @noRd
gr_load_all <- function(dir = "R") {
  files <- list.files(dir, pattern = "\\.[Rr]$", full.names = TRUE)
  order_first <- c("utils-misc.R", "core-state.R", "core-tokenize.R", "core-models.R")
  files <- c(file.path(dir, order_first[file.exists(file.path(dir, order_first))]),
             setdiff(files, file.path(dir, order_first)))
  for (f in files) source(f, local = FALSE)
  .onLoad(NULL, "harnessr")
  invisible(files)
}
