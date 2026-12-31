# agent-tools.R: the tools an agent's model may call, and how a call runs.
#
# A tool is a function of (args, ctx) registered with its definition for the
# model (hr_tool()). ctx carries the sandbox and the run's settings. A tool
# returns an observation, the text the model sees next, and never throws at
# the loop: a bad argument, a path outside the workspace or a failure is an
# observation that says so, so the model can correct itself. The loop counts
# such errors and stops a run that keeps making them (ag_guard_*()).
#
# Two profiles ship: "bash_plus_atomic" (bash, search, view, edit, create, run_tests)
# and "bash_only". Studies disagreed on which does better, so calibration
# picks; the run configuration's tools.catalog names one. tools.extra adds
# read-only tools that other layers or packages registered through the core;
# those see only the workspace (ag_extra_tool_ctx()) and must not change it.

#' The tools of each profile, in the order the model is offered them.
#' @noRd
ag_tool_profiles <- function(omit = character(0)) {
  profiles <- list(bash_plus_atomic = c("bash", "search", "view", "edit", "create", "run_tests"),
                   bash_only = "bash")
  if (!length(omit)) return(profiles)
  if (!all(omit %in% unlist(profiles, use.names = FALSE))) {
    ag_abort("tools.omit must name built-in catalog tools.", "gr_bad_setting")
  }
  lapply(profiles, setdiff, y = omit)
}

#' An observation: what a tool call gives back to the model.
#' @noRd
ag_observation <- function(text, ok = TRUE, kind = if (ok) "ok" else "error", data = NULL) {
  structure(list(ok = isTRUE(ok), text = ag_valid_utf8(paste(as.character(text), collapse = "\n")),
                 kind = kind, data = data), class = "ag_observation")
}

#' enc2utf8(), leaving bytes it cannot read as they are. In a UTF-8 session
#' an unlabelled string is UTF-8 already; when its bytes are not valid, R 4.1
#' would write each bad one as the text "<e9>". In a C locale every R writes
#' all bytes that are not ASCII that way, so there an unlabelled string is
#' labelled when it is valid UTF-8, and never converted.
#' @noRd
ag_enc2utf8 <- function(text) {
  bare <- Encoding(text) == "unknown"
  as_is <- bare & (isTRUE(l10n_info()[["UTF-8"]]) | ag_c_locale())
  if (any(bare) && !isTRUE(l10n_info()[["UTF-8"]])) text[bare] <- ag_marked(text[bare])
  if (!all(as_is)) text[!as_is] <- enc2utf8(text[!as_is])
  text
}

#' Whether the session's text has no encoding of its own (LC_ALL=C, as in
#' cron or a small container).
#' @noRd
ag_c_locale <- function() Sys.getlocale("LC_CTYPE") %in% c("C", "POSIX")

#' File names from the file system as text to show or join to other text. In
#' a C locale they carry no mark, and R would write each byte that is not
#' ASCII as a code such as <c3>: a name no file has.
#' @noRd
ag_shown_names <- function(x) {
  if (!is.character(x)) return(x)
  bare <- ag_c_locale() & Encoding(x) == "unknown" & validUTF8(x)
  if (any(bare)) Encoding(x[bare]) <- "UTF-8"
  x
}

#' File names on one line for the model: the first 50, and how many more there
#' are, since a command can change thousands.
#' @noRd
ag_names_line <- function(x) {
  more <- length(x) - 50L
  paste0(paste(ag_shown_names(utils::head(x, 50L)), collapse = ", "),
         if (more > 0L) sprintf(" and %d more", more))
}

#' File names from text as the file functions take them: in a C locale the
#' bytes without their mark, since R refuses a marked name there. Windows
#' reads the mark in every locale, so there each name gets one: R refuses a
#' vector of names with a mark and names without.
#' @noRd
ag_native_names <- function(x) {
  if (!is.character(x)) return(x)
  if (.Platform$OS.type == "windows") return(ag_shown_names(x))
  latin <- Encoding(x) == "latin1"
  if (any(latin) && ag_c_locale()) x[latin] <- enc2utf8(x[latin])
  marked <- Encoding(x) == "UTF-8"
  if (any(marked) && ag_c_locale()) Encoding(x[marked]) <- "unknown"
  x
}

#' `code` with file names as UTF-8. R on Windows writes every name in the
#' session's encoding when it lists a folder, makes a temporary name or starts a
#' program: in a C locale that garbles a name that is not ASCII, or refuses it,
#' and a listing stops at a letter Latin-1 lacks. So there, and only there, the
#' locale is UTF-8 while `code` runs.
#' @noRd
ag_utf8_names <- function(code) {
  old <- Sys.getlocale("LC_CTYPE")
  if (.Platform$OS.type != "windows" || !old %in% c("C", "POSIX")) return(code)
  on.exit(Sys.setlocale("LC_CTYPE", old), add = TRUE)
  suppressWarnings(Sys.setlocale("LC_CTYPE", ".UTF-8"))
  code
}

#' list.files() and list.dirs() for names of any script, see ag_utf8_names().
#' @noRd
ag_list_files <- function(..., list = list.files) { # checked: the one place
  names <- ag_utf8_names(list(...))
  if (.Platform$OS.type == "windows" && ag_c_locale()) Encoding(names) <- "UTF-8"
  names
}

#' `x` quoted for the shell, for system2(). In a C locale each byte that is not
#' ASCII is written as a code that `printf` in the shell turns back into the byte:
#' R refuses a command that holds the byte itself, with a mark or, from R 4.5 on,
#' without one. An argument that is not valid text is written so in every locale:
#' shQuote() finds no single quote in one, and the shell would run what follows it.
#' Everywhere else this is shQuote().
#' @noRd
ag_shell_arg <- function(x) {
  if (.Platform$OS.type == "windows") return(shQuote(x))
  if (!ag_c_locale()) {
    odd <- !validUTF8(x) & Encoding(x) != "latin1"
    if (!any(odd)) return(shQuote(x))
    x[!odd] <- shQuote(x[!odd])
    x[odd] <- ag_shell_arg_bytes(x[odd])
    return(x)
  }
  latin <- Encoding(x) == "latin1"
  if (any(latin)) x[latin] <- enc2utf8(x[latin])
  ag_shell_arg_bytes(x)
}

#' `x` quoted for the shell with each byte that is not ASCII written as its code.
#' @noRd
ag_shell_arg_bytes <- function(x) {
  Encoding(x) <- "unknown"
  # Not shQuote() for the others: it does not see a single quote in what is not valid text.
  vapply(seq_along(x), function(k) {
    b <- charToRaw(paste0("'", gsub("'", "'\\''", x[k], fixed = TRUE, useBytes = TRUE), "'"))
    high <- b > as.raw(0x7fL)
    if (!any(high)) return(shQuote(x[k]))
    run <- rle(high)
    end <- cumsum(run$lengths)
    paste(vapply(seq_along(end), function(i) {
      at <- b[(end[i] - run$lengths[i] + 1L):end[i]]
      if (!run$values[i]) return(rawToChar(at))
      paste0("'\"$(printf '", paste(sprintf("\\%03o", as.integer(at)), collapse = ""), "')\"'")
    }, ""), collapse = "")
  }, "", USE.NAMES = FALSE)
}

#' system2() with `args` quoted already, for every program this layer starts. In a
#' C locale R refuses a letter that is not ASCII in the program's own path, in a
#' file its output goes to and in the file system2() writes `input` to as well, so
#' those go into the command as ag_shell_arg() writes them.
#' @noRd
ag_run_program <- function(command, args = character(), stdout = "", stderr = "", input = NULL, ...) {
  plain <- function(x) !is.character(x) || !any(charToRaw(x) > as.raw(0x7fL))
  if (.Platform$OS.type == "windows" || !ag_c_locale()) {
    return(ag_utf8_names(
      system2(command, args, stdout = stdout, stderr = stderr, input = input, ...) # checked: the one place
    ))
  }
  if (!plain(command)) {
    args <- c(ag_shell_arg(command), args)
    command <- "env"
  }
  if (!is.null(input)) {
    from <- tempfile("hr-input-")
    on.exit(unlink(from, expand = FALSE), add = TRUE)
    writeLines(input, from)
    args <- c(args, "<", ag_shell_arg(from))
  }
  if (!plain(stderr)) {
    args <- c(args, if (identical(stdout, stderr)) "2>&1" else c("2>", ag_shell_arg(stderr)))
    stderr <- ""
  }
  if (!plain(stdout)) {
    # Before "2>&1", which sends messages to where the output goes by then.
    args <- c(">", ag_shell_arg(stdout), args)
    stdout <- ""
  }
  system2(command, args, stdout = stdout, stderr = stderr, ...) # checked: the one place
}

#' The path of a program, "" where there is none. Sys.which() starts a program
#' itself, so in a C locale it cannot look for a name that is not ASCII.
#' @noRd
ag_find_program <- function(name) {
  if (.Platform$OS.type == "windows" || !ag_c_locale() || !any(charToRaw(name) > as.raw(0x7fL))) {
    return(ag_utf8_names(unname(Sys.which(name)))) # checked: the one place
  }
  if (Encoding(name) == "latin1") name <- enc2utf8(name)
  Encoding(name) <- "unknown"
  dirs <- strsplit(Sys.getenv("PATH"), ":", fixed = TRUE)[[1L]]
  at <- if (grepl("/", name, fixed = TRUE, useBytes = TRUE)) name else file.path(dirs, name)
  at <- at[file.access(at, 1L) == 0L & !dir.exists(at)]
  if (length(at)) at[1L] else ""
}

#' A new name in `dir`, as tempfile(tmpdir = ) gives it. In a C locale that one
#' refuses a folder whose name is not ASCII, so only the last part of the name
#' comes from tempfile().
#' @noRd
ag_temp_path <- function(pattern, dir, fileext = "") {
  repeat {
    path <- file.path(dir, basename(tempfile(pattern, fileext = fileext)))
    if (!file.exists(path)) return(path)
  }
}

#' Text as valid UTF-8. A tool may hand back bytes that are not (the
#' contents of a Latin-1 file, say); kept as they are they make the saved
#' trace unreadable and the next request malformed, so each is replaced
#' with U+FFFD.
#' @noRd
ag_valid_utf8 <- function(text) {
  text <- ag_enc2utf8(text)
  if (is.na(text) || validUTF8(text)) return(text)
  # U+FFFD as bytes with no mark: in a C locale iconv() writes a marked one
  # as "<U+FFFD>".
  out <- iconv(text, "UTF-8", "UTF-8", sub = rawToChar(as.raw(c(0xef, 0xbf, 0xbd))))
  if (is.na(out) || !validUTF8(out)) out <- iconv(text, "UTF-8", "ASCII", sub = "?")
  if (is.na(out)) out <- ""
  Encoding(out) <- "UTF-8"
  out
}

