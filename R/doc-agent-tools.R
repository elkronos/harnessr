# doc-agent-tools.R: document search for the coding agent.
#
# Two read-only tools the document layer offers the coding agent through the
# core's tool registry: search_docs, a word search over the repository's own
# documentation (help pages, vignettes, Markdown and text files), and
# read_document, which reads one of those files by lines. They read the
# workspace the run works in, so the documentation is the one at the task's
# own commit, never a copy that may be stale. A run offers them only when
# tools.extra names them; the agent layer then names them in its prompt, so
# the model knows they are there. They are off unless chosen, and measured
# before any default changes.

#' The extensions the document tools read: plain text only.
#' @noRd
.gr_doc_tool_ext <- "\\.(md|markdown|rmd|qmd|rd|txt|rst)$"

#' The folders the document tools never look in.
#' @noRd
.gr_doc_tool_skip <- "^(\\.git|\\.harnessr|node_modules|renv|revdep|docs|\\.Rproj\\.user)(/|$)"

#' The documentation files under `root`, relative to it, at most `max_files`
#' of at most `max_bytes` each.
#' @noRd
doc_tool_files <- function(root, max_files = 2000L, max_bytes = 1e6) {
  f <- doc_tool_walk(root)
  f <- f[grepl(.gr_doc_tool_ext, f, ignore.case = TRUE) & !grepl(.gr_doc_tool_skip, f)]
  sizes <- file.size(file.path(root, f))
  f <- f[!is.na(sizes) & sizes <= max_bytes]
  # Byte order, not the locale's: the cut and the order of tied passages follow.
  utils::head(f[order(to_utf8(f), method = "radix")], max_files)
}

#' Every file under `root`, relative to it, without going through a
#' symbolic link. list.files(recursive = TRUE) follows links, and the files
#' are read by the harness itself, so a link in the workspace would let a
#' search read a file or folder outside it (or loop without end). A link is
#' left out whether it leads outside or back in: what it names inside the
#' workspace is listed under its own name. At most `max_dirs` folders.
#' @noRd
doc_tool_walk <- function(root, max_dirs = 5000L) {
  # On Windows Sys.readlink() reads no link: one is told by its resolved name,
  # which is not the name it has here.
  windows <- .Platform$OS.type == "windows"
  out <- character(0)
  todo <- ""
  seen <- 0L
  while (length(todo) && seen < max_dirs) {
    d <- todo[1]
    todo <- todo[-1]
    seen <- seen + 1L
    here <- doc_list_files(if (nzchar(d)) file.path(root, d) else root, all.files = FALSE, no.. = TRUE)
    if (!length(here)) next
    rel <- if (nzchar(d)) paste0(d, "/", here) else here
    full <- file.path(root, rel)
    link <- Sys.readlink(full)
    real <- !is.na(link) & !nzchar(link)
    if (windows) {
      place <- normalizePath(if (nzchar(d)) file.path(root, d) else root, winslash = "/",
                             mustWork = FALSE)
      at <- paste0(sub("/$", "", place), "/", here)
      real <- real & tolower(normalizePath(full, winslash = "/", mustWork = FALSE)) == tolower(at)
    }
    is_dir <- dir.exists(full)
    out <- c(out, rel[real & !is_dir])
    sub <- rel[real & is_dir]
    todo <- c(todo, sub[!grepl(.gr_doc_tool_skip, sub)])
  }
  out
}

#' The lines of a documentation file as plain text: Rd markup is reduced to
#' its words.
#' @noRd
doc_tool_lines <- function(path) {
  x <- tryCatch(readLines(path, warn = FALSE, encoding = "UTF-8"), error = function(e) character(0))
  x <- doc_tool_utf8(x)
  if (grepl("\\.rd$", path, ignore.case = TRUE)) {
    x <- sub("^%.*$", "", x)
    x <- gsub("\\\\[A-Za-z]+\\{", "", x)
    x <- gsub("[{}]", "", x)
  }
  x
}

#' Lines as valid UTF-8. In a file with no letter that is UTF-8, the lines that
#' are not are read as Windows-1252, else Latin-1, as older R packages write
#' them. A file that does hold one is UTF-8 with damaged bytes, and each of
#' those becomes "?".
#' @noRd
doc_tool_utf8 <- function(x) {
  odd <- which(!validUTF8(x))
  letters <- function() charToRaw(paste(iconv(x, "UTF-8", "UTF-8", sub = ""), collapse = ""))
  if (length(odd) && !any(letters() > as.raw(0x7f))) {
    for (enc in c("CP1252", "latin1")) {
      got <- tryCatch(iconv(x[odd], enc, "UTF-8"), error = function(e) rep(NA_character_, length(odd)))
      x[odd] <- ifelse(is.na(got), x[odd], got)
      odd <- odd[is.na(got)]
      if (!length(odd)) break
    }
  }
  iconv(x, from = "UTF-8", to = "UTF-8", sub = "?")
}

#' The searchable passages of the documentation: blocks of up to `size`
#' lines, each with its file and first line.
#' @noRd
doc_tool_passages <- function(root, files, size = 20L) {
  out <- lapply(files, function(f) {
    x <- doc_tool_lines(file.path(root, f))
    if (!length(x)) return(NULL)
    starts <- seq(1L, length(x), by = size)
    data.frame(file = f, line = starts,
               text = vapply(starts, function(s) paste(x[s:min(length(x), s + size - 1L)],
                                                       collapse = "\n"), character(1)),
               stringsAsFactors = FALSE)
  })
  out <- do.call(rbind, Filter(Negate(is.null), out))
  if (is.null(out)) data.frame(file = character(0), line = integer(0), text = character(0)) else out
}

