# core-context-instructions.R: the instruction files a repository keeps for
# coding agents, such as AGENTS.md and CLAUDE.md.
#
# The files are read from the repository's root, in the order given, and
# each must fit a token cap: a file too long to send whole is refused, not
# cut, since a cut file can lose the rule that mattered. A file is read only
# when it is a plain file inside the root; a link that leaves the root is
# refused. The bullets under a heading such as "Rules" or "Safety" are the
# file's hard constraints, kept apart so a context strategy can restate them
# after compaction (hr_constraints()).

#' The headings whose bullets are hard constraints.
#' @noRd
.hr_instruction_rule_headings <- "^(rules|hard rules|constraints|hard constraints|safety)$"

#' Read a repository's instruction files
#'
#' `hr_instructions()` reads instruction files such as `AGENTS.md` and
#' `CLAUDE.md` from a repository's root, in the order of `files`, and joins
#' them into one text for a system prompt. When two paths lead to the
#' same file, only the first contributes text and counts toward the total.
#' A name may be a path inside the root, such as
#' `.github/copilot-instructions.md`, or a pattern, such as
#' `.cursor/rules/*`, which reads the files it matches in name order. A file
#' that is not there is skipped. A file over `max_tokens` is refused
#' with an error of class `hr_instructions_too_large`, since a cut file can
#' lose the rule that mattered. Only plain files inside `root` are read: an
#' absolute path, a path with `..` in it, or a link that leads outside
#' `root`, is an error of class `hr_bad_instructions`, as is a file that is
#' not valid UTF-8.
#'
#' The bullets under a heading named "Rules", "Hard rules", "Constraints",
#' "Hard constraints" or "Safety" (any level, any case, with or without a
#' section number, emphasis or a colon at the end, marked with `#` or
#' underlined with `=` or `-`) are kept as the files' constraints, an [hr_constraints()] object for
#' [hr_context_apply()] to restate after compaction.
#'
#' @param root The repository's root folder.
#' @param files The files to read, in order: names, paths inside the root
#'   or patterns. The run configuration's `instructions.files` gives the
#'   same default.
#' @param max_tokens The most tokens one file may hold. The run
#'   configuration's `instructions.max_tokens` gives the same default.
#' @param model The model whose tokenizer counts the tokens.
#' @return An object of class `hr_instructions`: a list with `text` (the
#'   files joined, `""` when none was found), `files` (a data frame with
#'   `file`, `path` and `tokens`, one row per file read, in order) and
#'   `constraints` (an [hr_constraints()] object).
#' @seealso [hr_constraints()], [hr_skill()] for a curated skill folder
#' @family harness
#' @export
#' @examples
#' root <- tempfile("repo-")
#' dir.create(root)
#' writeLines(c("# Notes for agents", "", "## Rules", "",
#'              "- Never edit files under tests/fixtures/.",
#'              "- Run the tests before you finish."), file.path(root, "AGENTS.md"))
#' ins <- hr_instructions(root)
#' ins
#' ins$constraints
#' unlink(root, recursive = TRUE)
hr_instructions <- function(root, files = c("AGENTS.md", "CLAUDE.md"), max_tokens = 4000L,
                            model = NULL) {
  plain_args()
  if (!is_nonblank(root) || !dir.exists(root)) {
    gr_abort("`root` must be an existing folder.", class = "hr_bad_instructions")
  }
  if (!is.character(files) || anyNA(files) || !all(nzchar(files))) {
    gr_abort("`files` must be a character vector of file names.", class = "hr_bad_instructions")
  }
  if (!is.numeric(max_tokens) || length(max_tokens) != 1L || is.na(max_tokens) ||
      max_tokens < 0) {
    gr_abort("`max_tokens` must be one number of 0 or more.", class = "hr_bad_instructions")
  }
  real_root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  rows <- list()
  texts <- character(0)
  rules <- character(0)
  seen <- character()
  for (f in instruction_paths(real_root, files)) {
    path <- file.path(real_root, f)
    link <- path_link(path)
    if (!file.exists(path) && link == "none") next
    broken <- function(e) {
      gr_abort(sprintf("Instruction file '%s' is a broken link.", f),
               class = "hr_bad_instructions")
    }
    if (link == "broken") broken()
    real <- tryCatch(normalizePath(path, winslash = "/", mustWork = TRUE), error = broken)
    if (!startsWith(real, paste0(real_root, "/"))) {
      gr_abort(sprintf("Instruction file '%s' is a link to a file outside the root.", f),
               class = "hr_bad_instructions")
    }
    if (dir.exists(real)) {
      gr_abort(sprintf("Instruction file '%s' is a folder.", f), class = "hr_bad_instructions")
    }
    if (real %in% seen) next
    seen <- c(seen, real)
    raw <- readBin(real, "raw", file.size(real))
    # rawToChar() drops NUL bytes at the end and stops at any other, as in UTF-16.
    text_end <- max(0L, which(raw != as.raw(0L)))
    nul <- any(raw[seq_len(text_end)] == as.raw(0L))
    txt <- if (nul) "" else rawToChar(raw)
    Encoding(txt) <- "UTF-8"
    if (nul || !validUTF8(txt)) {
      gr_abort(sprintf("Instruction file '%s' is not valid UTF-8.", f),
               class = "hr_bad_instructions")
    }
    txt <- sub("^\ufeff", "", txt)
    tokens <- as.integer(hr_count_tokens(txt, model = model))
    if (tokens > max_tokens) {
      gr_abort(sprintf(paste0("Instruction file '%s' holds about %d tokens, more than the %d ",
                              "allowed. Shorten it, or raise `max_tokens`; it is not cut, since ",
                              "a cut file can lose the rule that mattered."),
                       f, tokens, as.integer(max_tokens)),
               class = c("hr_instructions_too_large", "hr_bad_instructions"))
    }
    rows[[length(rows) + 1L]] <- data.frame(file = f, path = real, tokens = tokens,
                                            stringsAsFactors = FALSE)
    texts <- c(texts, sprintf("Instructions from %s:\n\n%s", f, trimws(txt)))
    rules <- c(rules, instruction_rules(txt))
  }
  tbl <- if (length(rows)) do.call(rbind, rows)
         else data.frame(file = character(0), path = character(0), tokens = integer(0),
                         stringsAsFactors = FALSE)
  rownames(tbl) <- NULL
  structure(list(text = mark_utf8(paste(texts, collapse = "\n\n")), files = tbl,
                 constraints = do.call(hr_constraints, as.list(unique(rules)))),
            class = "hr_instructions")
}