#' A file's text for showing and matching. `x` is the file's bytes: a raw
#' vector (sb$read_raw()) or one string (sb$read()). Valid UTF-8 is returned
#' as it is. Bytes that are not are read as Windows-1252, else Latin-1
#' (older R packages declare `Encoding: latin1`), when turning the result
#' back gives the same bytes. A file with a NUL byte is not text (UTF-16
#' text has them too), nor is one that is not UTF-8 and holds control bytes
#' no text file has: a string cannot hold the first, and the second is a
#' binary file that Latin-1 would take as text, since it takes any byte.
#' Returns `text` (valid UTF-8, or NULL when the bytes are not text),
#' `encoding` ("UTF-8", "CP1252" or "latin1"; NA with no text) and, with no
#' text, `why` ("nul", "control" or "encoding").
#' @noRd
ag_file_text <- function(x) {
  raw <- if (is.raw(x)) x else charToRaw(x)
  none <- function(why) list(text = NULL, encoding = NA_character_, why = why)
  if (any(raw == as.raw(0L))) return(none("nul"))
  txt <- ag_bytes_text(raw)
  if (validUTF8(txt)) return(list(text = txt, encoding = "UTF-8"))
  # Tab, line feed, form feed, carriage return and escape are the control
  # bytes text files hold.
  if (any(raw < as.raw(0x20L) & !raw %in% as.raw(c(0x09L, 0x0aL, 0x0cL, 0x0dL, 0x1bL)))) {
    return(none("control"))
  }
  for (enc in c("CP1252", "latin1")) {
    out <- tryCatch(suppressWarnings(iconv(list(raw), enc, "UTF-8")),
                    error = function(e) NA_character_)
    if (length(out) != 1L || is.na(out) || !validUTF8(out)) next
    if (identical(ag_file_bytes(out, enc), raw)) {
      Encoding(out) <- "UTF-8"
      return(list(text = out, encoding = enc))
    }
  }
  none("encoding")
}

#' The line a tool answers with for a file ag_file_text() does not take as
#' text. `cannot` ends the sentence: what the tool cannot do, and what to do.
#' @noRd
ag_not_text_note <- function(path, dec, cannot) {
  what <- switch(dec$why %ag||% "encoding",
                 nul = "holds NUL bytes, so it is not a text file (UTF-16 text holds them too)",
                 control = "is not UTF-8 and holds control bytes, so it is not a text file",
                 "is not text in UTF-8, Windows-1252 or Latin-1")
  sprintf("%s %s, and %s", path, what, cannot)
}

#' A file's bytes for a tool: from the sandbox's read_raw(), or from read()
#' for a sandbox that has none.
#' @noRd
ag_tool_read <- function(sb, path) {
  if (is.function(sb$read_raw)) sb$read_raw(path) else charToRaw(sb$read(path))
}

#' UTF-8 `text` as the bytes of a file in `encoding`, or NULL when it holds a
#' character that encoding has no byte for.
#' @noRd
ag_file_bytes <- function(text, encoding) {
  out <- tryCatch(suppressWarnings(iconv(ag_enc2utf8(text), "UTF-8", encoding, toRaw = TRUE))[[1]],
                  error = function(e) NULL)
  if (is.raw(out)) out else NULL
}

#' The name of an encoding from ag_file_text(), for a message.
#' @noRd
ag_encoding_label <- function(encoding) {
  switch(encoding, CP1252 = "Windows-1252", latin1 = "Latin-1", encoding)
}

#' A text file's lines as valid UTF-8, from its path or its bytes. A line ends
#' at a line feed alone, as view counts them; readLines() ends one at a lone
#' carriage return too. A carriage return before the line feed is left out, and
#' so are a byte order mark and what follows a NUL byte in its line. A line that is not valid UTF-8 is
#' read as ag_file_text() reads a file (Windows-1252, else Latin-1), so a
#' search matches it and shows it; left as it was, grepl() skips it with a
#' warning and the search says there is no match.
#' @noRd
ag_read_lines <- function(x) {
  if (!is.raw(x)) x <- readBin(x, "raw", n = file.size(x))
  if (length(x) >= 3L && identical(x[1:3], as.raw(c(0xefL, 0xbbL, 0xbfL)))) x <- x[-(1:3)]
  if (any(x == as.raw(0L))) {
    ends <- x == as.raw(10L)
    line <- cumsum(ends) - ends
    nul <- which(x == as.raw(0L))
    nul <- nul[!duplicated(line[nul])]
    from <- rep(Inf, max(line) + 1)
    from[line[nul] + 1] <- nul
    x <- x[ends | seq_along(x) < from[line + 1]]
  }
  lines <- if (length(x)) strsplit(rawToChar(x), "\n", fixed = TRUE, useBytes = TRUE)[[1L]] else character(0)
  lines <- sub("\r$", "", lines, useBytes = TRUE)
  Encoding(lines) <- "UTF-8"
  bad <- !validUTF8(lines)
  if (!any(bad)) return(lines)
  for (enc in c("CP1252", "latin1")) {
    out <- tryCatch(suppressWarnings(iconv(lines[bad], enc, "UTF-8")),
                    error = function(e) NA_character_)
    if (length(out) == sum(bad) && !anyNA(out) && all(validUTF8(out))) {
      lines[bad] <- out
      return(lines)
    }
  }
  lines[bad] <- vapply(lines[bad], ag_valid_utf8, "", USE.NAMES = FALSE)
  lines
}

#' Why a search does not read a file: "large" (over 1 MB), "binary" (a NUL
#' byte in its first 8,000 bytes) or "unread" (its size cannot be read). NA
#' for a text file that is searched.
#' @noRd
ag_search_skip <- function(p) {
  sz <- file.size(p)
  if (is.na(sz)) return("unread")
  if (sz > 1e6) return("large")
  if (any(readBin(p, "raw", min(sz, 8000)) == as.raw(0))) return("binary")
  NA_character_
}

#' The line that ends a search result when files were left out for their
#' size or content: the large ones by name (at most 5, and a count of the
#' rest), the others as a count. NULL when none was. `how` ends the line.
#' @noRd
ag_search_skip_note <- function(large, other, how = NULL) {
  if (!length(large) && !length(other)) return(NULL)
  parts <- c(
    if (length(large)) {
      sprintf("%d file%s over 1 MB (%s%s)", length(large), if (length(large) == 1L) "" else "s",
              paste(utils::head(large, 5L), collapse = ", "),
              if (length(large) > 5L) sprintf(" and %d more", length(large) - 5L) else "")
    },
    if (length(other)) {
      sprintf("%d binary file%s", length(other), if (length(other) == 1L) "" else "s")
    })
  paste0("[Not searched: ", paste(parts, collapse = " and "), ".",
         if (!is.null(how)) paste0(" ", how), "]")
}

#' The line of a search result that names the links not followed, or NULL.
#' @noRd
ag_search_outside_note <- function(outside, place) {
  if (!length(outside)) return(NULL)
  sprintf("[Not searched, because %s not stay in %s: %s%s.]",
          if (length(outside) == 1L) "it does" else "they do", place,
          paste(utils::head(outside, 5L), collapse = ", "),
          if (length(outside) > 5L) sprintf(" and %d more", length(outside) - 5L) else "")
}

#' The largest k from 0 to `m` for which `fits(k)` holds, when it holds for
#' 0 and for every k below one it holds for. About log2(m) calls of `fits`.
#' @noRd
ag_most_that_fits <- function(m, fits) {
  if (m < 1L) return(0L)
  if (fits(m)) return(as.integer(m))
  lo <- 0L
  hi <- as.integer(m)
  while (hi - lo > 1L) {
    mid <- (lo + hi) %/% 2L
    if (fits(mid)) lo <- mid else hi <- mid
  }
  lo
}

#' A file's first and last line to show, from the `start` and `end` a model
#' gave and the file's `n` lines. Compared as numbers: a JSON integer may be
#' past R's integer range (an `end` of 9999999999 for "to the end"), where
#' as.integer() gives NA. NULL when the range holds no line.
#' @noRd
ag_line_range <- function(args, n) {
  from <- max(1, as.numeric(args$start %ag||% 1))
  to <- min(n, as.numeric(args$end %ag||% n))
  if (is.na(from) || is.na(to) || from > to) return(NULL)
  c(as.integer(from), as.integer(to))
}

#' The tool definitions of a profile, for hr_call(tools =). With
#' `test_filter`, run_tests is offered with its optional `filter`.
#' @noRd
ag_tool_defs <- function(profile = "bash_plus_atomic", test_filter = FALSE, extra = character(0),
                         omit = character(0)) {
  names <- ag_tool_profiles(omit)[[profile]]
  if (is.null(names)) {
    ag_abort(sprintf("Unknown tool profile '%s'. Profiles: %s.", profile,
                     paste(names(ag_tool_profiles()), collapse = ", ")), "gr_bad_setting")
  }
  if (!length(names)) ag_abort("tools.omit leaves the catalog empty.", "gr_bad_setting")
  names <- c(names, ag_extra_tools(extra, names, omit))
  lapply(names, function(n) {
    if (identical(n, "run_tests") && isTRUE(test_filter)) return(ag_run_tests_filter_tool())
    ag_entry("tools", n, "tool")$tool
  })
}

#' The tools of `extra` to offer beyond the catalog `catalog`: each must be
#' registered and read-only. A tool another layer registers runs in this R
#' process, outside the sandbox, so only tools that cannot change the
#' workspace are offered this way; the policy, the protected paths and the
#' patch were written for the built-in tools that write. Names already in
#' the catalog are dropped.
#' @noRd
ag_extra_tools <- function(extra, catalog, omit = character(0)) {
  extra <- extra %ag||% character(0)
  if (!is.character(extra) || anyNA(extra)) {
    ag_abort("`tools.extra` must be a character vector of tool names.", "gr_bad_setting")
  }
  extra <- setdiff(unique(extra), c(catalog, omit))
  if (any(c("set_parameter", "search_knowledge", "read_knowledge") %in% extra)) {
    ag_abort(paste("set_parameter is offered only when params.model_may_set is TRUE, and the",
                   "knowledge tools only when knowledge.sources names something; not through",
                   "tools.extra."), "gr_bad_setting")
  }
  for (n in extra) {
    e <- ag_entry("tools", n, "tool")
    if (isTRUE(e$mutates)) {
      ag_abort(sprintf(paste("Tool '%s' can change the workspace, and `tools.extra` offers",
                             "read-only tools only."), n), "gr_bad_setting")
    }
  }
  extra
}

#' The names of the tools this layer registers itself.
#' @noRd
ag_builtin_tool_names <- function() {
  c(unique(unlist(ag_tool_profiles(), use.names = FALSE)), "set_parameter",
    "search_knowledge", "read_knowledge")
}

#' The functions of the tools this layer registers itself, by name.
#' @noRd
ag_builtin_tool_fns <- function() {
  list(bash = tool_bash, search = tool_search, view = tool_view, edit = tool_edit,
       create = tool_create, run_tests = tool_run_tests, set_parameter = tool_set_parameter,
       search_knowledge = tool_search_knowledge, read_knowledge = tool_read_knowledge)
}

#' Whether a registered tool is this layer's own: its name is a built-in's
#' and its function is the one this layer registered under it. A function
#' someone else registered under a built-in's name is not, so it runs as any
#' tool from outside does: with the workspace only, and read-only.
#' @noRd
ag_is_builtin_tool <- function(entry) {
  fn <- ag_builtin_tool_fns()[[entry$name %ag||% ""]]
  !is.null(fn) && identical(entry$fn, fn)
}