#' search_docs: the passages that best match the query, as file:line and
#' their opening.
#' @noRd
doc_tool_search <- function(args, ctx) {
  q <- as_chr1(args$query, "")
  if (!nzchar(trimws(q))) return(list(text = "The query is empty.", ok = FALSE, kind = "bad_args"))
  k <- as.integer(max(1, min(10, as_num1(args$k, 5))))
  files <- doc_tool_files(ctx$root)
  if (!length(files)) return(list(text = "The repository has no documentation files to search."))
  p <- doc_tool_passages(ctx$root, files)
  s <- bm25_scores(p$text, q)
  hit <- which(s > 0)
  if (!length(hit)) return(list(text = "No documentation matches those words. Try other words."))
  hit <- hit[order(-s[hit])][seq_len(min(k, length(hit)))]
  lines <- vapply(hit, function(i) {
    txt <- gsub("[[:space:]]+", " ", trimws(p$text[i]))
    if (nchar(txt) > 200) txt <- paste0(substr(txt, 1, 200), "...")
    sprintf("%s:%d: %s", p$file[i], p$line[i], txt)
  }, character(1))
  list(text = paste(c(lines, "Read one with read_document(path, from)."), collapse = "\n"))
}

#' read_document: lines of one documentation file, numbered.
#' @noRd
doc_tool_read <- function(args, ctx) {
  rel <- as_chr1(args$path, "")
  if (!nzchar(rel)) return(list(text = "Give the path of a documentation file.", ok = FALSE,
                                kind = "bad_args"))
  if (!grepl(.gr_doc_tool_ext, rel, ignore.case = TRUE)) {
    return(list(text = paste("read_document reads documentation only: .md, .Rmd, .qmd, .Rd,",
                             ".txt and .rst files. Read code with the other tools."),
                ok = FALSE, kind = "bad_args"))
  }
  full <- ctx$path(rel)
  if (!file.exists(full) || dir.exists(full)) {
    return(list(text = sprintf("There is no file %s.", rel), ok = FALSE, kind = "no_file"))
  }
  x <- doc_tool_lines(full)
  # Bounded before as.integer(), which gives NA above the integer range.
  from <- as.integer(max(1, min(.Machine$integer.max, as_num1(args$from, 1))))
  n <- as.integer(max(1, min(400, as_num1(args$lines, 150))))
  if (from > length(x)) {
    return(list(text = sprintf("%s has %d lines.", rel, length(x)), ok = FALSE, kind = "bad_args"))
  }
  to <- min(length(x), from + n - 1L)
  body <- sprintf("%5d  %s", from:to, x[from:to])
  more <- if (to < length(x)) sprintf("[lines %d to %d of %d; give from = %d for more]",
                                      from, to, length(x), to + 1L)
  list(text = paste(c(sprintf("%s:", rel), body, more), collapse = "\n"))
}

#' The card of a document tool, offered to the agent through tools.extra.
#' @noRd
doc_tool_card <- function(purpose) {
  hr_card(purpose = purpose, trigger = "model", effect = "read_only", changes_requests = TRUE,
          extra_calls = FALSE, events = "tool", switch = "tools.extra", default = "off",
          indicators = c("status", "seconds"), untrusted_input = TRUE,
          out_of_scope = "Files other than the repository's documentation; writing anything.",
          revalidate_on_model_change = FALSE)
}

#' Register the document tools with the core's tool registry. Run by
#' .onLoad() after the agent layer has told the core about the tool kind.
#' @noRd
register_doc_agent_tools <- function() {
  hr_register("tool", "search_docs", fn = doc_tool_search, mutates = FALSE, version = "1",
              card = doc_tool_card(paste("Searches the repository's own documentation by words",
                                         "and returns the best passages as path:line.")),
              description = "Word search over the repository's documentation files.",
              tool = hr_tool("search_docs", paste(
                "Search the repository's own documentation (help pages, vignettes, Markdown",
                "and text files) by words. Returns the best passages as path:line and their",
                "opening."),
                list(type = "object",
                     properties = list(query = list(type = "string"),
                                       k = list(type = "integer",
                                                description = "How many passages, 1 to 10.")),
                     required = list("query"))),
              example = list(query = "add one"))
  hr_register("tool", "read_document", fn = doc_tool_read, mutates = FALSE, version = "1",
              card = doc_tool_card("Reads numbered lines of one documentation file of the repository."),
              description = "Read lines of one documentation file of the repository.",
              tool = hr_tool("read_document", paste(
                "Read a documentation file of the repository (.md, .Rmd, .qmd, .Rd, .txt,",
                ".rst) by lines, numbered."),
                list(type = "object",
                     properties = list(path = list(type = "string"),
                                       from = list(type = "integer",
                                                   description = "The first line. Default 1."),
                                       lines = list(type = "integer",
                                                    description = "How many lines, at most 400.")),
                     required = list("path"))),
              example = list(path = "README.md"),
              check_ctx = function(sb) {
                writeLines(c("# Toy", "", "f adds one to its argument."),
                           file.path(sb$root, "README.md"))
                list()
              })
  invisible(NULL)
}