#' The relative paths `files` names under `root`, in order: each a path
#' inside the root (no "..", not absolute), a pattern such as
#' ".cursor/rules/*" giving the files it matches in name order. Missing
#' files stay in the list; the reader skips them.
#' @noRd
instruction_paths <- function(root, files) {
  out <- character(0)
  for (f in unique(files)) {
    f <- gsub("\\\\", "/", f)
    parts <- strsplit(f, "/", fixed = TRUE)[[1]]
    if (grepl("^(/|~|[A-Za-z]:)", f) || any(parts %in% c(".", "..")) || !nzchar(f)) {
      gr_abort(sprintf("Instruction file '%s' must be a path inside the root.", f),
               class = "hr_bad_instructions")
    }
    if (grepl("[*?[]", f)) {
      # Only `f` is a pattern: in the root's own name these characters are plain.
      plain <- gsub("([[*?])", "[\\1]", gsub("\\", "\\\\", root, fixed = TRUE))
      hits <- Sys.glob(file.path(plain, f))
      hits <- hits[!dir.exists(hits)]
      out <- c(out, sort_radix(substring(hits, nchar(root) + 2L)))
    } else {
      out <- c(out, f)
    }
  }
  unique(out)
}

#' @export
print.hr_instructions <- function(x, ...) {
  if (!nrow(x$files)) {
    cat("<hr_instructions> no instruction files found\n")
    return(invisible(x))
  }
  cat(sprintf("<hr_instructions> %d file(s), %d constraint(s)\n", nrow(x$files),
              length(x$constraints)))
  cat(sprintf("  %s (%d tokens)\n", x$files$file, x$files$tokens), sep = "")
  invisible(x)
}