#' The reference set of a run: each text file under `sources`, by the name
#' the model sees (the source's own name, then the path inside it), to its
#' full path. Hidden folders and files over 1 MB or with NUL bytes are left
#' out; their names are the attributes "large" and "binary", set only when
#' there are any. So is what a link in a source folder leads to outside it,
#' since these files are read on the host: the attribute "outside" names the
#' links, never what lies beneath one. A source may itself be a link. A source
#' that does not exist is an error.
#' @noRd
ag_knowledge_files <- function(sources, pin = FALSE) {
  out <- direct <- outside <- character(0)
  if (!length(sources)) return(out)
  for (s in sources) {
    if (!file.exists(s)) {
      ag_abort(sprintf("The knowledge source '%s' does not exist.", s), "gr_bad_setting")
    }
    s <- normalizePath(s, winslash = "/")
    if (file.exists(file.path(s, ".ag_notes"))) {
      ag_abort(sprintf(paste("'%s' is the folder of an ag_notes(), with notes nobody accepted.",
                             "Give what ag_notes_folder() returns."), s), "gr_bad_setting")
    }
    base <- basename(s)
    files <- if (dir.exists(s)) {
      rel <- ag_list_files(s, recursive = TRUE, all.files = FALSE)
      left <- ag_knowledge_outside(s, rel)
      outside <- c(outside, file.path(base, unique(left[!is.na(left)])))
      rel <- rel[is.na(left)]
      stats::setNames(file.path(s, rel), file.path(base, rel))
    } else {
      direct <- c(direct, base)
      stats::setNames(s, base)
    }
    out <- c(out, files)
  }
  # The names are what the model sees; the paths stay as the file system has them.
  if (length(out)) names(out) <- ag_shown_names(names(out))
  direct <- ag_shown_names(direct)
  outside <- ag_shown_names(outside)
  if (anyDuplicated(names(out))) {
    ag_abort("Two knowledge files have the same visible name. Give each a distinct name.",
             "gr_bad_setting")
  }
  if (length(out)) out <- out[order(audit_sort_key(names(out)), method = "radix")]
  inspected <- vapply(out, function(p) {
    bytes <- ag_knowledge_bytes(p)
    if (is.raw(bytes)) digest::digest(bytes, algo = "sha256", serialize = FALSE) else bytes
  }, "")
  large <- inspected == "large"
  binary <- inspected %in% c("binary", "unread")
  omitted <- large | binary
  if (any(omitted & names(out) %in% direct)) {
    ag_abort("A selected knowledge file is unreadable, binary or over 1 MB.", "gr_bad_setting")
  }
  files <- out[!omitted]
  if (!length(files)) files <- character(0)
  if (any(large)) attr(files, "large") <- names(out)[large]
  if (any(binary)) attr(files, "binary") <- names(out)[binary]
  if (length(outside)) {
    attr(files, "outside") <- outside[order(audit_sort_key(outside), method = "radix")]
  }
  if (pin) attr(files, "sha256") <- inspected[!omitted]
  files
}

#' For each file `rel` listed under the folder `root` (its resolved path), the
#' first step of its name that leads outside the folder, or NA when none does.
#' @noRd
ag_knowledge_outside <- function(root, rel) {
  pre <- paste0(sub("/+$", "", root), "/")
  same <- if (.Platform$OS.type == "windows") tolower else identity
  # A link that leads nowhere keeps its own name, and is left out as unreadable.
  out <- function(p) {
    real <- normalizePath(file.path(root, p), winslash = "/", mustWork = FALSE)
    !startsWith(same(real), same(pre))
  }
  steps <- strsplit(rel, "/", fixed = TRUE)
  paths <- lapply(steps, function(s) Reduce(function(a, b) paste0(a, "/", b), s, accumulate = TRUE))
  # Each distinct step is resolved once.
  all <- unique(unlist(paths, use.names = FALSE))
  leaves <- all[vapply(all, out, NA)]
  vapply(paths, function(p) p[p %in% leaves][1L], "")
}

#' Read a bounded amount once, including bytes beyond the initial 8 KB
#' sampled by repository search. A changed size invalidates the read.
#' @noRd
ag_knowledge_bytes <- function(path) {
  tryCatch({
    # The file a link leads to: Windows may give the link's own size, 0.
    path <- normalizePath(path, winslash = "/", mustWork = TRUE)
    size <- file.size(path)
    if (is.na(size) || !utils::file_test("-f", path)) return("unread")
    if (size > 1e6) return("large")
    bytes <- readBin(path, "raw", n = size + 1)
    if (length(bytes) != size) return("unread")
    if (any(bytes == as.raw(0))) "binary" else bytes
  }, warning = function(w) "unread", error = function(e) "unread")
}

#' @noRd
ag_knowledge_hash <- function(files) {
  if (is.null(attr(files, "sha256"))) {
    if (!length(files)) return(NA_character_)
    return(hr_hash(list(names = names(files), md5 = unname(tools::md5sum(files)))))
  }
  # `outside` only when there is any, so a set without links keeps its hash.
  hr_hash(c(list(sha256 = attr(files, "sha256"), large = attr(files, "large"),
                 binary = attr(files, "binary")),
            if (length(attr(files, "outside"))) list(outside = attr(files, "outside"))))
}

#' @noRd
ag_resume_knowledge <- function(sources, environment) {
  if (!length(sources)) return(character(0))
  files <- tryCatch(ag_knowledge_files(sources, pin = TRUE), error = function(e) NULL)
  if (!is.null(files)) {
    hash <- environment[["knowledge_hash"]]
    if (identical(environment[["knowledge_format"]], 2L) &&
        identical(hash, ag_knowledge_hash(files))) return(files)
    # An older run recorded just the names and MD5 sums of readable files.
    if (length(files) && is.null(environment[["knowledge_format"]]) &&
        identical(hash, hr_hash(list(names = names(files), md5 = unname(tools::md5sum(files)))))) {
      return(files)
    }
  }
  ag_abort("The knowledge files changed or could not be verified. Start a new run.",
           "ag_config_mismatch")
}

#' @noRd
ag_knowledge_lines <- function(files, name) {
  path <- files[[name]]
  hashes <- attr(files, "sha256")
  if (is.null(hashes)) return(ag_read_lines(path))
  bytes <- ag_knowledge_bytes(path)
  if (!is.raw(bytes) ||
      !identical(hashes[[name]], digest::digest(bytes, algo = "sha256", serialize = FALSE))) {
    ag_abort("A reference changed after the run started. Prepare a new run.", "ag_config_mismatch")
  }
  ag_read_lines(bytes)
}

#' A small reference set for the tools' conformance check: notes/style.md,
#' in a folder of its own outside the workspace.
#' @noRd
ag_knowledge_check_ctx <- function(sb) {
  d <- file.path(tempfile("ag-kb-"), "notes")
  dir.create(d, recursive = TRUE)
  writeLines(c("# Style", "Prefer vapply over sapply."), file.path(d, "style.md"))
  list(knowledge = ag_knowledge_files(d))
}

#' The two read-only tools over the reference set.
#' @noRd
ag_knowledge_tools <- function() {
  list(
    hr_tool("search_knowledge", paste(
      "Search the reference material a person provided for this task (read-only, not the",
      "repository) for a string. Files over 1 MB and binary files are not part of it."),
      list(type = "object", properties = list(pattern = list(type = "string",
                                                             description = "The text to find.")),
           required = list("pattern"))),
    hr_tool("read_knowledge", paste(
      "Read a file of the reference material, by the name search_knowledge shows, in parts",
      "with start and end."),
      list(type = "object", properties = list(
        path = list(type = "string", description = "The file's name, as search shows it."),
        start = list(type = "integer", description = "The first line."),
        end = list(type = "integer", description = "The last line.")),
        required = list("path"))))
}

#' Show the first match on a long line, with up to 80 characters before it.
#' @noRd
ag_search_excerpt <- function(lines, pattern, regex = FALSE) {
  pos <- regexpr(pattern, lines, fixed = !regex, perl = regex)
  start <- pmax(1L, pos + attr(pos, "match.length") - 200L)
  start <- ifelse(start > 1L, pmax(start, pos - 80L), start)
  start <- pmin(start, pmax(1L, pos))
  trimws(substring(lines, start, start + 199L))
}

#' search_knowledge: matching lines of the reference set.
#' @noRd
tool_search_knowledge <- function(args, ctx) {
  files <- ctx$knowledge %ag||% character(0)
  if (!ag_is_string(args$pattern)) {
    return(ag_observation("Give a pattern to search for.", FALSE, "bad_args"))
  }
  limit <- ctx$search_max_hits %ag||% 100L
  hits <- character(0)
  for (nm in names(files)) {
    lines <- ag_knowledge_lines(files, nm)
    m <- which(grepl(args$pattern, lines, fixed = TRUE))
    if (length(m)) hits <- c(hits, sprintf("%s:%d: %s", nm, m, ag_search_excerpt(lines[m], args$pattern)))
    if (length(hits) > limit) break
  }
  skipped <- c(ag_search_outside_note(attr(files, "outside"), "the reference folder"),
               ag_search_skip_note(attr(files, "large"), attr(files, "binary")))
  if (!length(hits)) {
    return(ag_observation(c(sprintf("No match for '%s'.", args$pattern), skipped)))
  }
  more <- length(hits) > limit
  ag_observation(c(utils::head(hits, limit),
                   if (more) sprintf("[More than %d matches; narrow the search.]", limit),
                   skipped))
}

#' read_knowledge: lines of one reference file, a page at a time. A page is
#' at most knowledge.max_tokens, and at most the tool-output cap
#' (tools.output_tokens), footer included: a page over that cap would have
#' its middle cut after this tool returned, while the footer told the model
#' to read on from the line after the page. The page is found by halving,
#' so the text is counted about log2(lines) times, not once per line.
#' @noRd
tool_read_knowledge <- function(args, ctx) {
  files <- ctx$knowledge %ag||% character(0)
  p <- files[args$path %ag||% ""]
  if (!ag_is_string(args$path) || is.na(p)) {
    left <- args$path %ag||% "" %in% c(attr(files, "large"), attr(files, "binary"))
    away <- args$path %ag||% "" %in% attr(files, "outside")
    return(ag_observation(sprintf(
      "No reference file '%s'.%s Use search_knowledge to find names.", args$path %ag||% "",
      if (left) " A file of that name is over 1 MB or binary, so it is not read here."
      else if (away) " A link of that name leads outside the reference folder, so it is not read."
      else ""),
      FALSE, "no_file"))
  }
  lines <- ag_knowledge_lines(files, args$path)
  n <- length(lines)
  if (!n) return(ag_observation("(empty file)"))
  range <- ag_line_range(args, n)
  if (is.null(range)) {
    return(ag_observation(sprintf("The file has %d lines.", n), FALSE, "bad_args"))
  }
  from <- range[1]
  to <- range[2]
  cap <- min(ctx$knowledge_max_tokens %ag||% 4000L, ctx$observation_cap %ag||% 2000)
  rows <- sprintf("%d: %s", from:to, lines[from:to])
  count <- function(x) hr_count_tokens(paste(x, collapse = "\n"))
  if (count(rows) <= cap) return(ag_observation(rows))
  stopped <- function(k) {
    sprintf("[Stopped at line %d of %d: the read limit. Read on with start = %d.]",
            from + k - 1L, n, from + k)
  }
  k <- ag_most_that_fits(length(rows) - 1L, function(k) {
    k == 0L || count(c(rows[seq_len(k)], stopped(k))) <= cap
  })
  if (k > 0L) return(ag_observation(c(rows[seq_len(k)], stopped(k))))
  # The first line alone is over the limit. Its start is shown, cut to fit:
  # with nothing shown, the same call would give the same answer for ever.
  cut_note <- function(chars) {
    sprintf("[Line %d of %d is longer than the read limit: its first %d characters are shown.%s]",
            from, n, chars,
            if (from == n) "" else sprintf(" Read on with start = %d.", from + 1L))
  }
  head_of <- function(chars) sprintf("%d: %s", from, substr(lines[from], 1L, chars))
  chars <- ag_most_that_fits(nchar(lines[from]), function(m) {
    count(c(head_of(m), cut_note(m))) <= cap
  })
  ag_observation(c(head_of(chars), cut_note(chars)))
}

