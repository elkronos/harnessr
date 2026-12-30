# doc-stage-settings.R: what a review stage ran with, kept on its result as the
# attribute "settings" (so its fields stay the ones it had) and printed by
# gr_audit_report().

#' Evaluate `expr` with numbers written as R writes them by default, not as
#' `options(OutDec)` and `options(scipen)` ask. Both are put back.
#' @noRd
doc_plain_numbers <- function(expr) {
  old <- options(OutDec = ".", scipen = 0)
  on.exit(options(old))
  force(expr)
}

#' A stage's settings as one named list of single strings.
#'
#' `parts` are lists of settings, such as a recipe's reading and segmenting
#' steps; a value that is not plain (a function, a client) is named by its
#' class, and nothing in a client but its model is kept. `prompts` names the
#' system prompts of `.gr_prompts` the stage sends: each is recorded by an id
#' made from its text, so two runs with the same id sent the same words.
#' Numbers do not follow the session's options, so two runs with the same
#' settings record the same strings.
#' `texts` are prompts kept elsewhere, as a named vector of their texts.
#' @noRd
stage_settings <- function(..., client = NULL, prompts = character(0),
                           texts = character(0)) {
  text <- function(v) {
    if (is.null(v) || !length(v)) return(NULL)
    if (is.factor(v)) v <- as.character(v)
    if (!is.atomic(v)) return(sprintf("<%s>", class(v)[1L]))
    if (is.numeric(v)) v <- doc_plain_numbers(format(v, trim = TRUE, digits = 15))
    if (!is.null(names(v))) v <- paste0(names(v), "=", v)
    mark_utf8(paste(doc_plain_numbers(as.character(v)), collapse = ", "))
  }
  given <- c(...)
  given <- given[nzchar(names(given) %||% character(0)) & !duplicated(names(given), fromLast = TRUE)]
  out <- lapply(given, text)
  if (is.null(out$model)) out$model <- text(if (inherits(client, "gr_client")) client$model)
  sent <- c(stats::setNames(.gr_prompts[prompts], sub("_system$", "", prompts)), as.list(texts))
  ids <- lapply(sent, function(p) substr(hr_hash(p), 1L, 12L))
  if (length(ids)) names(ids) <- paste("prompt", names(ids))
  Filter(Negate(is.null), c(out, ids))
}

#' The settings of a gr_read_many() stage: its recipe, with what `...`
#' overrode, less the parts recorded elsewhere on the result.
#' @noRd
read_stage_settings <- function(rec, dots, client, own = list(), prompts = character(0)) {
  dots <- whole_values(dots)
  read <- unclass(rec$read)
  read <- read[setdiff(names(read), c("fields", "include", "exclude"))]
  seg <- unclass(rec$segment)
  over <- dots[intersect(names(dots), union(names(read), names(formals(gr_read_spec))))]
  # By the constructor's names: a spec leaves some settings out at the default.
  seg_over <- dots[intersect(names(dots), names(formals(gr_segment_spec)))]
  seg[names(seg_over)] <- seg_over
  names(seg) <- sprintf("segment %s", names(seg))
  ing <- unclass(rec$ingest)
  ing_over <- dots[intersect(names(dots), names(formals(gr_ingest_spec)))]
  ing[names(ing_over)] <- ing_over
  ing <- c(ing[setdiff(names(ing), c("layout_opts", "cleaner_opts"))], ingest_settings(ing))
  names(ing) <- sprintf("ingest %s", names(ing))
  stage_settings(list(recipe = rec$name), ing, read, over, seg, own,
                 client = client, prompts = prompts)
}

#' How each stage was run, for the audit report. A stage saved before
#' settings were recorded says so.
#' @noRd
audit_settings <- function(...) {
  stages <- Filter(Negate(is.null), list(...))
  if (!length(stages)) return(NULL)
  one <- function(nm) {
    s <- attr(stages[[nm]], "settings", exact = TRUE)
    if (!length(s)) {
      return(sprintf("<p><b>%s:</b> not recorded: the object was made by an earlier version.</p>",
                     esc(nm)))
    }
    html_table(data.frame(setting = names(s), value = unlist(s, use.names = FALSE),
                          stringsAsFactors = FALSE), scope = TRUE,
               caption = sprintf("%s: the settings it ran with", nm))
  }
  c("<h2>How each stage was run</h2>",
    paste0("<p class='sub'>Every setting of the stage. A prompt is given by an id made from its ",
           "text: the same id means the same words were sent.</p>"),
    unlist(lapply(names(stages), one), use.names = FALSE))
}

#' The judge a revision check asks: NULL for the writer's own model, or a list
#' of `client`, `model` and `effort`.
#' @noRd
revision_check_spec <- function(revision_check) {
  if (!is.list(revision_check)) return(NULL)
  bad <- function(msg) gr_abort(msg, class = "gr_bad_setting")
  if (!length(revision_check) || is.null(names(revision_check)) ||
      !all(names(revision_check) %in% c("client", "model", "effort"))) {
    bad("`revision_check` as a list takes `client`, `model` and `effort`, by name.")
  }
  opts_once(revision_check, "revision_check")
  if (!is.null(revision_check$client) && !inherits(revision_check$client, "gr_client")) {
    bad("`revision_check$client` must come from hr_client() or hr_mock_client().")
  }
  for (nm in c("model", "effort")) {
    v <- revision_check[[nm]]
    if (!is.null(v) && !is_nonblank(v)) bad(sprintf("`revision_check$%s` must be one string.", nm))
  }
  revision_check
}