#' The bullets under the rule headings of one Markdown text, each as one
#' line: a bullet's wrapped lines are joined. A heading of any other name
#' ends the section. Nothing in a fenced code block is a heading or a bullet.
#' @noRd
instruction_rules <- function(txt) {
  lines <- strsplit(txt, "\r?\n")[[1]]
  out <- character(0)
  inside <- FALSE
  current <- NULL
  flush <- function() {
    if (!is.null(current)) out <<- c(out, gsub("[[:space:]]+", " ", trimws(current)))
    current <<- NULL
  }
  fenced <- instruction_fenced(lines)
  underlined <- instruction_underlined(lines, fenced)
  for (i in seq_along(lines)) {
    ln <- lines[i]
    marked <- !fenced[i] && grepl("^#{1,6}[[:space:]]", ln)
    if (marked || !is.na(underlined[i])) {
      flush()
      title <- instruction_title(if (marked) ln else underlined[i])
      inside <- grepl(.hr_instruction_rule_headings, tolower(title))
      next
    }
    if (!inside) next
    # A horizontal rule such as "* * *" starts as a bullet does.
    if (!fenced[i] && grepl("^ {0,3}([-*])([ \\t]*\\1){2,}[ \\t]*$", ln, perl = TRUE)) {
      flush()
      next
    }
    if (!fenced[i] && grepl("^[[:space:]]{0,3}[-*+][[:space:]]+", ln)) {
      flush()
      current <- sub("^[[:space:]]{0,3}[-*+][[:space:]]+", "", ln)
    } else if (!is.null(current) && grepl("^[[:space:]]+[^[:space:]]", ln)) {
      current <- paste(current, trimws(ln))
    } else {
      flush()
    }
  }
  flush()
  out[nzchar(out)]
}

#' A heading's words: without its marks, closing ones too, a section number,
#' emphasis around it and a colon at its end.
#' @noRd
instruction_title <- function(line) {
  title <- sub("^#{1,6}[[:space:]]+", "", line)
  title <- sub("[[:space:]]+#+[[:space:]]*$", "", title)
  title <- sub("[*_:[:space:]]+$", "", title)
  sub("^[*_[:space:]]*([0-9]+([.][0-9]+)*[.)]?[[:space:]]+)?[*_[:space:]]*", "", title)
}

#' The text of each heading written with a line of `=` or `-` under it, at the
#' place of that line, and NA elsewhere. The text is the whole paragraph above.
#' Under a list item, a quotation, indented text or nothing, the line is a
#' horizontal rule.
#' @noRd
instruction_underlined <- function(lines, fenced) {
  out <- rep(NA_character_, length(lines))
  rule <- grepl("^ {0,3}(=+|-+)[ \t]*$", lines, perl = TRUE) & !fenced
  ends <- fenced | !grepl("[^[:space:]]", lines) | grepl("^#{1,6}([[:space:]]|$)", lines) |
    grepl("^ {0,3}([-*_])([ \t]*\\1){2,}[ \t]*$", lines, perl = TRUE)
  other <- grepl("^([[:space:]]|[-*+]([[:space:]]|$)|[0-9]+[.)]([[:space:]]|$)|>)", lines)
  # The first line of the paragraph each line is in, or NA outside one.
  first <- NA_integer_
  for (i in seq_along(lines)) {
    if (rule[i] && !is.na(first) && !any(other[first:(i - 1L)])) {
      out[i] <- paste(trimws(lines[first:(i - 1L)]), collapse = " ")
      first <- NA_integer_
    } else if (ends[i]) {
      first <- NA_integer_
    } else if (is.na(first)) {
      first <- i
    }
  }
  out
}

#' Which lines are in a fenced code block, its fences included: from a line of
#' three or more backticks or tildes to one with at least as many of the same
#' mark and nothing else. One that is never closed is plain text, so a stray
#' mark hides no rule.
#' @noRd
instruction_fenced <- function(lines) {
  fence <- sub("^[[:space:]]*(`{3,}|~{3,}).*$", "\\1", lines)
  marks <- grepl("^[[:space:]]*(`{3,}[^`]*|~{3,}.*)$", lines)
  bare <- marks & grepl("^[[:space:]]*[`~]+[[:space:]]*$", lines)
  fenced <- logical(length(lines))
  i <- 1L
  while (i <= length(lines)) {
    end <- if (marks[i]) which(bare & seq_along(lines) > i & startsWith(fence, fence[i]))
    if (length(end)) {
      fenced[i:end[1]] <- TRUE
      i <- end[1]
    }
    i <- i + 1L
  }
  fenced
}