#' A setting's value as the model and the trace see it: with a decimal
#' point whatever `options(OutDec)` says.
#' @noRd
ag_show_value <- function(x) format(x, decimal.mark = ".")

#' The set_parameter tool as offered to the model: the settings it may set,
#' and the bounds of each, are in its description.
#' @noRd
ag_set_parameter_tool <- function(bounds) {
  show <- vapply(names(bounds), function(k) {
    b <- bounds[[k]]
    if (is.numeric(b)) sprintf("%s (%s to %s)", k, ag_show_value(b[1]), ag_show_value(b[2]))
    else sprintf("%s (one of %s)", k, paste(b, collapse = ", "))
  }, "")
  hr_tool("set_parameter", paste0(
    "Change one setting of this run, within the bounds a person allowed, and say why. ",
    "Settings you may change: ", paste(show, collapse = "; "), "."),
    list(type = "object", properties = list(
      setting = list(type = "string", enum = as.list(names(bounds)),
                     description = "The setting to change."),
      # A number when every setting offered is a number; otherwise text, and
      # a number given as text is read as one.
      value = list(type = if (all(vapply(bounds, is.numeric, logical(1)))) "number" else "string",
                   description = "Its new value."),
      reason = list(type = "string", description = "Why this value suits the task now.")),
      required = list("setting", "value", "reason")))
}

#' A setting's value now: what the model last set, or `default`.
#' @noRd
ag_live <- function(ctx, key, default) {
  if (is.environment(ctx$live) && exists(key, envir = ctx$live, inherits = FALSE)) {
    ctx$live[[key]]
  } else default
}

#' The set_parameter tool: check the value against the person's bounds, set
#' it for the rest of the run, and log the change with its reason.
#' @noRd
tool_set_parameter <- function(args, ctx) {
  bounds <- ctx$model_bounds %ag||% list()
  key <- args$setting
  if (!ag_is_string(key) || is.null(bounds[[key]])) {
    return(ag_observation(sprintf("You may change only: %s.",
                                  paste(names(bounds), collapse = ", ")), FALSE, "bad_args"))
  }
  if (!ag_is_string(args$reason)) {
    return(ag_observation("Give a reason for the change.", FALSE, "bad_args"))
  }
  b <- bounds[[key]]
  val <- args$value
  if (is.numeric(b)) {
    val <- suppressWarnings(as.numeric(val))
    ok <- length(val) == 1L && !is.na(val) && val >= b[1] && val <= b[2]
    shown <- sprintf("%s to %s", ag_show_value(b[1]), ag_show_value(b[2]))
  } else {
    ok <- ag_is_string(val) && val %in% b
    shown <- paste(b, collapse = ", ")
  }
  if (!ok) {
    return(ag_observation(sprintf("%s must be within %s; it is unchanged.", key, shown),
                          FALSE, "out_of_bounds"))
  }
  old <- ag_live(ctx, key, NA)
  ctx$live[[key]] <- val
  hr_trace_event(ctx$trace, "parameter", key = key, old = ag_show_value(old),
                 new = ag_show_value(val), bound = shown, actor = "model", reason = args$reason)
  ag_observation(sprintf("%s is now %s (it was %s).", key, ag_show_value(val), ag_show_value(old)))
}

#' What a tool from another layer is given: the workspace's root, a function
#' that turns a path relative to it into a full path (refusing one outside
#' it), and the tool-call timeout in seconds.
#' @noRd
ag_extra_tool_ctx <- function(ctx) {
  sb <- ctx$sandbox
  list(root = sb$root, path = function(p) sb$path(p), timeout = ctx$timeout)
}

#' run_tests as offered with tools.test_filter: an optional `filter`.
#' @noRd
ag_run_tests_filter_tool <- function() {
  hr_tool("run_tests", paste(
    "Run the repository's tests and see which fail and why. Give `filter` to run only the",
    "test files whose names match it, which is much faster than the whole suite."),
    list(type = "object", properties = list(filter = list(
      type = "string",
      description = paste("A regular expression matched against test file names without",
                          "\"test-\" and \".R\", as testthat's filter: \"^parse$\" runs",
                          "tests/testthat/test-parse.R."))),
      required = list()))
}

#' Run one tool call the model asked for, through its registered tool, and
#' cap what it returned. `call` is a stored tool call (id, name, arguments as
#' JSON text). Never throws: every failure is an error observation, with
#' `kind` "bad_args", "unknown_tool", "path_escape" or "error".
#' @noRd
ag_tool_run <- function(call, ctx) {
  entry <- ag_state$tools[[call$name]]
  if (is.null(entry) || !call$name %in% vapply(ctx$tools %ag||% list(), function(t) t$name, "")) {
    return(ag_observation(sprintf("There is no tool named '%s'. The tools are: %s.", call$name,
                                  paste(vapply(ctx$tools, function(t) t$name, ""),
                                        collapse = ", ")), FALSE, "unknown_tool"))
  }
  # Arguments are checked against the definition the model was offered,
  # which a setting can extend (run_tests with tools.test_filter).
  offered <- ctx$tools[[match(call$name, vapply(ctx$tools, function(t) t$name, ""))]]
  # Decided by the function registered, not by the name: a function someone
  # registered under a built-in's name does not get a built-in's context.
  builtin <- ag_is_builtin_tool(entry)
  args <- ag_parse_args(call$arguments, offered, digits = !builtin)
  if (inherits(args, "ag_observation")) return(args)
  # A tool another layer registered sees only the workspace, never the
  # client, the policy or the sandbox, and must leave the workspace as it was.
  tool_ctx <- if (builtin) ctx else ag_extra_tool_ctx(ctx)
  before <- if (builtin) NULL else ctx$sandbox$diff()
  obs <- tryCatch(entry$fn(args, tool_ctx),
                  ag_path_escape = function(e) {
                    ag_observation(conditionMessage(e), FALSE, "path_escape")
                  },
                  ag_no_file = function(e) ag_observation(conditionMessage(e), FALSE, "no_file"),
                  error = function(e) {
                    ag_observation(paste("The tool failed:", conditionMessage(e)), FALSE, "error")
                  })
  if (!builtin && !identical(ctx$sandbox$diff(), before)) {
    ag_abort(sprintf(paste("Tool '%s' is registered as read-only but changed the workspace.",
                           "Register it with mutates = TRUE, or fix it."), call$name),
             "ag_tool_wrote")
  }
  if (!inherits(obs, "ag_observation") && is.list(obs) && is.character(obs[["text", exact = TRUE]])) {
    # A tool from another layer cannot build an ag_observation; a list with
    # `text` and, if it failed, `ok = FALSE` stands for one. By exact name:
    # `$` would read `text_width` for a missing `text`.
    failed <- identical(obs[["ok", exact = TRUE]], FALSE)
    kind <- obs[["kind", exact = TRUE]]
    obs <- ag_observation(obs[["text", exact = TRUE]], ok = !failed,
                          kind = if (is.character(kind) && length(kind) == 1L) kind
                                 else if (failed) "error" else "ok")
  }
  if (!inherits(obs, "ag_observation")) {
    obs <- ag_observation(paste(ag_plain_numbers(format(ag_plain_values(obs))), collapse = "\n"))
  }
  ag_cap_observation(obs, ctx)
}

#' An observation capped at the run's tool-output cap (hr_observation_cap()).
#' With a sandbox the full text goes to .harnessr/spill/ inside the
#' workspace, which the patch and the protected-path check leave out, so the
#' model can open the file the note names; a copy is kept in the run's
#' folder. Without a sandbox it goes to the run's folder alone.
#' @noRd
ag_cap_observation <- function(obs, ctx) {
  n <- ctx$observation_cap %ag||% 2000
  root <- ctx$sandbox$root
  in_ws <- ag_is_string(root) && dir.exists(root) && ag_spill_is_real(root)
  dir <- if (in_ws) file.path(root, ag_spill_rel) else ctx$spill_dir
  capped <- hr_observation_cap(obs$text, n = n, dir = dir)
  spill <- attr(capped, "spill")
  obs$truncated <- isTRUE(attr(capped, "truncated"))
  obs$full_tokens <- attr(capped, "tokens")
  obs$text <- as.character(capped)
  attributes(obs$text) <- NULL
  if (in_ws && !is.na(spill %ag||% NA_character_)) {
    rel <- paste0(ag_spill_rel, "/", basename(spill))
    obs$text <- sub(sprintf("The full output is in %s.", spill),
                    sprintf("The full output is in %s; view it with start and end to read it in parts.",
                            rel), obs$text, fixed = TRUE)
    if (ag_is_string(ctx$spill_dir)) {
      dir.create(ctx$spill_dir, recursive = TRUE, showWarnings = FALSE)
      kept <- file.path(ctx$spill_dir, basename(spill))
      # A copy a crash cut short is made again.
      if (!identical(unname(tools::md5sum(kept)), unname(tools::md5sum(spill)))) {
        tmp <- ag_temp_path(".observation-", dir = ctx$spill_dir)
        if (!file.copy(spill, tmp) || !isTRUE(suppressWarnings(file.rename(tmp, kept)))) {
          file.copy(spill, kept, overwrite = TRUE)
        }
        unlink(tmp, expand = FALSE)
      }
      spill <- kept
    }
  }
  # A command whose output was already cut to its last 64 KB has no full
  # copy anywhere: the file holds what was kept, and the note says so.
  if (isTRUE(obs$data$head_dropped)) {
    obs$text <- sub("The full output is in ", "What was kept of the output is in ", obs$text,
                    fixed = TRUE)
  }
  obs$spill <- spill
  obs
}

#' Whether the spill folder is a real folder of the workspace. The full
#' text is written by the harness itself, not through a tool, so a link the
#' model put at `.harnessr` or `.harnessr/spill` would send the file
#' wherever it points; the text then goes to the run's folder alone.
#' @noRd
ag_spill_is_real <- function(root) {
  for (p in file.path(root, c(".harnessr", ag_spill_rel))) {
    link <- ag_readlink(p)
    # NA is a name that does not exist yet, which is fine.
    if (!is.na(link) && nzchar(link)) return(FALSE)
    if (file.exists(p) && !dir.exists(p)) return(FALSE)
  }
  TRUE
}

#' Where tool output that was cut is kept inside the workspace. git ignores
#' it (the base's info/exclude), and search skips it.
#' @noRd
ag_spill_rel <- ".harnessr/spill"

#' The arguments of a call, parsed from JSON and checked against the tool's
#' schema: required fields present, and each field's JSON type right. An
#' error observation of kind "bad_args" otherwise, saying what to fix. With
#' `digits`, an argument that holds a whole number above 2^53, which a double
#' may round, is given with that number as text: it is an id. The tools of this
#' package take counts and line numbers, and go without.
#' @noRd
ag_parse_args <- function(json, tool, digits = FALSE) {
  bad <- function(msg) ag_observation(paste0("Bad arguments for ", tool$name, ": ", msg,
                                             " Call it again with valid arguments."),
                                      FALSE, "bad_args")
  if (is.character(json) && length(json) == 1L && trimws(json) %in% c("", "null")) json <- "{}"
  args <- tryCatch(jsonlite::parse_json(ag_marked(json) %ag||% "{}", simplifyVector = FALSE),
                   error = function(e) NULL)
  if (is.null(args) && !identical(trimws(json %ag||% "{}"), "{}")) {
    return(bad("they are not valid JSON."))
  }
  if (is.null(args) || identical(args, list())) args <- structure(list(), names = character(0))
  if (!is.list(args) || (length(args) && is.null(names(args)))) {
    return(bad("they must be a JSON object."))
  }
  props <- tool$parameters$properties %ag||% list()
  required <- unlist(tool$parameters$required %ag||% list())
  missing <- setdiff(required, names(args))
  if (length(missing)) return(bad(sprintf("missing %s.", paste0("`", missing, "`", collapse = ", "))))
  unknown <- setdiff(names(args), names(props))
  if (length(unknown)) {
    return(bad(sprintf("unknown %s.", paste0("`", unknown, "`", collapse = ", "))))
  }
  twice <- unique(names(args)[duplicated(names(args))])
  if (length(twice)) {
    return(bad(sprintf("%s given more than once.", paste0("`", twice, "`", collapse = ", "))))
  }
  # A null for an argument that may be left out means it was left out.
  args <- args[!(vapply(args, is.null, NA) & !names(args) %in% required)]
  for (nm in names(args)) {
    # A schema may give one type or a list of them.
    types <- as.character(unlist(props[[nm]]$type %ag||% "string"))
    v <- args[[nm]]
    fits <- function(type) switch(type,
      string = is.character(v) && length(v) == 1L,
      integer = is.numeric(v) && length(v) == 1L && !is.na(v) && v == round(v),
      number = is.numeric(v) && length(v) == 1L && !is.na(v),
      boolean = is.logical(v) && length(v) == 1L && !is.na(v),
      null = is.null(v),
      TRUE)
    if (length(types) && !any(vapply(types, fits, NA))) {
      return(bad(sprintf("`%s` must be a JSON %s.", nm, paste(types, collapse = " or "))))
    }
  }
  if (digits && isTRUE(grepl("[0-9]{16}", json, useBytes = TRUE))) {
    exact <- jsonlite::parse_json(ag_marked(json), simplifyVector = FALSE, bigint_as_char = TRUE)
    for (nm in names(args)) if (!identical(exact[[nm]], args[[nm]])) args[[nm]] <- exact[[nm]]
  }
  args
}

#' The guard state of a run: consecutive bad calls, and the recent calls for
#' repeat detection.
#' @noRd
ag_guards <- function(max_bad = 3L, max_repeat = 3L) {
  g <- new.env(parent = emptyenv())
  g$max_bad <- max_bad
  g$max_repeat <- max_repeat
  g$bad <- 0L
  g$recent <- character(0)
  g$nudged_repeat <- FALSE
  g
}

#' Count one tool call's outcome on the guards. Returns NULL to go on, or the
#' name of the guard that stops the run: "malformed_calls" after `max_bad`
#' bad calls in a row (the first one when `max_bad` is 0 or 1; a well-formed
#' call never stops the run this way), "repeat" when the same call comes `max_repeat` times
#' in a row after a nudge, or "nudge_repeat" the first time, for the loop to
#' warn the model once.
#' @noRd
ag_guard_count <- function(g, call, obs) {
  if (obs$kind %in% c("bad_args", "unknown_tool")) g$bad <- g$bad + 1L else g$bad <- 0L
  if (g$bad > 0L && g$bad >= max(1L, g$max_bad)) return("malformed_calls")
  key <- paste(call$name, call$arguments, sep = "\u0001")
  g$recent <- utils::tail(c(g$recent, key), g$max_repeat)
  if (length(g$recent) == g$max_repeat && length(unique(g$recent)) == 1L) {
    if (!g$nudged_repeat) {
      g$nudged_repeat <- TRUE
      g$recent <- character(0)
      return("nudge_repeat")
    }
    return("repeat")
  }
  NULL
}

# The built-in tools ----------------------------------------------------------

#' bash: run a shell command in the workspace.
#' @noRd
tool_bash <- function(args, ctx) {
  sh <- if (isTRUE(ctx$sandbox$isolates)) "sh" else ag_find_program("sh")
  res <- ctx$sandbox$exec(c(sh, "-c", args$command), timeout = ctx$timeout %ag||% 300)
  out <- ag_stream_kept(res$stdout, "stdout", res$stdout_cut)
  err <- ag_stream_kept(res$stderr, "stderr", res$stderr_cut)
  cut <- out$cut || err$cut
  if (identical(res$status, "timeout")) {
    return(ag_observation(c(sprintf("The command timed out after %s seconds and was stopped.",
                                    ag_plain_numbers(as.character(ctx$timeout %ag||% 300))),
                            out$note, out$text, err$note, err$text),
                          FALSE, "timeout",
                          data = c(list(status = res$status), if (cut) list(head_dropped = TRUE))))
  }
  if (identical(res$status, "error") && is.na(res$exit)) {
    return(ag_observation(c("The command did not run.", err$text,
                            if (nchar(args$command, "bytes") > 30000L) {
                              "Split it, or write a long file in parts, and run it again."
                            }), FALSE, "error", data = list(exit = res$exit, status = res$status)))
  }
  ag_observation(c(sprintf("exit code %s", res$exit),
                   if (nzchar(out$text) || out$cut) c("stdout:", out$note, out$text),
                   if (nzchar(err$text) || err$cut) c("stderr:", err$note, err$text)),
                 ok = TRUE, data = c(list(exit = res$exit, status = res$status),
                                     if (cut) list(head_dropped = TRUE)))
}

#' The bytes of a command's output stream that a command result keeps: its
#' last 64 KB (see hr_step_command()).
#' @noRd
.ag_stream_bytes <- 65536L

#' One stream of a command's result, for the model. A stream that was cut to
#' its last 64 KB starts in the middle of a line: that partial line is
#' dropped (a number or a secret may be split there), and `note` is a line
#' that says the start is gone and how to read all of it. Returns `text`,
#' `note` (NULL when nothing was cut) and `cut`. The result says whether it was
#' `cut`; one that does not is judged by its size.
#' @noRd
ag_stream_kept <- function(x, name, cut = NULL) {
  if (!is.character(x) || length(x) != 1L || is.na(x)) x <- ""
  # A cut that fell inside a character loses up to 3 more bytes.
  if (!isTRUE(cut) && (isFALSE(cut) || nchar(x, type = "bytes") < .ag_stream_bytes - 3L)) {
    return(list(text = x, note = NULL, cut = FALSE))
  }
  nl <- regexpr("\n", x, fixed = TRUE)
  list(text = if (nl > 0L) substring(x, nl + 1L) else "",
       note = sprintf(paste0("[The start of %s was dropped: only its last 64 KB is kept. To read ",
                             "all of it, send the output to a file and view the file in parts.]"),
                      name),
       cut = TRUE)
}

#' The workspace's text files under `path`: no binary file, nothing over 1 MB,
#' and nothing that is not really in the workspace. A listing can include
#' symbolic links, so every entry is resolved first and one whose real path
#' is outside the root (a link to a file elsewhere, or a file under a link
#' to a folder elsewhere) is left out before its size or content is read:
#' search runs in this R process, where a link made inside a container
#' would resolve against this machine's files. An entry that cannot be
#' resolved (a link that leads nowhere, say) is left out too. The result is
#' the relative names, with the resolved paths to read as attribute "real",
#' the workspace's own files left out for their size as attribute "large"
#' and for their content as attribute "binary", and what does not stay in
#' the workspace as attribute "outside". That attribute never holds
#' a name from beneath an outside link, since such a name is a fact about
#' the other place: each entry left out is cut back to its first step that
#' does not resolve inside the root, which is a name in a workspace folder
#' (the link itself), and the steps are de-duplicated. So a link to a folder
#' of 300 files is one entry, and neither the files' names nor their number
#' can be read from it. Attribute "unlisted" is `path`, relative to the root,
#' when no file under it is listed at all (an empty folder, or `.harnessr`).
#' @noRd
ag_text_files <- function(sb, path = "") {
  files <- if (is.function(sb$search_files)) sb$search_files() else sb$files()
  files <- files[!startsWith(files, ".harnessr/")]
  unlisted <- NULL
  if (ag_is_string(path) && !path %in% c(".", "/")) {
    # The name as the sandbox resolves it: `./R`, `R//a.R` and the absolute
    # name of the workspace are what view takes too.
    full <- sb$path(path)
    if (!file.exists(full)) {
      ag_abort(sprintf("No file or folder '%s' in the workspace.", path), "ag_no_file")
    }
    if (!identical(full, sb$root)) {
      pre <- substring(full, nchar(sb$root) + 2L)
      under <- function(f, p) f == p | startsWith(f, paste0(p, "/"))
      at <- under(files, pre)
      # On a Mac or Windows `BUILD` is the folder build/.
      if (!any(at)) at <- under(tolower(files), tolower(pre))
      files <- files[at]
      if (!length(files)) unlisted <- pre
    }
  }
  real_of <- function(p) {
    tryCatch(normalizePath(p, winslash = "/", mustWork = TRUE),
             error = function(e) NA_character_, warning = function(w) NA_character_)
  }
  root <- real_of(sb$root)
  root_pre <- paste0(sub("/+$", "", root), "/")
  is_in <- function(r) !is.na(root) & !is.na(r) & startsWith(r, root_pre)
  # Every step of a name must stay in the workspace, as ag_sandbox_path()
  # asks of a path: a name that leaves through a link and comes back is left
  # out too, so no hit line spells out what lies beneath such a link. Each
  # distinct step is resolved once.
  seen <- new.env(parent = emptyenv())
  step_in <- function(rel) {
    # The bytes: a C locale cannot name a variable by other letters.
    key <- paste(charToRaw(rel), collapse = "")
    v <- seen[[key]]
    if (is.null(v)) {
      v <- is_in(real_of(file.path(sb$root, rel)))
      assign(key, v, envir = seen)
    }
    v
  }
  first_out <- function(f) {
    parts <- strsplit(f, "/", fixed = TRUE)[[1]]
    for (k in seq_along(parts)) {
      step <- paste(parts[seq_len(k)], collapse = "/")
      if (!step_in(step)) return(step)
    }
    NA_character_
  }
  out_step <- vapply(files, first_out, "", USE.NAMES = FALSE)
  inside <- is.na(out_step)
  outside <- unique(out_step[!inside])
  real <- rep(NA_character_, length(files))
  real[inside] <- vapply(file.path(sb$root, files[inside]), real_of, "", USE.NAMES = FALSE)
  inside <- inside & is_in(real)
  # On Windows a link that leads nowhere resolves to its own name. It has no
  # size, so only the entries without one are looked at again.
  bare <- which(inside & file.size(real) == 0)
  if (length(bare)) {
    link <- ag_readlink(file.path(sb$root, files[bare]))
    gone <- bare[link %in% .ag_link_nowhere]
    inside[gone] <- FALSE
    outside <- unique(c(outside, files[gone]))
  }
  why <- rep(NA_character_, length(files))
  why[inside] <- vapply(real[inside], ag_search_skip, "", USE.NAMES = FALSE)
  keep <- inside & is.na(why)
  structure(files[keep], real = real[keep], outside = outside,
            large = files[inside & !is.na(why) & why == "large"],
            binary = files[inside & !is.na(why) & why != "large"], unlisted = unlisted)
}

#' search: lexical search over the workspace's text files. Entries that do
#' not stay in the workspace (a link that leads outside it or nowhere, and
#' everything beneath such a link) are not read. The result then ends with
#' one line that names those links, at most 5 of them and a count of the
#' rest. It names and counts workspace entries only, never anything beneath
#' an outside link. Files of the workspace over 1 MB, and binary files, are
#' not read either: one more line names the large ones and counts the
#' binary ones, on a "No match" result too, so that result is never read as
#' "the string is not in the repository". A `path` with no file that is
#' searched under it is named in a line too.
#' @noRd
tool_search <- function(args, ctx) {
  sb <- ctx$sandbox
  regex <- isTRUE(args$regex)
  if (regex) {
    ok <- tryCatch({ suppressWarnings(grepl(args$pattern, "", perl = TRUE)); TRUE },
                   error = function(e) FALSE)
    if (!ok) return(ag_observation("The pattern is not a valid regular expression.", FALSE,
                                   "bad_args"))
  }
  hits <- character(0)
  limit <- ctx$search_max_hits %ag||% 100L
  files <- ag_text_files(sb, args$path %ag||% "")
  real <- attr(files, "real")
  # From here on the names are only shown.
  for (a in c("outside", "large", "binary", "unlisted")) {
    if (length(attr(files, a))) attr(files, a) <- ag_shown_names(attr(files, a))
  }
  files <- ag_shown_names(files)
  outside <- attr(files, "outside")
  skipped <- ag_search_outside_note(outside, "the workspace")
  has_bash <- "bash" %in% vapply(ctx$tools %ag||% list(), function(t) t$name, "")
  skipped <- c(skipped, ag_search_skip_note(
    attr(files, "large"), attr(files, "binary"),
    if (has_bash) "Search those with a shell command, such as grep."))
  if (!is.null(attr(files, "unlisted"))) {
    skipped <- c(skipped, sprintf("[No file under '%s' is searched. Use view%s.]",
                                  attr(files, "unlisted"),
                                  if (has_bash) ", or grep in a shell command" else ""))
  }
  for (i in seq_along(files)) {
    f <- files[[i]]
    # The resolved path is read, the one that was checked.
    # A file that is not UTF-8 is read as view reads it, so its lines match.
    lines <- ag_read_lines(real[[i]])
    m <- which(grepl(args$pattern, lines, fixed = !regex, perl = regex, useBytes = FALSE))
    if (length(m)) hits <- c(hits, sprintf("%s:%d: %s", f, m, ag_search_excerpt(lines[m], args$pattern, regex)))
    if (length(hits) > limit) break
  }
  if (!length(hits)) {
    return(ag_observation(c(sprintf("No match for '%s'.", args$pattern), skipped)))
  }
  more <- length(hits) > limit
  ag_observation(c(utils::head(hits, limit),
                   if (more) sprintf("[More than %d matches; narrow the search.]", limit),
                   skipped))
}

#' view: a file's lines, numbered, or a folder's entries.
#' @noRd
tool_view <- function(args, ctx) {
  sb <- ctx$sandbox
  # No path, or an empty one, is the root: models ask for it that way.
  if (is.null(args$path) || identical(args$path, "")) args$path <- "."
  p <- sb$path(args$path)
  if (dir.exists(p)) {
    entries <- ag_list_files(p, all.files = TRUE, no.. = TRUE)
    entries <- entries[entries != ".git"]
    marks <- ifelse(dir.exists(file.path(p, entries)), paste0(ag_shown_names(entries), "/"),
                    ag_shown_names(entries))
    return(ag_observation(if (length(marks)) audit_sort(marks) else "(empty folder)"))
  }
  txt <- ag_tool_read(sb, args$path)
  # A file that is not UTF-8 (a Latin-1 source file, say) is shown as
  # Windows-1252 or Latin-1, with a line that says so; never as NA.
  dec <- ag_file_text(txt)
  if (is.null(dec$text)) {
    return(ag_observation(ag_not_text_note(args$path, dec, paste(
      "view cannot show it. Read it with a shell command.")), FALSE, "not_text"))
  }
  note <- if (!identical(dec$encoding, "UTF-8")) {
    sprintf(paste0("[%s is not UTF-8; it is shown as %s. edit works on it and keeps its ",
                   "encoding.]"), args$path, ag_encoding_label(dec$encoding))
  }
  lines <- strsplit(dec$text, "\n", fixed = TRUE)[[1]]
  n <- length(lines)
  if (!n) return(ag_observation("(empty file)"))
  range <- ag_line_range(args, n)
  if (is.null(range)) {
    return(ag_observation(sprintf("The file has %d lines.", n), FALSE, "bad_args"))
  }
  # Only here is it sure that the lines are shown, now or the time before.
  if (isTRUE(ctx$view_unchanged)) {
    same <- ag_view_unchanged(sb, args, txt, ctx)
    if (!is.null(same)) return(ag_observation(same))
  }
  shown <- lines[range[1]:range[2]]
  # A carriage return at a line's end cannot be seen in what is shown, so it
  # is left out and said once; edit matches such a file either way.
  cr <- endsWith(shown, "\r")
  if (any(cr)) {
    shown[cr] <- substr(shown[cr], 1L, nchar(shown[cr]) - 1L)
    note <- c(note, sprintf(paste0("[%s has CRLF line ends, which are not shown. edit matches ",
                                   "`old_text` with plain line ends and keeps the file's.]"),
                            args$path))
  }
  ag_observation(c(note, sprintf("%6d  %s", range[1]:range[2], shown)))
}

#' With tools.view_unchanged: the one-line note for a view of the same
#' lines of an unchanged file, or NULL to show them. The note is given once
#' in a row; asked again, the lines are shown. What was viewed is kept on
#' the sandbox, which lives as long as the run. The note points at output
#' "above", so it is given only while that output is sure to be there: a
#' view from before the conversation was last compacted (a compaction event
#' on the run's trace) may have been cleared or summed up, and is shown
#' again.
#' @noRd
ag_view_unchanged <- function(sb, args, txt, ctx = NULL) {
  key <- paste(args$path, args$start %ag||% "", args$end %ag||% "", sep = "|")
  sum <- txt  # the text itself: a file read once a step is small enough to keep
  at <- ag_compactions(ctx$trace)
  seen <- sb$views[[key]]
  if (!is.null(seen) && identical(seen$sum, sum) && !isTRUE(seen$noted) &&
      identical(seen$at, at)) {
    sb$views[[key]]$noted <- TRUE
    return(sprintf(paste0("%s%s has not changed since you last viewed it; that output is ",
                          "above. View it again to see it once more."), args$path,
                   if (is.null(args$start) && is.null(args$end)) "" else
                     sprintf(" (lines %s to %s)", args$start %ag||% 1, args$end %ag||% "end")))
  }
  if (is.null(sb$views)) sb$views <- list()
  sb$views[[key]] <- list(sum = sum, noted = FALSE, at = at)
  NULL
}

#' How many times the run's conversation has been compacted so far, from
#' the compaction events on its trace. 0 with no trace.
#' @noRd
ag_compactions <- function(trace) {
  if (!inherits(trace, "gr_trace")) return(0L)
  ev <- tryCatch(hr_trace_events(trace), error = function(e) NULL)
  sum(ev$label == "event.compaction", na.rm = TRUE)
}

#' edit: replace one exact string in a file. It must occur exactly once.
#' @noRd
tool_edit <- function(args, ctx) {
  sb <- ctx$sandbox
  raw_txt <- ag_tool_read(sb, args$path)
  if (!nzchar(args$old_text)) {
    return(ag_observation("`old_text` is empty; give the exact text to replace.", FALSE,
                          "bad_args"))
  }
  # A file that is not UTF-8 is matched as view shows it, and written back
  # in its own encoding, so the rest of the file keeps its bytes.
  dec <- ag_file_text(raw_txt)
  if (is.null(dec$text)) {
    return(ag_observation(ag_not_text_note(args$path, dec, paste(
      "edit cannot change it. Change it with a shell command.")), FALSE, "not_text"))
  }
  txt <- dec$text
  old <- args$old_text
  new_text <- args$new_text
  hits <- gregexpr(old, txt, fixed = TRUE)[[1]]
  n <- sum(hits > 0L)
  # A file whose every line ends in CRLF: view does not show the carriage
  # returns, so `old_text` copied from it joins lines with a bare line feed.
  # It is matched with the file's line ends, and `new_text` is written with
  # them, so the file does not end up with both kinds.
  lone_lf <- "(?<!\r)\n"
  if (grepl("\r\n", txt, fixed = TRUE) && !grepl(lone_lf, txt, perl = TRUE)) {
    if (n == 0L && grepl(lone_lf, old, perl = TRUE)) {
      old <- gsub(lone_lf, "\r\n", old, perl = TRUE)
      hits <- gregexpr(old, txt, fixed = TRUE)[[1]]
      n <- sum(hits > 0L)
    }
    new_text <- gsub(lone_lf, "\r\n", new_text, perl = TRUE)
  }
  if (n == 0L) {
    return(ag_observation(c(sprintf(paste0("`old_text` does not occur in %s. View the file and ",
                                           "copy the text exactly, spaces included."), args$path),
                            ag_edit_near(txt, args$old_text)),
                          FALSE, "no_match"))
  }
  at <- hits[1]
  # gregexpr() goes on after a match, so it does not see one that overlaps it.
  if (n == 1L && grepl(old, substring(txt, at + 1L), fixed = TRUE)) {
    return(ag_observation(sprintf(paste0("`old_text` occurs more than once in %s, at places that ",
                                         "overlap. Add lines around it so it occurs once."), args$path),
                          FALSE, "no_match"))
  }
  if (n > 1L) {
    return(ag_observation(sprintf(paste0("`old_text` occurs %d times in %s. Add lines around ",
                                         "it so it occurs once."), n, args$path), FALSE,
                          "no_match"))
  }
  new <- paste0(substr(txt, 1L, at - 1L), new_text,
                substr(txt, at + attr(hits, "match.length")[1], nchar(txt)))
  if (identical(dec$encoding, "UTF-8")) {
    sb$write(ag_write_path(sb, args$path), new)
  } else {
    bytes <- ag_file_bytes(new, dec$encoding)
    if (is.null(bytes)) {
      return(ag_observation(sprintf(paste0("%s is a %s file, and `new_text` holds a character ",
                                           "that encoding has no byte for. Use other characters, ",
                                           "or convert the file with a shell command first."),
                                    args$path, ag_encoding_label(dec$encoding)), FALSE,
                            "bad_args"))
    }
    sb$write(ag_write_path(sb, args$path), bytes)
  }
  ag_observation(sprintf("Edited %s.", args$path))
}

#' The file an edit of `path` changes: for a link in the workspace, the
#' file it leads to, so the link stays. The policy judges that file too, and
#' sb$write() checks its name again.
#' @noRd
ag_write_path <- function(sb, path) {
  full <- sb$path(path)
  link <- ag_readlink(full)
  if (is.na(link) || !nzchar(link)) return(path)
  root <- normalizePath(sb$root, winslash = "/", mustWork = TRUE)
  real <- normalizePath(full, winslash = "/", mustWork = TRUE)
  if (startsWith(real, paste0(root, "/"))) substring(real, nchar(root) + 2L) else path
}

#' Where `old_text` nearly occurs in `txt`, for a failed edit: a note when
#' it differs only in spaces, else the lines closest to its first line,
#' numbered. character(0) when nothing is close.
#' @noRd
ag_edit_near <- function(txt, old) {
  squash <- function(x) gsub("[ \t]+", " ", gsub("\r", "", x))
  no_cr <- function(x) gsub("\r", "", x, fixed = TRUE)
  # Carriage returns alone: view does not show them, so "copy them from
  # view" would be advice the model has already followed.
  if (nzchar(no_cr(old)) && grepl(no_cr(old), no_cr(txt), fixed = TRUE)) {
    return(paste("It occurs if carriage returns are ignored: the file mixes CRLF and plain line",
                 "ends, or `old_text` has a carriage return the file has not. View does not",
                 "show them; replace one line at a time, or use a shell command."))
  }
  # Text that is only white space matches anywhere once it is squashed, so
  # it gets no such hint.
  probe <- trimws(squash(old))
  if (nzchar(probe) && grepl(probe, squash(txt), fixed = TRUE)) {
    return("It occurs if spaces, tabs or line ends are ignored: copy them exactly from view.")
  }
  first <- trimws(strsplit(old, "\n", fixed = TRUE)[[1]])
  first <- first[nzchar(first)]
  lines <- strsplit(txt, "\n", fixed = TRUE)[[1]]
  if (!length(first) || !length(lines) || length(lines) > 20000L) return(character(0))
  probe <- substr(first[[1]], 1L, 200L)
  d <- as.vector(utils::adist(probe, substr(trimws(lines), 1L, 200L)))
  ok <- which(d <= max(2L, floor(nchar(probe) * 0.4)))
  if (!length(ok)) return(character(0))
  best <- utils::head(ok[order(d[ok])], 3L)
  c("The closest lines to its first line:", sprintf("%6d  %s", best, lines[best]))
}

#' create: write a new file. An existing file is not replaced.
#' @noRd
tool_create <- function(args, ctx) {
  sb <- ctx$sandbox
  # A name that ends in a slash is a folder's: writing it made a file of the
  # name without the slash and said the folder was created.
  if (grepl("/$", args$path)) {
    return(ag_observation(sprintf(paste0("%s names a folder, not a file. Give the path of the ",
                                         "file to create; its folders are made for it."),
                                  args$path), FALSE, "bad_args"))
  }
  if (sb$exists(args$path)) {
    return(ag_observation(sprintf("%s exists; change it with edit.", args$path), FALSE,
                          "exists"))
  }
  sb$write(args$path, args$content)
  ag_observation(sprintf("Created %s.", args$path))
}

#' run_tests: run the task's test command and report the result.
#' @noRd
tool_run_tests <- function(args, ctx) {
  if (is.null(ctx$test_argv)) {
    return(ag_observation("This task has no test command.", FALSE, "error"))
  }
  # A task with hidden tests has a test command aimed at those files, which
  # are not in the workspace until the end: the model gets the visible
  # tests instead, or it could never see a test result.
  argv <- ag_visible_test_argv(ctx)
  if (!is.null(args$filter)) {
    f <- args$filter
    if (!nzchar(trimws(f)) || nchar(f) > 200L) {
      return(ag_observation("`filter` must be a non-empty regular expression of at most 200 characters.",
                            FALSE, "bad_args"))
    }
    if (inherits(tryCatch(suppressWarnings(grepl(f, "")), error = function(e) e), "error")) {
      return(ag_observation(sprintf("`filter` is not a valid regular expression: %s", f),
                            FALSE, "bad_args"))
    }
    argv <- ag_filtered_test_argv(ctx$sandbox, f)
  }
  res <- ag_exec_tidy(ctx$sandbox, ctx$sandbox$exec(argv,
                                                     timeout = ctx$timeout %ag||% 300,
                                                     parse = "testthat"),
                      leave = ctx$policy$protected)
  verdict <- hr_tests_verdict(res)
  ag_observation(c(sprintf("Tests: %s. %s", verdict$status, verdict$detail),
                   hr_command_digest(res)),
                 ok = TRUE, data = list(verdict = verdict$status))
}

#' Run `code` (a test run) and remove the files and the empty folders
#' it left in the workspace, such as the `_problems/` folder and
#' `testthat-problems.rds` that testthat writes when a test fails: they are the harness's, not the model's, and
#' would otherwise end up in the patch, under the protected tests. A file it
#' changed or deleted is put back for the same reason. What it did under the
#' paths `leave` stays, for a caller that judges changes to protected paths.
#' A folder it closed is opened first, or nothing in it could be put back. One
#' that could not be read before stays closed: its files are not in `before`,
#' and the end of the run names it.
#' @noRd
ag_exec_tidy <- function(sb, code, leave = character(0)) {
  before <- sb$files()
  had <- sandbox_dirs(sb)
  shut <- sandbox_closed_dirs(sb, had)
  held <- ag_tidy_hold(sb)
  on.exit({
    sandbox_open_dirs(sb$root, except = shut)
    new <- setdiff(sb$files(), before)
    if (length(new)) {
      # By the names listed: sb$path() refuses a link that leads nowhere or
      # out of the workspace, and a test may leave one.
      ag_unlink(file.path(sb$root, new), aside = dirname(sb$root))
      if (is.function(sb$mark)) sb$mark(new)
    }
    # Folders the run made and left empty go too, whether or not a file was in
    # them. A folder is listed before those in it, so the deepest go first.
    for (p in file.path(sb$root, rev(setdiff(sandbox_dirs(sb), had)))) {
      if (!length(ag_list_files(p, all.files = TRUE, no.. = TRUE))) unlink(p, recursive = TRUE, expand = FALSE)
    }
    ag_tidy_undo(sb, held, leave)
  }, add = TRUE)
  force(code)
}

#' The files that differ from the base, and what the diff would lose of them:
#' `changed`, their names; `gone`, those that were removed; and `was`, the
#' state of each of the others (ag_tidy_state()). NULL when git cannot say, as
#' for a file that may not be read.
#' @noRd
ag_tidy_hold <- function(sb) {
  if (!is.function(sb$changed) || !is.function(sb$restore)) return(NULL)
  changed <- ag_tidy_changed(sb)
  if (is.null(changed)) return(NULL)
  gone <- changed$path[changed$status == "D"]
  # An ignored file is in no patch, and there may be many, so none is kept.
  ignored <- if (is.function(sb$left_out)) sb$left_out()
  keep <- setdiff(changed$path, c(gone, ignored))
  was <- lapply(keep, function(p) ag_tidy_state(sb, p))
  names(was) <- keep
  list(changed = changed$path, gone = gone, was = Filter(Negate(is.null), was))
}

#' @noRd
ag_tidy_changed <- function(sb) tryCatch(sb$changed("."), ag_sandbox_error = function(e) NULL)

#' What stands at `path`: the target of a link, or the bytes and the mode of a
#' regular file, and the real folder it is in, which tells a file from one of
#' the same bytes behind a link. NULL for anything else, and for a link on
#' Windows, where R cannot read the target as it was written.
#' @noRd
ag_tidy_state <- function(sb, path) {
  f <- file.path(sb$root, path)
  folder <- normalizePath(dirname(f), winslash = "/", mustWork = FALSE)
  if (is_link(f)) {
    to <- Sys.readlink(f)
    return(if (nzchar(to)) list(link = to, folder = folder))
  }
  if (!file.exists(f) || dir.exists(f)) return(NULL)
  read <- if (is.function(sb$read_raw)) sb$read_raw else sb$read
  tryCatch(list(bytes = read(path), mode = file.mode(f), folder = folder), error = function(e) NULL)
}

#' Put back what changed since ag_tidy_hold(): a file or a link it holds as it
#' was then, and any other as the base has it. What cannot be put back is told
#' in a warning, so the result of the test run is not lost with it.
#' @noRd
ag_tidy_undo <- function(sb, held, leave = character(0)) {
  if (is.null(held)) return(invisible(NULL))
  failed <- character(0)
  try_back <- function(paths, code) {
    tryCatch(force(code), error = function(e) failed <<- c(failed, paths))
  }
  ours <- function(paths) paths[!vapply(paths, ag_policy_under, NA, protected = leave)]
  for (p in ours(names(held$was))) {
    was <- held$was[[p]]
    if (identical(was, ag_tidy_state(sb, p))) next
    try_back(p, {
      ag_clear_way(sb, p)
      ag_tidy_place(sb, p, was)
    })
  }
  now <- ag_tidy_changed(sb)
  if (is.null(now)) {
    # A pipe, or a file that may not be read, in the place of one of the base
    # stops git. With it out of the way the file counts as removed.
    for (p in c(sandbox_special(sb$root), sandbox_unreadable(sb))) try_back(p, ag_clear_way(sb, p))
    now <- ag_tidy_changed(sb)
  }
  if (!is.null(now)) {
    # A removed file that came back is a new file, gone by now, unless it is a
    # link to a folder of the workspace, which sb$files() does not list.
    back <- ours(setdiff(held$gone, now$path[now$status == "D"]))
    back <- back[is_link(file.path(sb$root, back))]
    ag_unlink(file.path(sb$root, back), aside = dirname(sb$root))
    if (is.function(sb$mark)) sb$mark(back)
    fresh <- now[now$path %in% ours(setdiff(now$path, held$changed)), , drop = FALSE]
    failed <- c(failed, ag_restore_base(sb, fresh))
  }
  if (length(failed)) {
    warning(sprintf("%d file(s) the test run changed could not be put back, such as '%s'.",
                    length(failed), failed[1L]), call. = FALSE)
  }
  invisible(NULL)
}

#' Put the files in `changes` (from sb$changed()) back as the base has them,
#' and return the names of those that could not be. When git stops at one, each
#' is tried on its own with the way to it cleared, so the others still come back.
#' @noRd
ag_restore_base <- function(sb, changes) {
  if (!NROW(changes)) return(character(0))
  back <- function(rows, clear = FALSE) {
    tryCatch({
      if (clear) ag_clear_way(sb, rows$path)
      sb$restore(rows)
      TRUE
    }, error = function(e) FALSE)
  }
  if (back(changes)) return(character(0))
  # The new files first, as in sandbox_restore().
  changes <- changes[order(changes$status != "A"), , drop = FALSE]
  done <- vapply(seq_len(nrow(changes)), function(i) {
    back(changes[i, , drop = FALSE], clear = changes$status[i] != "A")
  }, NA)
  changes$path[!done]
}

#' Write the state `was`, from ag_tidy_state(), at `path`, where nothing is.
#' @noRd
ag_tidy_place <- function(sb, path, was) {
  f <- file.path(sb$root, path)
  if (is.null(was$link)) {
    # Closed to others while still empty: sb$write() keeps the mode of the file
    # it replaces, so the text is never in one with a wider mode. The owner may
    # write to it until the end, since Windows replaces no read-only file.
    sb$write(path, raw(0))
    Sys.chmod(f, was$mode | as.octmode("200"), use_umask = FALSE)
    sb$write(path, was$bytes)
    Sys.chmod(f, was$mode, use_umask = FALSE)
  } else {
    if (!suppressWarnings(file.symlink(was$link, f))) {
      ag_abort(sprintf("Could not write '%s'.", path), "ag_sandbox_error")
    }
    if (is.function(sb$mark)) sb$mark(path)
  }
  invisible(NULL)
}

#' Take away whatever stands at `path`, and a link or a file that stands where
#' one of its folders should be. What a link leads to is not touched.
#' @noRd
ag_clear_way <- function(sb, path) {
  hold <- ag_temp_path("ag-left-", dir = sb$dir %ag||% dirname(sb$root))
  dir.create(hold)
  on.exit(sandbox_remove(hold), add = TRUE)
  if (!sandbox_clear_way(sb$root, ag_native_names(path), hold)) {
    ag_abort(sprintf("Could not make room for '%s'.", path), "ag_sandbox_error")
  }
  invisible(NULL)
}

#' Put `text` back at `path` after a test run, or nothing when it is NULL. The
#' run may have left a folder there, or a link that leads out of the workspace,
#' which sb$write() and sb$remove() refuse, or have closed the file's folder.
#' @noRd
ag_put_back <- function(sb, path, text = NULL) {
  f <- file.path(sb$root, ag_native_names(path))
  sandbox_open_way(sb$root, path)
  if (is.null(text) && !is_link(f) && !file.exists(f)) return(invisible(NULL))
  escapes <- tryCatch(is.null(sb$path(path)), ag_path_escape = function(e) TRUE)
  if (escapes || dir.exists(f) || !dir.exists(dirname(f))) ag_clear_way(sb, path)
  if (is.null(text)) sb$remove(path) else sb$write(path, text)
  invisible(NULL)
}

#' The rules a tool's conformance check applies to its observation.
#' @noRd
tool_rules <- function() {
  list(
    returns_observation = function(o) inherits(o, "ag_observation"),
    text_is_one_string = function(o) is.character(o$text) && length(o$text) == 1L && !is.na(o$text),
    ok_is_logical = function(o) is.logical(o$ok) && length(o$ok) == 1L && !is.na(o$ok),
    example_succeeds = function(o) list(ok = isTRUE(o$ok), detail = o$text))
}

#' The `check` of the tool kind: run the tool's example call on a small
#' repository made for the check, through the same path a loop takes.
#' @noRd
check_agent_tool <- function(name, client = NULL, path = NULL, input = NULL, ...) {
  entry <- ag_entry("tools", name, "tool")
  example <- input %ag||% entry$example
  if (is.null(example)) {
    ag_abort(sprintf("Tool '%s' has no example call to check it with.", name), "gr_bad_setting")
  }
  repo <- ag_toy_repo(list("R/a.R" = "f <- function(x) x + 1\n",
                           "tests/testthat/helper-load.R" = ag_toy_helper(),
                           "tests/testthat/test-a.R" =
                             "test_that('f adds one', expect_equal(f(1), 2))\n"))
  hr_check_module(entry$fn, function() {
    sb <- ag_sandbox(repo)
    on.exit(sb$dispose(), add = TRUE)
    ctx <- list(sandbox = sb, root = sb$root, tools = list(entry$tool), timeout = 120, spill_dir = NULL,
                test_argv = ag_toy_test_argv(sb))
    if (is.function(entry$check_ctx)) ctx <- utils::modifyList(ctx, entry$check_ctx(sb))
    call <- list(id = "check", name = name,
                 arguments = as.character(jsonlite::toJSON(example, auto_unbox = TRUE)))
    ag_tool_run(call, ctx)
  }, rules = tool_rules(), kind = "tool", name = name)
}

#' The helper file of a toy repository's tests: it sources every file under
#' R/, so the tests see the code without the repository being a package.
#' @noRd
ag_toy_helper <- function() {
  "for (f in list.files('../../R', pattern = '[.][Rr]$', full.names = TRUE)) source(f)\n"
}

#' The test command of a toy repository, for the sandbox `sb`: Rscript runs
#' testthat on tests/testthat. In a sandbox that isolates, its image's
#' Rscript; otherwise this machine's.
#' @noRd
ag_toy_test_argv <- function(sb = NULL) {
  c(ag_rscript(sb), "-e", "testthat::test_dir('tests/testthat', reporter = 'check')")
}

#' Rscript for the sandbox `sb`: in a sandbox that isolates, its image's;
#' otherwise this machine's.
#' @noRd
ag_rscript <- function(sb = NULL) {
  if (isTRUE(sb$isolates)) "Rscript" else file.path(R.home("bin"), "Rscript")
}

#' The command that runs only the test files matching `filter`. In an R
#' package the package is installed into a temporary library first, so the
#' tests see the changed code as the task's own test command would; in a
#' folder of scripts the tests run as they are. The filter reaches R through
#' deparse(), never through a shell.
#' @noRd
ag_filtered_test_argv <- function(sb, filter) {
  rscript <- ag_rscript(sb)
  f <- paste(deparse(filter), collapse = "")
  if (!file.exists(file.path(sb$root, "DESCRIPTION"))) {
    return(c(rscript, "-e", sprintf("testthat::test_dir('tests/testthat', filter = %s, reporter = 'check')", f)))
  }
  code <- paste0(
    "lib <- file.path(tempdir(), 'ag-lib'); dir.create(lib, showWarnings = FALSE); ",
    # The library goes in a variable: in the command, a & in its path or a letter
    # that is not ASCII would break it.
    "libs <- Sys.getenv('R_LIBS', NA); ",
    "Sys.setenv(R_LIBS = paste(c(lib, .libPaths()), collapse = .Platform$path.sep)); ",
    "out <- suppressWarnings(system2(file.path(R.home('bin'), 'R'), c('CMD', 'INSTALL', ", # checked: no path
    "'--no-test-load', '--no-docs', '--no-html', '--no-help', '--no-byte-compile', '.'), ",
    "stdout = TRUE, stderr = TRUE)); ",
    "if (is.na(libs)) Sys.unsetenv('R_LIBS') else Sys.setenv(R_LIBS = libs); ",
    "if (!is.null(attr(out, 'status'))) { writeLines(utils::tail(out, 30)); ",
    "writeLines('[ FAIL 1 | WARN 0 | SKIP 0 | PASS 0 ]'); quit(status = 1) }; ",
    ".libPaths(c(lib, .libPaths())); ",
    "testthat::test_dir('tests/testthat', filter = ", f, ", ",
    "package = read.dcf('DESCRIPTION')[1, 'Package'], load_package = 'installed', ",
    "reporter = 'check')")
  c(rscript, "-e", code)
}

#' Register the built-in tools, run by .onLoad().
#' @noRd
register_builtin_tools <- function() {
  obj <- function(props, required = names(props)) {
    list(type = "object", properties = props, required = as.list(required))
  }
  str <- function(d) list(type = "string", description = d)
  int <- function(d) list(type = "integer", description = d)
  register_agent_tool("bash", tool_bash, mutates = TRUE,
    description = "Runs a shell command in the workspace.",
    tool = hr_tool("bash", paste("Run a shell command in the repository's root and get its",
                                 "exit code and output. Commands have no network access."),
                   obj(list(command = str("The command, run with sh -c.")))),
    example = list(command = "ls"))
  register_agent_tool("search", tool_search,
    description = "Searches the workspace's text files.",
    tool = hr_tool("search", paste("Search the repository's text files for a string, or a regular",
                                   "expression. Files over 1 MB and binary files are not searched."),
                   obj(list(pattern = str("The text to find."),
                            path = str("A file or folder to search in; the whole repository by default."),
                            regex = list(type = "boolean",
                                         description = "Read pattern as a Perl regular expression.")),
                       required = "pattern")),
    example = list(pattern = "function"))
  register_agent_tool("view", tool_view,
    description = "Shows a file's lines, or a folder's entries.",
    tool = hr_tool("view", "Show a file with line numbers, or list a folder.",
                   obj(list(path = str("The file or folder, relative to the root."),
                            start = int("The first line to show."),
                            end = int("The last line to show.")), required = "path")),
    example = list(path = "R/a.R"))
  register_agent_tool("edit", tool_edit, mutates = TRUE,
    description = "Replaces one exact string in a file.",
    tool = hr_tool("edit", paste("Replace text in a file. `old_text` must occur exactly once;",
                                 "copy it from view, spaces included."),
                   obj(list(path = str("The file, relative to the root."),
                            old_text = str("The exact text to replace."),
                            new_text = str("The text to put in its place.")))),
    example = list(path = "R/a.R", old_text = "x + 1", new_text = "x + 1L"))
  register_agent_tool("create", tool_create, mutates = TRUE,
    description = "Writes a new file.",
    tool = hr_tool("create", "Create a new file. An existing file is not replaced; use edit.",
                   obj(list(path = str("The new file, relative to the root."),
                            content = str("The whole content of the file.")))),
    example = list(path = "R/b.R", content = "g <- function() 1\n"))
  register_agent_tool("set_parameter", tool_set_parameter,
    description = "Changes a setting the model may set, within the bounds a person gave.",
    tool = ag_set_parameter_tool(list(context.trigger_fraction = c(0.5, 0.9))),
    example = list(setting = "context.trigger_fraction", value = 0.8,
                   reason = "The task reads many files."),
    check_ctx = function(sb) {
      list(model_bounds = list(context.trigger_fraction = c(0.5, 0.9)),
           live = new.env(parent = emptyenv()), trace = hr_trace())
    })
  kt <- ag_knowledge_tools()
  register_agent_tool("read_knowledge", tool_read_knowledge,
    description = "Reads a file of the reference material a person provided, read-only.",
    tool = kt[[2]], example = list(path = "notes/style.md"),
    check_ctx = ag_knowledge_check_ctx)
  register_agent_tool("search_knowledge", tool_search_knowledge,
    description = "Searches the reference material a person provided, read-only.",
    tool = kt[[1]], example = list(pattern = "vapply"),
    check_ctx = ag_knowledge_check_ctx)
  register_agent_tool("run_tests", tool_run_tests,
    description = "Runs the task's tests.",
    tool = hr_tool("run_tests", "Run the repository's tests and see which fail and why."),
    example = structure(list(), names = character(0)))
  invisible(NULL)
}
