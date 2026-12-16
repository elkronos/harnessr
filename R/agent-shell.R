# A small reader for the shell commands an agent runs, used by the policy to
# tell which paths a command writes. It is not a shell: it reads words,
# quotes, operators, redirections and here-documents well enough to judge
# writes, and anything it cannot resolve (a variable, a command
# substitution) is judged on the safe side by ag_shell_writes_protected().
#
# The calibration study denied 60 commands under the earlier rule, which
# looked for a writing verb anywhere beside a protected name. Nearly all
# were false: `2>/dev/null` beside `tests/`, or a here-document written to
# /tmp whose text mentioned the tests. These functions judge the target of
# each write instead.

#' The close of a `(` in shell text, read with its quotes
#'
#' Parentheses inside `'...'`, `"..."`, backticks and a `#` comment are
#' text and are not counted, a backslash hides the next character, and a
#' `$(` inside a double-quoted span is a substitution of its own with its
#' own quotes. The body of a here-document opened in the span is text too:
#' it is skipped to its delimiter line, so an apostrophe or a parenthesis in
#' it opens nothing (`"$(cat <<'EOF' ... EOF)"`, the usual way to write a
#' commit message of several lines). A here-document whose delimiter line
#' never comes leaves the span unclosed, and so does a delimiter written
#' with a `$` or a backtick, which shells read differently.
#'
#' Shells do not agree on a here-document inside a substitution, so there
#' are three readings, chosen by `docs`. `"close"`, the usual one: the body
#' is text, and a line that is the delimiter followed by `)` ends both the
#' body and the span (`EOF)`, which bash 3 accepts). `"strict"`: the body is
#' text and only the delimiter alone on a line ends it (zsh, dash, bash 4
#' and later). `"none"`: the body is read like any other text, so a `)` in
#' it closes the span and a quote in it opens a string (bash 3, the `sh` and
#' `bash` of macOS). ag_shell_doc_readings() says which of the other two
#' give a different close, and the callers then read the line again in
#' that way and judge every reading. In a here-document whose delimiter
#' is not quoted, a line that becomes the delimiter once joined with the
#' next one (it ends in a backslash) ends the body in some shells only, so
#' the span is given as unclosed (see ag_shell_doc_joined()). In `$'...'`
#' a backslash hides the next character, a quote included; a shell without
#' that form reads a plain quote there, and the callers judge that reading
#' too (see ag_shell_plain_quote()). `$$` is the process id, so the quote
#' after it is a plain one. Inside `$((...))` a `<<` is a shift, not a
#' here-document, at any depth of plain parentheses; a `$(` in there is a
#' command substitution again, with here-documents of its own.
#' @param ch The text, one character per element.
#' @param i The index of the opening `(`.
#' @param arith Whether the `(` stands inside an arithmetic expansion. The
#'   `(` right after `$(` is found to be one here.
#' @param docs How a here-document in the span is read: `"close"`,
#'   `"strict"` or `"none"`.
#' @param level How many brace expansion (dollar, brace) the span stands inside, for the bound in
#'   ag_shell_close_brace().
#' @param nest How many quotes, parentheses and expansions the span stands
#'   inside. Past `ag_shell_max_nest` the span is not read.
#' @return The index of the matching `)`, or `NA` when the text ends first
#'   or the span is nested too deep to read.
#' @noRd
ag_shell_close_paren <- function(ch, i, arith = FALSE, docs = "close", level = 0L,
                                 nest = 0L) {
  n <- length(ch)
  if (nest > ag_shell_max_nest) return(NA_integer_)
  j <- i + 1L
  open_docs <- list()   # here-documents opened in this span, waiting for a new line
  arith <- arith || (i >= 3L && ch[i - 1L] == "(" && ch[i - 2L] == "$")
  ends_delim <- c(" ", "\t", "\n", ")", ";", "|", "&", "<", ">")
  esc <- 0L        # the character a backslash hid last
  word <- ""       # the bare word being read ("\001" once it holds more)
  at_cmd <- TRUE   # whether the next word starts a command
  cases <- 0L      # `case` words with no `esac` yet
  end_word <- function() {
    if (!nzchar(word)) return(invisible())
    if (at_cmd && word == "case") cases <<- cases + 1L
    else if (at_cmd && word == "esac" && cases > 0L) cases <<- cases - 1L
    at_cmd <<- word %in% c("then", "do", "else", "elif", "if", "while", "until", "{", "!", "time")
    word <<- ""
  }
  while (j <= n) {
    c1 <- ch[j]
    if (!c1 %in% c(" ", "\t", "\n", ";", "&", "|", ")", "#") && !(c1 >= "a" && c1 <= "z" && nchar(c1) == 1L) &&
        !c1 %in% c("{", "!")) word <- "\001"
    if (c1 == "\\") {
      esc <- j + 1L
      j <- j + 2L
    } else if (c1 == "\n" && length(open_docs)) {
      end_word(); at_cmd <- TRUE
      # The body of a here-document is text: skip each to its delimiter
      # line. `j` is left on the last character read.
      for (h in open_docs) {
        repeat {
          if (j >= n) return(NA_integer_)
          e <- j + 1L
          while (e <= n && ch[e] != "\n") e <- e + 1L
          line <- if (e > j + 1L) paste(ch[(j + 1L):(e - 1L)], collapse = "") else ""
          if (h$strip) line <- sub("^\t+", "", line)
          if (identical(line, h$delim)) {
            j <- min(e, n)
            break
          }
          if (docs == "close" && nzchar(h$delim) && startsWith(line, paste0(h$delim, ")"))) {
            # `EOF)`: the delimiter, then the close of the span.
            j <- e - nchar(line) + nchar(h$delim) - 1L
            break
          }
          # A line that becomes the delimiter once joined with the next one
          # ends the body in some shells only: the close is not known.
          if (!h$quoted && !is.na(ag_shell_doc_joined(ch, j + 1L, h$delim, h$strip))) {
            return(NA_integer_)
          }
          if (e > n) return(NA_integer_)
          j <- e
        }
      }
      open_docs <- list()
      j <- j + 1L
    } else if (c1 == "<" && !arith && docs != "none" && j < n && ch[j + 1L] == "<" &&
               ch[j - 1L] != "<" && !(j + 2L <= n && ch[j + 2L] == "<")) {
      # A here-document opens: note its delimiter, read after the new line.
      k <- j + 2L
      strip <- k <= n && ch[k] == "-"
      if (strip) k <- k + 1L
      while (k <= n && ch[k] %in% c(" ", "\t")) k <- k + 1L
      e <- k
      while (e <= n && !ch[e] %in% ends_delim) e <- e + 1L
      if (e > k) {
        raw <- ch[k:(e - 1L)]
        # Shells read a `$` or a backtick in a delimiter differently.
        if (any(raw %in% c("$", "`"))) return(NA_integer_)
        delim <- gsub("[\"'\\\\]", "", paste(raw, collapse = ""))
        open_docs[[length(open_docs) + 1L]] <- list(delim = delim, strip = strip,
                                                    quoted = any(raw %in% c("\"", "'", "\\")))
      }
      j <- j + 2L
    } else if (c1 == "$" && j < n && ch[j + 1L] == "$") {
      # `$$`, the process id: a quote after it is a plain quote.
      j <- j + 2L
    } else if (c1 == "$" && j < n && ch[j + 1L] == "{") {
      # `${...}`: a `#` or a `)` inside is text.
      j <- ag_shell_close_brace(ch, j + 1L, docs = docs, level = level, nest = nest + 1L)
      if (is.na(j)) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "$" && j < n && ch[j + 1L] == "'") {
      # ANSI-C quoting: `\'` does not end the string.
      j <- j + 2L
      while (j <= n && ch[j] != "'") j <- j + (if (ch[j] == "\\") 2L else 1L)
      if (j > n) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "'" || c1 == "`") {
      j <- j + 1L
      while (j <= n && ch[j] != c1) j <- j + 1L
      if (j > n) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "\"") {
      j <- ag_shell_close_dquote(ch, j, docs, level, nest + 1L)
      if (is.na(j)) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "(") {
      # A `$(` inside arithmetic is a command substitution again.
      j <- ag_shell_close_paren(ch, j, arith && ch[j - 1L] != "$", docs, level, nest + 1L)
      if (is.na(j)) return(NA_integer_)
      j <- j + 1L
      # After the `(x)` of a case pattern a command starts.
      word <- ""; at_cmd <- TRUE
    } else if (c1 == ")") {
      end_word()
      # Inside a `case` with no `esac` yet the `)` ends a pattern (bash 3
      # stops with a syntax error there and runs nothing).
      if (cases == 0L || arith) return(j)
      at_cmd <- TRUE
      j <- j + 1L
    } else if (c1 == "#" && j - 1L != esc &&
               ch[j - 1L] %in% c(" ", "\t", "\n", ";", "(", "&", "|")) {
      # A comment runs to the end of its line; a quote in it opens nothing.
      while (j <= n && ch[j] != "\n") j <- j + 1L
    } else {
      if (c1 %in% c(" ", "\t", "\n", ";", "&", "|")) {
        end_word()
        if (!c1 %in% c(" ", "\t")) at_cmd <- TRUE
      } else if (word != "\001") {
        word <- paste0(word, c1)
      }
      j <- j + 1L
    }
  }
  NA_integer_
}

#' The close of a double quote at `i`, or `NA` when the text ends first
#' (`docs`, `level` and `nest` as in ag_shell_close_paren())
#' @noRd
ag_shell_close_dquote <- function(ch, i, docs = "close", level = 0L, nest = 0L) {
  n <- length(ch)
  if (nest > ag_shell_max_nest) return(NA_integer_)
  j <- i + 1L
  while (j <= n) {
    c1 <- ch[j]
    if (c1 == "\\") {
      j <- j + 2L
    } else if (c1 == "\"") {
      return(j)
    } else if (c1 == "`") {
      j <- j + 1L
      while (j <= n && ch[j] != "`") j <- j + 1L
      if (j > n) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "$" && j < n && ch[j + 1L] == "(") {
      j <- ag_shell_close_paren(ch, j + 1L, docs = docs, level = level, nest = nest + 1L)
      if (is.na(j)) return(NA_integer_)
      j <- j + 1L
    } else if (c1 == "$" && j < n && ch[j + 1L] == "{") {
      # A `"` inside `${...}` is a quote of its own, not the end of this one.
      j <- ag_shell_close_brace(ch, j + 1L, dq = TRUE, docs = docs, level = level,
                                nest = nest + 1L)
      if (is.na(j)) return(NA_integer_)
      j <- j + 1L
    } else {
      j <- j + 1L
    }
  }
  NA_integer_
}

#' The close of a `${` in shell text, read with its quotes
#'
#' A `}` inside `"..."`, `$(...)`, backticks or a nested `${...}` does not
#' close the expansion, and a backslash hides the next character. Shells
#' disagree on two points: whether a plain `{` inside must be closed first
#' (zsh counts them, sh and bash do not), and whether a `'` inside an
#' expansion that stands in double quotes opens a quoted string. Each
#' reading is tried, and one that finds no close is left out (that shell
#' stops with a syntax error). A third point is tried when a `<` stands in
#' the expansion: bash 3 does not wait for a `$(` inside to close, it ends
#' the expansion at the first `}` outside quotes, a `}` in the body of a
#' here-document included. When the readings give different ends and the
#' text between them could start or end anything (a quote, a comment, an
#' operator, a new line), the end is not known and `NA` comes back, which
#' the callers treat as an expansion with no close.
#'
#' Each reading reads a nested `${` in every way again, so the work grows
#' fourfold with each level. More than five levels are not read: `NA`
#' comes back, and the line is asked about.
#' @param ch The text, one character per element.
#' @param i The index of the opening brace.
#' @param dq Whether the expansion stands inside double quotes.
#' @param first Whether to give the first of the ends when the readings
#'   disagree, marked with the attribute `unsure`, in place of `NA`.
#' @param docs As in ag_shell_close_paren().
#' @param level How many brace expansion (dollar, brace) this one stands inside.
#' @param nest As in ag_shell_close_paren().
#' @return The index of the matching `}`, or `NA` when the text ends first,
#'   the readings disagree or the nesting is too deep.
#' @noRd
ag_shell_close_brace <- function(ch, i, dq = FALSE, first = FALSE, docs = "close", level = 0L,
                                 nest = 0L) {
  n <- length(ch)
  if (level > 4L || nest > ag_shell_max_nest || ag_shell_scan$left < 0) return(NA_integer_)
  one <- function(count, squote, nest = TRUE) {
    j <- i + 1L
    depth <- 0L
    on.exit(ag_shell_scan$left <- ag_shell_scan$left - (if (is.na(j)) n - i else min(j, n) - i))
    while (j <= n) {
      c1 <- ch[j]
      nx <- if (j < n) ch[j + 1L] else ""
      if (c1 == "\\") {
        j <- j + 2L
      } else if (c1 == "}") {
        if (depth == 0L) return(j)
        depth <- depth - 1L
        j <- j + 1L
      } else if (c1 == "{" && count) {
        depth <- depth + 1L
        j <- j + 1L
      } else if (c1 == "\"") {
        j <- ag_shell_close_dquote(ch, j, docs, level + 1L, nest + 1L)
        if (is.na(j)) return(NA_integer_)
        j <- j + 1L
      } else if (c1 == "$" && nx == "$") {
        j <- j + 2L
      } else if (c1 == "$" && nx == "'" && squote) {
        j <- j + 2L
        while (j <= n && ch[j] != "'") j <- j + (if (ch[j] == "\\") 2L else 1L)
        if (j > n) return(NA_integer_)
        j <- j + 1L
      } else if ((c1 == "'" && squote) || c1 == "`") {
        j <- j + 1L
        while (j <= n && ch[j] != c1) j <- j + 1L
        if (j > n) return(NA_integer_)
        j <- j + 1L
      } else if (c1 == "$" && nx == "{") {
        j <- ag_shell_close_brace(ch, j + 1L, dq, docs = docs, level = level + 1L,
                                  nest = nest + 1L)
        if (is.na(j)) return(NA_integer_)
        j <- j + 1L
      } else if (c1 == "$" && nx == "(" && nest) {
        j <- ag_shell_close_paren(ch, j + 1L, docs = docs, level = level + 1L,
                                  nest = nest + 1L)
        if (is.na(j)) return(NA_integer_)
        j <- j + 1L
      } else {
        j <- j + 1L
      }
    }
    NA_integer_
  }
  ends <- c(one(FALSE, !dq), one(TRUE, !dq), if (dq) c(one(FALSE, TRUE), one(TRUE, TRUE)))
  # bash 3 does not wait for a `$(` inside: it ends at the first `}` outside
  # quotes, which matters when the `$(` holds a here-document.
  far <- suppressWarnings(max(ends, na.rm = TRUE))
  if (is.finite(far) && any(ch[i:far] == "<")) {
    ends <- c(ends, one(FALSE, !dq, nest = FALSE), if (dq) one(FALSE, TRUE, nest = FALSE))
  }
  # A reading with no close is a shell that stops with a syntax error and
  # runs nothing from here on: the other readings decide.
  ends <- ends[!is.na(ends)]
  if (!length(ends) || ag_shell_scan$left < 0) return(NA_integer_)
  lo <- min(ends)
  hi <- max(ends)
  if (lo == hi) return(hi)
  # Between the two ends: plain text reads the same either way.
  between <- paste(ch[(lo + 1L):hi], collapse = "")
  if (grepl("[\"'`$\\\\#<>()|&;\n]", between)) {
    return(if (first) structure(lo, unsure = TRUE) else NA_integer_)
  }
  hi
}

# Quotes, parentheses and expansions nested deeper than this are not read:
# the span is given as one with no close, so the line is asked about.
ag_shell_max_nest <- 200L
ag_shell_scan <- new.env(parent = emptyenv())
ag_shell_scan$left <- Inf

#' Whether a here-document line becomes the delimiter once joined with the
#' lines after it
#'
#' In a here-document whose delimiter is not quoted, sh, bash and zsh take
#' a backslash at the end of a line with the new line after it away before
#' they compare the line with the delimiter; dash compares each line as it
#' stands.
#' @param ch The text, one character per element.
#' @param i The index of the first character of the line.
#' @param delim The delimiter.
#' @param strip Whether leading tabs are dropped (`<<-`).
#' @return The index of the new line that ends the joined line (one past
#'   the text when it ends first) when the line ends in a backslash and the
#'   joined line is the delimiter, else `NA`. A run of more than twenty
#'   joined lines is not read and counts as the delimiter.
#' @noRd
ag_shell_doc_joined <- function(ch, i, delim, strip) {
  n <- length(ch)
  out <- character(0)
  joins <- 0L
  repeat {
    e <- i
    while (e <= n && ch[e] != "\n") e <- e + 1L
    line <- if (e > i) ch[i:(e - 1L)] else character(0)
    if (strip) line <- line[cumsum(line != "\t") > 0L]
    k <- length(line)
    while (k >= 1L && line[k] == "\\") k <- k - 1L
    if ((length(line) - k) %% 2L == 1L && e <= n) {
      out <- c(out, line[-length(line)])
      joins <- joins + 1L
      if (joins > 20L) return(e)
      if (length(out) > nchar(delim)) return(NA_integer_)
      i <- e + 1L
      next
    }
    out <- c(out, line)
    break
  }
  if (joins > 0L && identical(paste(out, collapse = ""), delim)) e else NA_integer_
}

#' The work a line's readings may still use
#'
#' A line is read once for each way shells may take it (a `<<` as a shift
#' or a here-document, the three readings of a here-document inside a
#' substitution, `$'` with and without ANSI-C quoting), and each nested
#' command is read the same way, so the readings multiply. The first call
#' sets an allowance in proportion to the length of the line; every reading
#' takes its length from it, and a reading that finds none left is not
#' made (the callers then ask about the line).
#' @param work The allowance, an environment with `left`, or NULL at the
#'   first call.
#' @param cmd The text about to be read.
#' @return The allowance, with the length of `cmd` taken off.
#' @noRd
ag_shell_work <- function(work, cmd) {
  size <- if (is.character(cmd) && length(cmd) == 1L && !is.na(cmd)) nchar(cmd) else 0L
  if (is.null(work)) {
    work <- new.env(parent = emptyenv())
    work$left <- 16 * size + 20000
    ag_shell_scan$left <- 40 * size + 20000
  }
  work$left <- work$left - size - 20
  work
}

#' A command line as a shell without `$'...'` reads it
#'
#' dash has no ANSI-C quoting: it reads `$'` as a `$` and then a plain
#' single quote, so a `\'` inside ends the string there. The bash tool runs
#' `sh -c`, and `sh` is dash on some systems, so a line that holds `$'` is
#' judged in both readings. The plain reading is made by putting a
#' backslash before the `$`.
#' @param cmd A command line.
#' @return The line with each `$'` that is not behind a backslash written
#'   `\$'`, or `NA` when it holds none.
#' @noRd
ag_shell_plain_quote <- function(cmd) {
  if (!is.character(cmd) || length(cmd) != 1L || is.na(cmd) ||
      !grepl("$'", cmd, fixed = TRUE)) return(NA_character_)
  out <- gsub("(?<!\\\\)((?:\\\\\\\\)*)\\$'", "\\1\\\\$'", cmd, perl = TRUE)
  if (identical(out, cmd)) NA_character_ else out
}

#' The command substitutions in shell text: the text inside each `$(...)`
#' and each pair of backticks
#'
#' The inside of an arithmetic expansion, `$((...))`, comes back with both
#' its parentheses, so that a reader takes it for arithmetic.
#' @param x Text the shell expands.
#' @param docs As in ag_shell_close_paren().
#' @return A list: `inner`, the texts; `unclosed`, whether a `$(` had no
#'   close (the rest of the text is then given as its inside); and `alt`,
#'   the other here-document readings that close a `$(` somewhere else.
#' @noRd
ag_shell_substitutions <- function(x, docs = "close") {
  x <- x[grepl("$(", x, fixed = TRUE) | grepl("`", x, fixed = TRUE)]
  inner <- character(0)
  unclosed <- FALSE
  alt <- character(0)
  for (s in x) {
    ch <- strsplit(s, "", fixed = TRUE)[[1]]
    i <- 1L
    while (i < length(ch)) {
      if (ch[i] == "$" && ch[i + 1L] == "(") {
        # Read with its quotes, as the parser does. With no close, the
        # rest is read as the command and the line is marked.
        j <- ag_shell_close_paren(ch, i + 1L, docs = docs)
        if (docs == "close") {
          alt <- union(alt, ag_shell_doc_readings(j, function(m) {
            ag_shell_close_paren(ch, i + 1L, docs = m)
          }))
        }
        if (is.na(j)) {
          unclosed <- TRUE
          j <- length(ch) + 1L
        }
        if (j > i + 2L) {
          one <- paste(ch[(i + 2L):(j - 1L)], collapse = "")
          if (ch[i + 2L] == "(") one <- paste0("(", one, ")")
          inner <- c(inner, one)
        }
        i <- j
      }
      i <- i + 1L
    }
    ticks <- regmatches(s, gregexpr("`[^`]*`", s))[[1]]
    inner <- c(inner, gsub("^`|`$", "", ticks))
  }
  list(inner = inner[nzchar(inner)], unclosed = unclosed, alt = alt)
}

#' The other readings of a here-document that close a span somewhere else
#' @param j The close found by the usual reading, or `NA`.
#' @param close A function of the reading (`"strict"` or `"none"`) that
#'   gives its close.
#' @return The readings that find a close and find it elsewhere.
#' @noRd
ag_shell_doc_readings <- function(j, close) {
  out <- character(0)
  for (m in c("strict", "none")) {
    e <- close(m)
    if (!is.na(e) && !identical(as.integer(e), as.integer(j))) out <- c(out, m)
  }
  out
}

#' Whether a parsed command takes its standard input from a process
#' substitution, `cmd < <(...)`
#' @param cm One entry of `ag_shell_parse()$cmds`.
#' @noRd
ag_shell_reads_process <- function(cm) {
  dyn <- cm$redir_dyn %ag||% logical(0)
  any(vapply(seq_along(cm$redirs), function(k) {
    cm$redirs[[k]][1] == "<" && cm$redirs[[k]][2] == "<" && isTRUE(dyn[k])
  }, logical(1)))
}

#' The command a `trap` sets to run, from its arguments
#' @param args The words after `trap`.
#' @return The command text, or `""` when the call sets none.
#' @noRd
ag_shell_trap <- function(args) {
  if (length(args) && args[1] == "--") args <- args[-1]
  if (length(args) < 2L || args[1] %in% c("-", "", "-l", "-p")) return("")
  args[1]
}

#' The command string of an `env -S` option, when a word is one
#'
#' `-S` may close a bundle of env's flags (`-iS 'cmd'`) or carry the string
#' attached (`-S'cmd'`, `-iS'cmd'`, `--split-string=cmd`).
#' @param w Words, the option first.
#' @return A list: `text`, the string env runs as a command, or `NA` when
#'   the first word is not this option; and `separate`, whether the string
#'   was the next word.
#' @noRd
ag_shell_env_split <- function(w) {
  a <- w[1]
  if (a == "--split-string" || grepl("^-[0iv]*S$", a)) {
    return(list(text = if (length(w) > 1L) w[2] else "", separate = TRUE))
  }
  if (startsWith(a, "--split-string=")) {
    return(list(text = sub("^[^=]*=", "", a), separate = FALSE))
  }
  if (grepl("^-[0iv]*S.", a)) {
    return(list(text = sub("^-[0iv]*S", "", a), separate = FALSE))
  }
  list(text = NA_character_, separate = FALSE)
}

#' Read a shell command into simple commands
#'
#' Inside an arithmetic command (`((...))`, the head of `for ((...))`), an
#' old-style `$[...]` and an array subscript (`name[...]`), a `<<` is a
#' shift in bash and zsh and opens a here-document in a shell without those
#' forms. With `shift = TRUE` it is read as a shift and the result says so
#' in `ambiguous`; a caller then reads the line a second time with
#' `shift = FALSE` and judges both readings.
#' @param cmd A command line, as given to the `bash` tool.
#' @param shift Whether a `<<` inside arithmetic is a shift.
#' @param docs How a here-document inside a substitution is read, as in
#'   ag_shell_close_paren().
#' @return A list: `cmds`, one entry per simple command, each a list of
#'   `words`, `dyn` (whether each word holds an unresolved `$` or backtick,
#'   or a `$'...'` string with a character given by its code),
#'   `redirs` (a list of `c(op, target)`), `redir_dyn` (whether each
#'   redirection target holds an unresolved `$` or backtick), `here`
#'   (here-document and here-string text fed to the command), `here_dyn`
#'   (whether the shell expands each of those: a here-string with an
#'   unresolved `$` or backtick, or a here-document whose delimiter was not
#'   quoted), `pipe` (commands joined by `|` share a number) and `after_pipe`
#'   (whether the operator before the command was `|`, or the command
#'   stands in a `(...)`, `{ ...; }`, `if`, `while`, `until`, `for`, `case`
#'   or `select` group, or a `>(...)`, that a pipe feeds); `dynamic`,
#'   whether anything outside single quotes is left for the shell to expand;
#'   `unclosed`, whether a `$(`, `${` or backtick ran to the end of the text
#'   without its close (or a `${` whose close shells do not agree on, a
#'   here-document delimiter that holds a new line, a here-document line
#'   that only some shells join with the next one into the delimiter, or
#'   more than fifty looks ahead for arithmetic that found none), so the words
#'   after it could not be told apart; `ambiguous`, whether a `<<` was read as a
#'   shift; `alt_docs`, the other here-document readings that close a
#'   substitution somewhere else; and `text`, the command without its here-document bodies.
#' @noRd
ag_shell_parse <- function(cmd, shift = TRUE, docs = "close") {
  cmd <- if (is.character(cmd) && length(cmd) == 1L && !is.na(cmd)) cmd else ""
  ch <- strsplit(cmd, "", fixed = TRUE)[[1]]
  n <- length(ch)
  cmds <- list()
  new_cmd <- function() list(words = character(0), dyn = logical(0), redirs = list(),
                             redir_dyn = logical(0), here = character(0),
                             here_dyn = logical(0), pipe = 0L, after_pipe = FALSE)
  cur <- new_cmd()
  word <- character(0)
  in_word <- FALSE
  wdyn <- FALSE
  wquoted <- FALSE       # the word held a quote or a backslash
  pending <- NULL        # an operator waiting for its target word
  heres <- list()        # here-documents waiting for the next new line
  pipe_id <- 1L
  dynamic <- FALSE
  unclosed <- FALSE      # a substitution ran to the end without its close
  ambiguous <- FALSE     # a `<<` was read as a shift
  alt_docs <- character(0)  # other here-document readings that differ
  arith_to <- 0L         # the end of the arithmetic text being read, if any
  arith_looks <- 0L      # looks ahead for the close of arithmetic that found none
  op_pipe <- FALSE       # the operator before the command being read was `|`
  grp_kind <- character(0)  # open groups: "(" or the keyword that opened one
  grp_fed <- logical(0)     # whether a pipe feeds each open group
  openers <- c("{", "if", "while", "until", "for", "case", "select")
  closers <- c("}", "fi", "done", "esac")
  skip <- logical(n)     # characters inside here-document bodies

  finish_word <- function() {
    if (!in_word) return(invisible())
    w <- paste(word, collapse = "")
    if (!is.null(pending)) {
      if (pending == "<<" || pending == "<<-") {
        # The shell expands a here-document unless its delimiter was quoted.
        # Shells do not agree on a delimiter that holds a new line.
        if (grepl("\n", w, fixed = TRUE)) unclosed <<- TRUE
        heres[[length(heres) + 1L]] <<- list(delim = w, strip = pending == "<<-",
                                             cmd = length(cmds) + 1L, quoted = wquoted)
      } else if (pending == "<<<") {
        cur$here <<- c(cur$here, w)
        cur$here_dyn <<- c(cur$here_dyn, wdyn)
      } else {
        cur$redirs[[length(cur$redirs) + 1L]] <<- c(pending, w)
        cur$redir_dyn <<- c(cur$redir_dyn, wdyn)
      }
      pending <<- NULL
    } else {
      cur$words <<- c(cur$words, w)
      cur$dyn <<- c(cur$dyn, wdyn)
    }
    word <<- character(0)
    in_word <<- FALSE
    wdyn <<- FALSE
    wquoted <<- FALSE
  }
  # `piped` says the operator that ends this command is `|`.
  finish_cmd <- function(next_pipe = TRUE, piped = FALSE) {
    finish_word()
    pending <<- NULL
    if (length(cur$words) || length(cur$redirs) || length(cur$here)) {
      cur$pipe <<- pipe_id
      cur$after_pipe <<- op_pipe || any(grp_fed)
      first <- if (length(cur$words) && !cur$dyn[1]) cur$words[1] else ""
      if (first %in% openers) {
        grp_kind <<- c(grp_kind, first)
        grp_fed <<- c(grp_fed, cur$after_pipe)
      } else if (first %in% closers && length(grp_kind) &&
                 grp_kind[length(grp_kind)] != "(") {
        grp_kind <<- grp_kind[-length(grp_kind)]
        grp_fed <<- grp_fed[-length(grp_fed)]
      }
      cmds[[length(cmds) + 1L]] <<- cur
    }
    cur <<- new_cmd()
    op_pipe <<- piped
    if (next_pipe) pipe_id <<- pipe_id + 1L
  }
  # A `(` opens a group; `fed` says a pipe feeds it. A `)` closes the
  # nearest one (the `)` of a case pattern has none to close).
  open_paren <- function(fed) {
    grp_kind <<- c(grp_kind, "(")
    grp_fed <<- c(grp_fed, fed || any(grp_fed))
  }
  close_paren <- function() {
    # Inside a `case` the `)` ends a pattern: it closes no group.
    if (length(grp_kind) && grp_kind[length(grp_kind)] == "case") return(invisible())
    at <- which(grp_kind == "(")
    if (!length(at)) return(invisible())
    keep <- seq_len(at[length(at)] - 1L)
    grp_kind <<- grp_kind[keep]
    grp_fed <<- grp_fed[keep]
  }
  add <- function(x) {
    word <<- c(word, x)
    in_word <<- TRUE
  }
  # From a `$(`, `${` or `$((` at i, the index of the matching close.
  # Parentheses are read with their quotes (see ag_shell_close_paren()). A
  # span with no close runs to the end and is recorded in `unclosed`.
  # `dq` says the `${` stands inside double quotes.
  # Where shells disagree on the close of a `${`, the first reading is
  # taken, so the text after it is read, and the line is marked as well.
  balanced <- function(i, open, close, dq = FALSE) {
    find <- function(m) {
      if (open == "(") ag_shell_close_paren(ch, i, docs = m)
      else ag_shell_close_brace(ch, i, dq, first = TRUE, docs = m)
    }
    j <- find(docs)
    if (docs == "close") alt_docs <<- union(alt_docs, ag_shell_doc_readings(j, find))
    if (is.na(j)) {
      unclosed <<- TRUE
      return(n)
    }
    if (isTRUE(attr(j, "unsure"))) unclosed <<- TRUE
    as.integer(j)
  }
  # From a `[` at i, the index of the matching `]`, or NA.
  bracket_end <- function(i) {
    depth <- 0L
    j <- i
    while (j <= n) {
      if (ch[j] == "[") depth <- depth + 1L
      if (ch[j] == "]") {
        depth <- depth - 1L
        if (depth == 0L) return(j)
      }
      j <- j + 1L
    }
    NA_integer_
  }
  # Text up to `e` is arithmetic in bash and zsh. A look ahead that found
  # no arithmetic (`e` is NA) is counted.
  arith_span <- function(e) {
    if (is.na(e)) arith_looks <<- arith_looks + 1L else arith_to <<- max(arith_to, e)
  }
  # Whether one more look ahead for the close of arithmetic may be made.
  # One that finds none may have read to the end of the text: past fifty
  # of those the line is one that cannot be read.
  may_look <- function(i) {
    if (i < arith_to) return(FALSE)
    if (arith_looks >= 50L) unclosed <<- TRUE
    arith_looks < 50L
  }
  # From a backtick at i, the index of the closing one.
  backtick <- function(i) {
    k <- i + 1L
    while (k <= n && ch[k] != "`") k <- k + 1L
    if (k > n) unclosed <<- TRUE
    k
  }
  read_heres <- function(i) {
    for (h in heres) {
      body <- character(0)
      repeat {
        if (i > n) break
        e <- i
        while (e <= n && ch[e] != "\n") e <- e + 1L
        line <- if (e > i) paste(ch[i:(e - 1L)], collapse = "") else ""
        skip[i:min(e, n)] <<- TRUE
        cmp <- if (h$strip) sub("^\t+", "", line) else line
        if (!identical(cmp, h$delim) && !isTRUE(h$quoted)) {
          # sh, bash and zsh join a line that ends in a backslash with the
          # next one before they look for the delimiter; dash does not. The
          # body is ended at the earlier place and the line is marked.
          je <- ag_shell_doc_joined(ch, i, h$delim, h$strip)
          if (!is.na(je)) {
            unclosed <<- TRUE
            skip[i:min(je, n)] <<- TRUE
            i <- je + 1L
            break
          }
        }
        i <- e + 1L
        if (identical(cmp, h$delim)) break
        body <- c(body, line)
      }
      k <- h$cmd
      if (k <= length(cmds)) {
        cmds[[k]]$here <<- c(cmds[[k]]$here, paste(body, collapse = "\n"))
        cmds[[k]]$here_dyn <<- c(cmds[[k]]$here_dyn, !isTRUE(h$quoted))
      }
    }
    heres <<- list()
    i
  }

  i <- 1L
  while (i <= n) {
    c1 <- ch[i]
    c2 <- if (i < n) ch[i + 1L] else ""
    if (c1 == "\\") {
      if (c2 == "\n") { i <- i + 2L; next }
      wquoted <- TRUE
      add(c2)
      i <- i + 2L
    } else if (c1 == "'") {
      wquoted <- TRUE
      j <- i + 1L
      while (j <= n && ch[j] != "'") j <- j + 1L
      add(if (j > i + 1L) ch[(i + 1L):min(j - 1L, n)] else "")
      i <- j + 1L
    } else if (c1 == "\"") {
      wquoted <- TRUE
      j <- i + 1L
      buf <- character(0)
      while (j <= n && ch[j] != "\"") {
        if (ch[j] == "\\" && j < n && ch[j + 1L] %in% c("\"", "\\", "$", "`")) {
          buf <- c(buf, ch[j + 1L])
          j <- j + 2L
          next
        }
        if (ch[j] %in% c("$", "`")) {
          dynamic <- TRUE
          wdyn <- TRUE
          # A substitution is kept whole, to its own close: a double quote
          # inside `$(...)` does not end the string around it.
          e <- if (ch[j] == "`") backtick(j)
          else if (j < n && ch[j + 1L] == "(") balanced(j + 1L, "(", ")")
          else if (j < n && ch[j + 1L] == "{") balanced(j + 1L, "{", "}", dq = TRUE)
          else j
          buf <- c(buf, ch[j:min(e, n)])
          j <- e + 1L
          next
        }
        buf <- c(buf, ch[j])
        j <- j + 1L
      }
      add(if (length(buf)) buf else "")
      i <- j + 1L
    } else if (c1 == "$" && c2 == "$") {
      # `$$`, the process id: a quote after it is a plain quote.
      dynamic <- TRUE
      wdyn <- TRUE
      add(c("$", "$"))
      i <- i + 2L
    } else if (c1 == "$" && c2 == "'") {
      # ANSI-C quoting, `$'...'`: a backslash hides the next character, a
      # quote included. The plain escapes are read; a character given by
      # its code (`\x63`, `\143`, `\u0063`, `\cA`) is not, and the word is
      # then left as one the shell builds.
      wquoted <- TRUE
      j <- i + 2L
      buf <- character(0)
      plain <- c(n = "\n", t = "\t", r = "\r", "'" = "'", "\"" = "\"", "\\" = "\\",
                 "?" = "?")
      while (j <= n && ch[j] != "'") {
        if (ch[j] == "\\" && j < n) {
          esc <- ch[j + 1L]
          if (esc %in% names(plain)) {
            buf <- c(buf, plain[[esc]])
          } else {
            if (esc %in% c("x", "u", "U", "c", 0:7)) {
              dynamic <- TRUE
              wdyn <- TRUE
            }
            buf <- c(buf, ch[j], esc)
          }
          j <- j + 2L
          next
        }
        buf <- c(buf, ch[j])
        j <- j + 1L
      }
      add(if (length(buf)) buf else "")
      i <- j + 1L
    } else if (c1 == "$" || c1 == "`") {
      dynamic <- TRUE
      wdyn <- TRUE
      j <- if (c1 == "`") backtick(i)
      else if (c2 == "(") balanced(i + 1L, "(", ")")
      else if (c2 == "{") balanced(i + 1L, "{", "}")
      else i
      # `$[...]` is arithmetic in bash and zsh.
      if (c1 == "$" && c2 == "[" && may_look(i + 1L)) arith_span(bracket_end(i + 1L))
      add(ch[i:min(j, n)])
      i <- j + 1L
    } else if (c1 == "#" && !in_word) {
      while (i <= n && ch[i] != "\n") i <- i + 1L
    } else if (c1 %in% c(" ", "\t")) {
      finish_word()
      i <- i + 1L
    } else if (c1 == "\n") {
      finish_cmd()
      i <- read_heres(i + 1L)
    } else if (c1 == ";" || c1 == "(" || c1 == ")") {
      # A `(` right after `|` is a group the pipe feeds.
      fed <- c1 == "(" && op_pipe && !in_word && !length(cur$words)
      if (c1 == "(" && c2 == "(" && may_look(i)) {
        # `((...))` is an arithmetic command where the two closes meet.
        e <- ag_shell_close_paren(ch, i + 1L, arith = TRUE)
        arith_span(if (!is.na(e) && e < n && ch[e + 1L] == ")") e + 1L else NA_integer_)
      }
      finish_cmd()
      if (c1 == "(") open_paren(fed) else if (c1 == ")") close_paren()
      i <- i + (if (c1 == ";" && c2 == ";") 2L else 1L)
    } else if (c1 == "|") {
      if (c2 == "|") {
        finish_cmd()
        i <- i + 2L
      } else {
        finish_cmd(next_pipe = FALSE, piped = TRUE)
        i <- i + (if (c2 == "&") 2L else 1L)
      }
    } else if (c1 == "&") {
      if (c2 == ">") {
        finish_word()
        app <- i + 2L <= n && ch[i + 2L] == ">"
        pending <- if (app) "&>>" else "&>"
        i <- i + (if (app) 3L else 2L)
      } else {
        finish_cmd()
        i <- i + (if (c2 == "&") 2L else 1L)
      }
    } else if (shift && c1 == "<" && c2 == "<" && i < arith_to) {
      # A shift, where the shell reads arithmetic. The caller reads the
      # line again as a shell without that form would.
      ambiguous <- TRUE
      add(c("<", "<"))
      i <- i + 2L
    } else if (c1 == ">" || c1 == "<") {
      # A run of digits just before is the descriptor: 2>/dev/null.
      if (in_word && all(grepl("^[0-9]$", word)) && !wdyn) {
        word <- character(0)
        in_word <- FALSE
      } else {
        finish_word()
      }
      rest <- paste(ch[i:min(i + 2L, n)], collapse = "")
      ops <- if (c1 == ">") c(">>", ">|", ">&", ">(", ">") else c("<<<", "<<-", "<<", "<&", "<>", "<(", "<")
      op <- ops[startsWith(rest, ops)][1]
      if (op %in% c(">(", "<(")) {
        # Process substitution: the shell runs another command here.
        dynamic <- TRUE
        add(c1)
        wdyn <- TRUE
        finish_word()
        finish_cmd(next_pipe = FALSE)
        # What is written to `>(cmd)` is that command's input.
        open_paren(c1 == ">")
        i <- i + 2L
        next
      }
      if (op %in% c("<<", "<<-")) {
        # Shells read a `$` or a backtick in a delimiter differently: the
        # end of the body is then not known.
        k <- i + nchar(op)
        while (k <= n && ch[k] %in% c(" ", "\t")) k <- k + 1L
        while (k <= n && !ch[k] %in% c(" ", "\t", "\n", ")", ";", "|", "&", "<", ">")) {
          if (ch[k] %in% c("$", "`")) unclosed <- TRUE
          k <- k + 1L
        }
      }
      pending <- op
      i <- i + nchar(op)
    } else {
      # `name[...]`: an array subscript is arithmetic.
      if (c1 == "[" && in_word && !wquoted && !wdyn && length(word) <= 255L &&
          grepl("^[A-Za-z_][A-Za-z0-9_]*$", paste(word, collapse = "")) && may_look(i)) {
        arith_span(bracket_end(i))
      }
      add(c1)
      i <- i + 1L
    }
  }
  finish_cmd()
  if (length(heres)) read_heres(n + 1L)
  list(cmds = cmds, dynamic = dynamic, unclosed = unclosed, ambiguous = ambiguous,
       alt_docs = alt_docs, text = paste(ch[!skip], collapse = ""))
}

# Options that take their value as the next word, by command. A reader that
# drops an option must drop its value too, or the value is read as the
# command's name. Options whose value is optional and attached (`xargs -i`,
# `xargs -l`) are not here: their next word is the command.
ag_shell_opts_with_arg <- list(
  env = c("-u", "-C", "-S", "--unset", "--chdir", "--split-string"),
  timeout = c("-s", "-k", "--signal", "--kill-after"),
  nice = c("-n", "--adjustment"),
  xargs = c("-I", "-n", "-P", "-L", "-s", "-d", "-E", "-a", "-J", "-R", "-S",
            "--max-args", "--max-procs", "--max-chars", "--delimiter", "--arg-file",
            "--process-slot-var"),
  stdbuf = c("-i", "-o", "-e", "--input", "--output", "--error"),
  sudo = c("-u", "-g", "-h", "-p", "-C", "-D", "-R", "-T", "-U", "-r", "-t",
           "--user", "--group", "--host", "--prompt", "--chdir", "--chroot"),
  doas = c("-u", "-C"), exec = c("-a"),
  time = c("-f", "-o", "--format", "--output"),
  git = c("-C", "-c"), truncate = c("-s", "-r"),
  install = c("-m", "-o", "-g", "-t"), cp = c("-t"), mv = c("-t"), ln = c("-t"))

#' Whether a wrapper's option takes the next word as its value
#'
#' True for an option in `takes`, and for a bundle of single-letter options
#' whose last letter is one (`-0n 1`, `-vs KILL`, `-iu NAME`). A bundle with
#' an earlier such letter carries the value attached (`-n10`, `-sKILL`,
#' `-uS`), so the next word is not its value.
#' @param opt One word, an option.
#' @param takes Options of the command that take a value as the next word.
#' @return `TRUE` or `FALSE`.
#' @noRd
ag_shell_opt_takes <- function(opt, takes) {
  if (opt %in% takes) return(TRUE)
  if (!length(takes) || !grepl("^-[A-Za-z0-9]{2,}$", opt)) return(FALSE)
  l <- paste0("-", strsplit(substring(opt, 2L), "", fixed = TRUE)[[1]])
  l[length(l)] %in% takes && !any(l[-length(l)] %in% takes)
}

#' Whether a word names the standard input as a file (`/dev/stdin`,
#' `/dev/fd/0`, `/proc/self/fd/0`): a shell or `source` given one reads its
#' commands from there
#' @param x Words.
#' @noRd
ag_shell_is_stdin <- function(x) {
  grepl("^/dev/(stdin|fd/[0-9]+)$|^/proc/[^/]+/fd/[0-9]+$", x)
}

#' The text xargs replaces with each item it reads, when an option sets one
#' @param w Words, the option first.
#' @return The text (`{}` unless given), or `NA` when the first word is not
#'   such an option.
#' @noRd
ag_shell_xargs_token <- function(w) {
  a <- w[1]
  if (grepl("^-[0-9A-Za-z]*[IJ]$", a)) return(if (length(w) > 1L) w[2] else "{}")
  if (grepl("^-[IJ].", a)) return(substring(a, 3L))
  if (a %in% c("-i", "--replace")) return("{}")
  if (grepl("^-i.", a)) return(substring(a, 3L))
  if (startsWith(a, "--replace=")) return(sub("^[^=]*=", "", a))
  NA_character_
}

#' What a shell (`sh`, `bash` and the like) runs, from its arguments
#'
#' Options are read up to the first operand: `-c` may be bundled in any
#' place (`-ce`, `-ec`), `--` ends the options, and `-o`, `-O`, `--rcfile`
#' and `--init-file` take a value.
#' @param args The shell's words after its name.
#' @param here Here-document and here-string text fed to it.
#' @return A list: `inner`, the command text it runs when that is known (the
#'   `-c` string, or the here text when it reads standard input), else `""`;
#'   and `stdin`, whether it reads its commands from standard input (no
#'   script operand, `-s`, or a script operand that names the standard
#'   input, `/dev/stdin`).
#' @noRd
ag_shell_script <- function(args, here = character(0)) {
  n <- length(args)
  i <- 1L
  has_c <- FALSE
  has_s <- FALSE
  maybe <- FALSE
  while (i <= n) {
    a <- args[i]
    if (grepl("[$`]", a)) {
      # A word the shell expands may come to nothing (`sh $x -c '...'`) or
      # to the rest of the word (`sh ${x}-c '...'`).
      a <- gsub("\\$\\{[^}]*\\}|\\$\\([^)]*\\)|`[^`]*`|\\$[A-Za-z_][A-Za-z0-9_]*|\\$[0-9@*#?!$-]", "", a)
      if (!nzchar(a)) {
        if (has_c) break
        maybe <- TRUE; i <- i + 1L; next
      }
    }
    if (a == "--" || a == "-") { i <- i + 1L; break }
    if (startsWith(a, "--")) {
      i <- i + (if (a %in% c("--rcfile", "--init-file")) 2L else 1L)
    } else if (grepl("^[-+][A-Za-z]+$", a)) {
      if (startsWith(a, "-")) {
        if (grepl("c", a, fixed = TRUE)) has_c <- TRUE
        if (grepl("s", a, fixed = TRUE)) has_s <- TRUE
      }
      i <- i + (if (grepl("[oO]", a)) 2L else 1L)
    } else {
      break
    }
  }
  ops <- if (i <= n) args[i:n] else character(0)
  if (has_c) return(list(inner = if (length(ops)) ops[1] else "", stdin = FALSE))
  # With no `-c` after it, the expanded word was the script.
  if (maybe) return(list(inner = "", stdin = FALSE))
  if (length(ops) && !has_s && !ag_shell_is_stdin(ops[1])) return(list(inner = "", stdin = FALSE))
  list(inner = paste(here, collapse = "\n"), stdin = TRUE)
}

#' The commands an awk program hands to a shell
#'
#' Reads `system("...")`, `print ... | "..."` and `"..." | getline` when the
#' command is one string literal. A `system()` call or a `getline` pipe whose
#' command is built some other way cannot be read, and neither can a
#' `print` or `printf` piped to a command that is not one string literal
#' (`print | cmd`, `print | ("sort " f)`). The `||` operator is not a pipe.
#' @param args The words given to awk.
#' @return A list: `cmds`, the command texts read, and `opaque`, whether a
#'   command is run that could not be read.
#' @noRd
ag_shell_awk <- function(args) {
  txt <- paste(args, collapse = "\n")
  str <- "\"((?:[^\"\\\\]|\\\\.)*)\""
  grab <- function(pat) {
    m <- regmatches(txt, gregexpr(pat, txt, perl = TRUE))[[1]]
    gsub("\\\\(.)", "\\1", sub(pat, "\\1", m, perl = TRUE))
  }
  count <- function(pat) length(regmatches(txt, gregexpr(pat, txt, perl = TRUE))[[1]])
  sys_lit <- grab(paste0("\\bsystem\\s*\\(\\s*", str, "\\s*\\)"))
  in_lit <- grab(paste0(str, "\\s*(?<!\\|)\\|&?\\s*getline"))
  out_lit <- grab(paste0("(?<!\\|)\\|&?\\s*", str))
  # With string literals emptied, a `|` after print that is followed by a
  # name or `(` pipes to a command the program builds.
  bare <- gsub(str, "\"\"", txt, perl = TRUE)
  out_built <- grepl("\\bprintf?\\b[^|;}\n]*(?<!\\|)\\|&?\\s*[A-Za-z_(]", bare, perl = TRUE)
  list(cmds = c(sys_lit, in_lit, out_lit),
       opaque = count("\\bsystem\\s*\\(") > length(sys_lit) ||
         count("(?<!\\|)\\|&?\\s*getline") > length(in_lit) || out_built)
}

#' Whether a shell command writes to a protected path
#'
#' Judges each write the command makes: an output redirection, or a writing
#' command (`rm`, `mv`, `cp`, `tee`, `sed -i`, `git checkout`, `find
#' -delete` and the like) and the paths it is given. Reading a protected
#' file, writing to `/dev/null`, and here-document text are not writes.
#' After `cd` into a protected path every relative write counts. A write
#' whose target or arguments hold an unresolved `$` or backtick is denied
#' when any protected name appears anywhere in the command, and so is a
#' command with a `$(`, `${` or backtick that never closes, whose words
#' cannot be told apart. The string of `env -S` is read as a command, and
#' so are the command a `trap` sets, the body after `function name`, the
#' command of a `find -exec` and every command substitution the shell
#' expands. A variable the line set is known inside a substitution, `eval`
#' and `trap`, which run in the same shell, and not inside `sh -c`.
#' Substitutions nested more than three deep are not read and are denied
#' when a protected name is on the line. A shell with no script that a
#' pipe feeds (`/dev/stdin` as the script included) is denied when a
#' protected name is on the line, and so is a command that xargs takes
#' whole from what it reads (`xargs env`, `xargs sh -c`). The text xargs
#' replaces (`-I {}`) stands for an unknown word in a shell script it is
#' pasted into, and the words of the pipeline are judged as commands
#' there. A line that holds `$'` is judged a second time as a shell without
#' ANSI-C quoting reads it (see ag_shell_plain_quote()). Where
#' a `<<` is a shift to one shell and a here-document to another (see
#' ag_shell_parse()), or shells close a substitution that holds a
#' here-document in different places (see ag_shell_close_paren()), every
#' reading is judged.
#'
#' @param cmd The command.
#' @param protected Protected paths, as in [ag_policy()].
#' @param inside Whether an earlier `cd` entered a protected path.
#' @param named_outer Whether a command this one is nested in names a
#'   protected path.
#' @param depth Nesting depth of `sh -c` and `eval`.
#' @param roots The workspace's absolute names, or NULL when not known. When
#'   known, a literal absolute path outside them is not a protected path, and
#'   after `cd` to such a place neither is a relative one.
#' @param away Whether an earlier `cd` left the workspace.
#' @param shift Whether a `<<` inside arithmetic is read as a shift; the
#'   second reading is made here, so callers leave it alone.
#' @param docs How a here-document inside a substitution is read (see
#'   ag_shell_close_paren()); the other readings are made here too.
#' @param vars Variables set by the command this one is nested in, as a
#'   list of their values by name.
#' @param work The work the readings may still use (see ag_shell_work());
#'   callers leave it alone.
#' @return A list: `deny` and `inside`.
#' @noRd
ag_shell_writes_protected <- function(cmd, protected, inside = FALSE,
                                      named_outer = FALSE, depth = 0L, roots = NULL,
                                      away = FALSE, shift = TRUE, docs = "close", vars = list(),
                                      work = NULL) {
  work <- ag_shell_work(work, cmd)
  inside_in <- inside
  away_in <- away
  names_protected <- function(x) {
    x <- x[nzchar(x)]
    if (!length(x)) return(FALSE)
    any(vapply(protected, function(pr) {
      stem <- gsub("([][{}()+*^$|\\\\.?])", "\\\\\\1", sub("/+$", "", pr))
      any(grepl(paste0("(?i)(^|[^A-Za-z0-9_.-]|\\./)", stem, "([/'\"\\s;&|)]|$)"), x, perl = TRUE))
    }, logical(1)))
  }
  # Where a literal path lies: "outside" the workspace, the path relative
  # to its root, or NA when it cannot be told (a glob, a ".." step, an
  # absolute path with no roots known), which is judged by name.
  roots <- sub("/+$", "", roots[nzchar(roots %ag||% character(0))])
  locate <- function(x) {
    x <- gsub("/+", "/", x)
    if (grepl("[*?[{]", x) || grepl("(^|/)\\.\\.(/|$)", x)) return(NA_character_)
    if (grepl("^[/~]", x)) {
      if (!length(roots)) return(NA_character_)
      under <- roots[x == roots | startsWith(x, paste0(roots, "/"))]
      if (!length(under)) return("outside")
      x <- sub("^/+", "", substring(x, nchar(under[1]) + 1L))
    } else if (away) {
      return("outside")
    }
    sub("^(\\./)+", "", x)
  }
  # A literal path is protected when it lies at or under a protected path,
  # read from the root: "t/DESCRIPTION" is not "DESCRIPTION".
  literal_protected <- function(x) {
    any(vapply(x, function(one) {
      at <- locate(one)
      if (is.na(at)) return(names_protected(one))
      if (identical(at, "outside")) return(FALSE)
      at <- tolower(at)
      any(vapply(tolower(sub("/+$", "", protected)), function(pr) {
        at == pr || startsWith(at, paste0(pr, "/"))
      }, logical(1)))
    }, logical(1)))
  }
  sinks <- c("/dev/null", "/dev/stdout", "/dev/stderr", "/dev/tty")
  relative <- function(x) !grepl("^[/~]", x) & !x %in% sinks
  p <- ag_shell_parse(cmd, shift, docs)
  alt_docs <- p$alt_docs
  named_any <- named_outer || names_protected(p$text)
  # Nested deeper than this is not read: a write there cannot be ruled out.
  if (depth > 3L) return(list(deny = TRUE, inside = inside))
  # The readings of the line have used up the work allowed: the rest is
  # not read, and a write there cannot be ruled out.
  if (work$left < 0) {
    return(list(deny = named_any || inside || names_protected(paste(cmd, collapse = "\n")),
                inside = inside))
  }
  # A substitution that never closes swallowed the words after it: a write
  # there cannot be ruled out.
  # The name may stand in a here-document body, which `p$text` leaves out.
  named_line <- function() named_any || inside || names_protected(paste(cmd, collapse = "\n"))
  unclosed_deny <- isTRUE(p$unclosed) && named_line()

  # Variables this command sets, so `L=$(mktemp -d); cat > $L/t.R` is known
  # not to name a protected path. A variable set from a loop list counts too.
  assigned <- vars
  for (cm in p$cmds) {
    w <- cm$words
    for (j in seq_along(w)) {
      m <- regmatches(w[j], regexec("^([A-Za-z_][A-Za-z0-9_]*)\\+?=(.*)$", w[j]))[[1]]
      if (length(m)) assigned[[m[2]]] <- c(assigned[[m[2]]], m[3])
      if (w[j] == "for" && j + 2L <= length(w) && w[j + 2L] == "in") {
        assigned[[w[j + 1L]]] <- c(assigned[[w[j + 1L]]], w[-seq_len(j + 2L)], "")
      }
    }
  }
  # Whether text left for the shell to expand cannot name a protected path:
  # it names none itself, and every variable it uses was set here to values
  # that name none. `$1`, `$@` and variables from outside are not known.
  safe_text <- function(x, seen = character(0)) {
    if (names_protected(x)) return(FALSE)
    if (grepl("\\$[^A-Za-z_{(]|\\$$", x)) return(FALSE)
    refs <- regmatches(x, gregexpr("\\$\\{?[A-Za-z_][A-Za-z0-9_]*", x))[[1]]
    refs <- unique(sub("^\\$\\{?", "", refs))
    if (!length(refs)) return(TRUE)
    if (any(refs %in% seen) || !all(refs %in% names(assigned))) return(FALSE)
    all(vapply(unlist(assigned[refs]), safe_text, logical(1), seen = c(seen, refs)))
  }
  suspect <- function(paths, dyn) {
    named_any && any(dyn) && !all(vapply(paths[dyn], safe_text, logical(1)))
  }
  # A write to these paths: protected by name, relative inside a protected
  # directory, or not resolved while something protected is named.
  hits <- function(paths, dyn = rep(FALSE, length(paths))) {
    keep <- !paths %in% sinks
    paths <- paths[keep]
    dyn <- dyn[keep]
    (length(paths) && literal_protected(paths[!dyn])) || names_protected(paths[dyn]) ||
      (inside && any(relative(paths))) || suspect(paths, dyn)
  }
  opts_with_arg <- ag_shell_opts_with_arg
  # Words of a command with its options (and their values) taken out.
  operands <- function(verb, w, d) {
    takes <- opts_with_arg[[verb]]
    keep <- logical(length(w))
    j <- 1L
    ended <- FALSE
    while (j <= length(w)) {
      if (!ended && w[j] == "--") {
        ended <- TRUE
      } else if (!ended && startsWith(w[j], "-") && nchar(w[j]) > 1L) {
        if (w[j] %in% takes) j <- j + 1L
      } else {
        keep[j] <- TRUE
      }
      j <- j + 1L
    }
    list(w = w[keep], d = d[keep])
  }
  keywords <- c("!", "{", "}", "if", "then", "else", "elif", "fi", "do", "done",
                "while", "until")
  any_verbs <- c("rm", "rmdir", "unlink", "shred", "truncate", "touch", "tee", "mv",
                 "chmod", "chown")
  dest_verbs <- c("cp", "ln", "install", "rsync", "scp")
  shells <- c("sh", "bash", "zsh", "dash", "ksh")

  deny <- unclosed_deny
  for (k in seq_along(p$cmds)) {
    cm <- p$cmds[[k]]
    w <- cm$words
    d <- cm$dyn
    # Output redirections: `2>&1` and `>&2` move a descriptor, not a file.
    for (r in cm$redirs) {
      op <- r[1]
      if (op %in% c("<", "<&")) next
      if (op == ">&" && grepl("^([0-9]+-?|-)$", r[2])) next
      if (hits(r[2], grepl("[$`]", r[2]))) deny <- TRUE
    }
    # Commands in a substitution the shell expands (a word, a redirection
    # target, a here-string, a here-document with an unquoted delimiter)
    # run too, in a shell of their own.
    targets <- vapply(cm$redirs, `[`, "", 2L)
    subs <- ag_shell_substitutions(c(w[d], targets[cm$redir_dyn %ag||% logical(0)],
                                     cm$here[cm$here_dyn %ag||% logical(0)]), docs)
    alt_docs <- union(alt_docs, subs$alt)
    if (subs$unclosed && named_line()) deny <- TRUE
    for (s in subs$inner) {
      if (depth >= 3L) {
        if (named_line()) deny <- TRUE
        next
      }
      if (ag_shell_writes_protected(s, protected, inside = inside, named_outer = named_any,
                                    depth = depth + 1L, roots = roots, away = away,
                                    vars = assigned, work = work)$deny) {
        deny <- TRUE
      }
    }
    # Leading keywords, assignments and wrappers before the command itself.
    fed <- FALSE
    token <- NULL        # what xargs replaces with each item, if set
    last <- ""           # the wrapper read last
    repeat {
      if (!length(w)) break
      if (w[1] == "function" && !d[1]) {
        # `function name { ...; }`: the body runs when the name is called.
        drop <- seq_len(min(2L, length(w)))
        w <- w[-drop]; d <- d[-drop]
      } else if (w[1] %in% keywords && !d[1]) {
        w <- w[-1]; d <- d[-1]
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1]) && !(w[1] %in% keywords)) {
        w <- w[-1]; d <- d[-1]
      } else if (basename(w[1]) %in% c("env", "nohup", "nice", "timeout", "stdbuf", "command",
                                       "builtin", "exec", "xargs", "sudo", "doas", "time")) {
        verb <- basename(w[1])
        if (verb == "xargs") fed <- TRUE
        last <- verb
        w <- w[-1]; d <- d[-1]
        takes <- opts_with_arg[[verb]]
        # A wrapper's options, and for env its assignments and a lone `-`.
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && (w[1] == "-" ||
                                                grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1]))))) {
          # `env -S 'cmd args'` runs the string as a command.
          sp <- if (verb == "env") ag_shell_env_split(w) else list(text = NA_character_,
                                                                   separate = FALSE)
          if (!is.na(sp$text) && nzchar(sp$text) &&
              ag_shell_writes_protected(sp$text, protected, inside = inside,
                                        named_outer = named_any, depth = depth + 1L,
                                        roots = roots, away = away, work = work)$deny) deny <- TRUE
          if (verb == "xargs" && !is.na(tk <- ag_shell_xargs_token(w))) token <- c(token, tk)
          drop <- if (ag_shell_opt_takes(w[1], takes) || sp$separate) 2L else 1L
          w <- w[-seq_len(min(drop, length(w)))]; d <- d[-seq_len(min(drop, length(d)))]
        }
        if (verb == "timeout" && length(w)) { w <- w[-1]; d <- d[-1] }
      } else {
        break
      }
    }
    if (!length(w)) {
      # A wrapper that xargs runs with no command of its own takes the
      # command from what xargs reads.
      if (fed && last != "xargs" && named_line()) deny <- TRUE
      next
    }
    verb <- basename(w[1])
    args <- w[-1]
    adyn <- d[-1]
    # A command fed by xargs takes its paths from the rest of the pipeline.
    piped <- if (fed) {
      same <- Filter(function(o) o$pipe == cm$pipe, p$cmds)
      unlist(lapply(same, function(o) c(o$words, vapply(o$redirs, `[`, "", 2))))
    } else character(0)
    hits_fed <- function(paths, dyn) hits(c(paths, piped), c(dyn, rep(FALSE, length(piped)))) ||
      (fed && inside)

    if (d[1]) {
      # The command itself is not resolved: it may be any write.
      if (named_any || inside) deny <- TRUE
    } else if (verb %in% c("cd", "pushd")) {
      if (names_protected(args)) inside <- TRUE
      # Where the shell now is: known for one literal folder, absolute or
      # relative without "..", and otherwise taken to be the workspace, so
      # relative writes are judged as before.
      to <- args[!startsWith(args, "-")]
      at <- if (length(to) == 1L && !adyn[match(to, args)]) locate(to) else NA_character_
      if (is.na(at)) away <- FALSE
      else if (identical(at, "outside")) away <- TRUE
      else if (grepl("^/", to)) away <- FALSE
    } else if (verb %in% any_verbs) {
      o <- operands(verb, args, adyn)
      if (hits_fed(o$w, o$d)) deny <- TRUE
    } else if (verb %in% dest_verbs) {
      t_at <- which(args %in% c("-t", "--target-directory"))
      long <- grep("^--target-directory=", args, value = TRUE)
      o <- operands(verb, args, adyn)
      dest <- if (length(long)) sub("^--target-directory=", "", long[1])
              else if (length(t_at) && t_at[1] < length(args)) args[t_at[1] + 1L]
              else if (length(o$w)) o$w[length(o$w)]
              else character(0)
      ddyn <- if (length(dest)) grepl("[$`]", dest) else logical(0)
      if (length(dest) && hits(dest, ddyn)) deny <- TRUE
      if (fed && (inside || names_protected(piped))) deny <- TRUE
    } else if (verb == "dd") {
      of <- sub("^of=", "", grep("^of=", args, value = TRUE))
      if (length(of) && hits(of, grepl("[$`]", of))) deny <- TRUE
    } else if (verb %in% c("sed", "perl", "ruby")) {
      inplace <- any(grepl("^(--in-place|-[A-Za-z]*i)", args))
      if (inplace) {
        script_flags <- c("-e", "-f", "--expression", "--file", "-E")
        has_e <- any(args %in% script_flags)
        o <- operands(verb, args[!(seq_along(args) %in% (which(args %in% script_flags) + 1L))],
                      adyn[!(seq_along(args) %in% (which(args %in% script_flags) + 1L))])
        files <- o$w
        fdyn <- o$d
        if (!has_e && length(files)) {
          files <- files[-1]
          fdyn <- fdyn[-1]
        }
        if (hits_fed(files, fdyn)) deny <- TRUE
      }
    } else if (verb == "patch") {
      if (names_protected(c(args, cm$here)) || inside || suspect(args, adyn)) deny <- TRUE
    } else if (verb == "git") {
      o <- operands("git", args, adyn)
      sub_cmd <- if (length(o$w)) o$w[1] else ""
      rest <- o$w[-1]
      rdyn <- o$d[-1]
      if (sub_cmd %in% c("checkout", "restore", "rm", "mv")) {
        if (hits_fed(rest, rdyn)) deny <- TRUE
      } else if (sub_cmd %in% c("apply", "am")) {
        if (names_protected(c(rest, cm$here)) || inside || suspect(rest, rdyn)) deny <- TRUE
      }
    } else if (verb == "find") {
      first_expr <- which(grepl("^[-(!]", args))[1]
      paths <- if (is.na(first_expr)) args else args[seq_len(first_expr - 1L)]
      pdyn <- if (is.na(first_expr)) adyn else adyn[seq_len(first_expr - 1L)]
      exec_at <- which(args %in% c("-exec", "-execdir", "-ok", "-okdir"))
      exec_writes <- any(vapply(exec_at, function(e) {
        tail_w <- args[-seq_len(e)]
        end <- which(tail_w %in% c(";", "+", "\\;"))[1]
        inner <- if (is.na(end)) tail_w else tail_w[seq_len(end - 1L)]
        length(inner) > 0L && basename(inner[1]) %in% c(any_verbs, dest_verbs, "sed", "perl")
      }, logical(1)))
      found_protected <- names_protected(c(paths, piped)) || inside || suspect(paths, pdyn)
      if (("-delete" %in% args || exec_writes) && found_protected) deny <- TRUE
      # The command of each `-exec` is judged as a command too, so a shell
      # or a wrapper given there is read (`-exec sh -c 'rm ...' \;`).
      for (e in exec_at) {
        tail_w <- args[-seq_len(e)]
        tail_d <- adyn[-seq_len(e)]
        end <- which(tail_w %in% c(";", "+", "\\;"))[1]
        if (!is.na(end)) {
          tail_d <- tail_d[seq_len(end - 1L)]
          tail_w <- tail_w[seq_len(end - 1L)]
        }
        if (!length(tail_w) || basename(tail_w[1]) == "find") next
        # `{}` stands for a path found: unknown when the search may reach a
        # protected path.
        if (found_protected) {
          at <- grepl("{}", tail_w, fixed = TRUE)
          tail_w[at] <- gsub("{}", "${found}", tail_w[at], fixed = TRUE)
          tail_d <- tail_d | at
        }
        text <- paste(ifelse(tail_d, paste0("\"", gsub("([\"\\\\])", "\\\\\\1", tail_w), "\""),
                             paste0("'", gsub("'", "'\\\\''", tail_w), "'")), collapse = " ")
        if (ag_shell_writes_protected(text, protected, inside = inside, named_outer = named_any,
                                      depth = depth + 1L, roots = roots, away = away,
                                      vars = assigned[names(assigned) != "found"],
                                      work = work)$deny) {
          deny <- TRUE
        }
      }
    } else if (verb %in% c("source", ".")) {
      # `source <(...)` runs what the command inside prints.
      if (any(args == "<" & adyn) && named_line()) deny <- TRUE
      # `. /dev/stdin` runs a here-document given to it, or what a pipe sends.
      if (length(args) && !adyn[1] && ag_shell_is_stdin(args[1])) {
        text <- paste(cm$here, collapse = "\n")
        if (nzchar(text) &&
            ag_shell_writes_protected(text, protected, inside = inside, named_outer = named_any,
                                      depth = depth + 1L, roots = roots, away = away,
                                      vars = assigned, work = work)$deny) deny <- TRUE
        if ((isTRUE(cm$after_pipe) || ag_shell_reads_process(cm) ||
               (k > 1L && identical(p$cmds[[k - 1L]]$pipe, cm$pipe))) && named_line()) {
          deny <- TRUE
        }
      }
    } else if (verb %in% shells || verb %in% c("eval", "trap")) {
      sc <- if (verb %in% shells) ag_shell_script(args, cm$here) else NULL
      inner <- if (verb == "eval") paste(args, collapse = " ")
               else if (verb == "trap") ag_shell_trap(args)
               else sc$inner
      # A shell with no script that a pipe feeds runs what the pipe sends,
      # which is not read here; so does one whose script is `<(...)`.
      if (!nzchar(inner) && verb %in% shells &&
          ((isTRUE(sc$stdin) &&
              (isTRUE(cm$after_pipe) || ag_shell_reads_process(cm) ||
                 (k > 1L && identical(p$cmds[[k - 1L]]$pipe, cm$pipe)))) ||
             any(args == "<" & adyn)) &&
          named_line()) {
        deny <- TRUE
      }
      # Under xargs, a `-c` with no script takes it from what xargs reads,
      # and the replaced text in a script may stand for any command.
      if (fed && verb %in% shells && !nzchar(inner) && !isTRUE(sc$stdin) &&
          any(grepl("^-[A-Za-z]*c", args)) && named_line()) deny <- TRUE
      if (fed && verb %in% shells && nzchar(inner)) {
        pasted <- FALSE
        for (tk in token[nzchar(token)]) {
          if (grepl(tk, inner, fixed = TRUE)) pasted <- TRUE
          inner <- gsub(tk, "${found}", inner, fixed = TRUE)
        }
        # What the pipeline sends is pasted into the script: a word of it
        # that reads as a write is one.
        if (pasted) {
          for (x in unique(piped)) {
            if (ag_shell_writes_protected(x, protected, inside = inside, named_outer = named_any,
                                          depth = depth + 1L, roots = roots,
                                          away = away, work = work)$deny) deny <- TRUE
          }
        }
      }
      if (nzchar(inner)) {
        sub_res <- ag_shell_writes_protected(inner, protected, inside = inside,
                                             named_outer = named_any, depth = depth + 1L,
                                             roots = roots, away = away,
                                             vars = if (verb %in% shells) list() else assigned,
                                             work = work)
        if (sub_res$deny) deny <- TRUE
        if (fed && (inside || names_protected(piped)) &&
            ag_shell_any_write(inner, work)) deny <- TRUE
      }
    }
  }
  # A `<<` read as a shift opens a here-document in a shell without that
  # arithmetic form: a write in that reading counts too.
  again <- function(shift, docs) {
    ag_shell_writes_protected(cmd, protected, inside = inside_in, named_outer = named_outer,
                              depth = depth, roots = roots, away = away_in, shift = shift,
                              docs = docs, vars = vars, work = work)$deny
  }
  if (isTRUE(p$ambiguous) && shift && !deny) deny <- again(FALSE, docs)
  # And so does a write in each other reading of a here-document inside a
  # substitution, where it closes the substitution somewhere else.
  if (docs == "close") for (m in alt_docs) if (!deny) deny <- again(shift, m)
  # And a write in the line as a shell without `$'...'` reads it.
  if (!deny && shift && docs == "close") {
    plain <- ag_shell_plain_quote(cmd)
    if (!is.na(plain)) {
      deny <- ag_shell_writes_protected(plain, protected, inside = inside_in,
                                        named_outer = named_outer, depth = depth,
                                        roots = roots, away = away_in, vars = vars,
                                        work = work)$deny
    }
  }
  list(deny = deny, inside = inside)
}

#' Whether a command writes anything at all, protected or not
#' @noRd
ag_shell_any_write <- function(cmd, work = NULL) {
  ag_shell_writes_protected(cmd, protected = character(0), inside = TRUE, named_outer = TRUE,
                            work = work)$deny
}

#' The commands a shell command line runs
#'
#' Each simple command, with leading keywords and assignments taken off and
#' each wrapper (`env`, `sudo`, `timeout`, `xargs` and the like) given as a
#' command of its own; a wrapper's options are dropped with their values
#' (see `ag_shell_opts_with_arg`). Read inside: a shell given `-c` text (in
#' any bundle, `-ce` included, and after `--`) or a here-document, `eval`,
#' `trap`, `env -S`, the command of each `find -exec`, `-execdir`, `-ok` and
#' `-okdir`, the string an awk program gives to `system()` or a pipe, and
#' every command substitution (`$(...)` or backticks) the shell expands: in
#' any word, an assignment's value included, in a redirection target, in a
#' here-string and in a here-document whose delimiter is not quoted. The
#' name after `function` is not a command. Where a `<<` is a shift to one
#' shell and a here-document to another (see ag_shell_parse()), or shells
#' close a substitution that holds a here-document in different places (see
#' ag_shell_close_paren()), the commands of every reading are given, and
#' so are those of a line with `$'` as a shell without ANSI-C quoting reads
#' it (see ag_shell_plain_quote()). A shell or `source` given `/dev/stdin`
#' as its script reads a here-document fed to it. Text
#' written to a file and never
#' expanded (a here-document with a quoted delimiter fed to `cat`, say) and
#' words inside code are not commands.
#'
#' A command whose name cannot be read comes back with `dyn = TRUE` and, for
#' the cases found here, a `why`: `shell_reads_pipe` (a shell with no script
#' that is fed by a pipe, directly or inside a group the pipe feeds, or by
#' a process substitution, `source <(...)`, a shell or `source` that reads
#' `/dev/stdin` from a pipe, and `xargs sh -c` with no script),
#' `unclosed_substitution` (a `$(`, `${` or backtick with no close, after
#' which the words cannot be told apart), `brace_expansion` (a name the shell builds from
#' braces, `{}` filled in by `find` or `xargs`, or a shell script that
#' xargs pastes what it reads into) and `awk_command` (an awk
#' program that runs a command it builds). A wrapper that xargs runs with
#' no command of its own (`xargs env`) takes the command from what xargs
#' reads and comes back with no `why`.
#' @param cmd A command line.
#' @param depth Nesting depth, to stop at 4.
#' @param work The work the readings may still use (see ag_shell_work());
#'   callers leave it alone. A reading with none left comes back as one
#'   command that is nested too deep.
#' @param shift Whether a `<<` inside arithmetic is read as a shift; the
#'   second reading is made here, so callers leave it alone.
#' @param docs How a here-document inside a substitution is read (see
#'   ag_shell_close_paren()); the other readings are made here too.
#' @return A list of commands, each a list of `verb` (the command's name
#'   without its folder), `args` (its words after the name), `dyn` (whether
#'   the name itself is left to the shell) and `here` (here-document text fed
#'   to it).
#' @noRd
ag_shell_commands <- function(cmd, depth = 0L, shift = TRUE, docs = "close", work = NULL) {
  work <- ag_shell_work(work, cmd)
  # Deeper than this is not read, and neither is a line whose readings
  # have used up the work allowed; it comes back as one command whose name
  # is unknown, so the risk check cannot pass it by having seen nothing.
  if (depth > 3L || work$left < 0) {
    return(list(list(verb = "", args = character(0), dyn = TRUE, here = NULL, too_deep = TRUE)))
  }
  p <- ag_shell_parse(cmd, shift, docs)
  alt_docs <- p$alt_docs
  wrappers <- c("env", "nohup", "nice", "timeout", "stdbuf", "command", "builtin", "exec",
                "xargs", "sudo", "doas", "time")
  keywords <- c("!", "{", "}", "if", "then", "else", "elif", "fi", "do", "done", "while",
                "until", "for", "in", "case", "esac", "select", "function")
  shells <- c("sh", "bash", "zsh", "dash", "ksh")
  awks <- c("awk", "gawk", "mawk", "nawk")
  unclosed <- isTRUE(p$unclosed)
  substitutions <- function(x) {
    r <- ag_shell_substitutions(x, docs)
    if (r$unclosed) unclosed <<- TRUE
    alt_docs <<- union(alt_docs, r$alt)
    r$inner
  }
  unread <- function(verb, args, why) {
    one <- list(verb = verb, args = args, dyn = TRUE, here = character(0))
    one$why <- why
    list(one)
  }
  # The commands of one simple command, given as words. `piped` says whether
  # an earlier command of the same pipeline feeds it.
  # `execs` says whether the commands of a find's `-exec` are read: they are
  # not when the words are themselves one, since the loop that gave them
  # reads every `-exec` of the line.
  emit <- function(w, d, here, piped, execs = TRUE) {
    out <- list()
    token <- NULL        # what an xargs before the command replaces, if set
    by_xargs <- FALSE    # an xargs runs the command, with words it reads
    last <- ""           # the wrapper read last
    repeat {
      if (!length(w)) break
      if (w[1] == "function" && !d[1]) {
        # `function name { ...; }`: the name is defined here, not run.
        drop <- seq_len(min(2L, length(w)))
        w <- w[-drop]; d <- d[-drop]
      } else if (w[1] %in% keywords && !d[1]) {
        w <- w[-1]; d <- d[-1]
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1])) {
        w <- w[-1]; d <- d[-1]
      } else if (!d[1] && basename(w[1]) %in% wrappers) {
        verb <- basename(w[1])
        out[[length(out) + 1L]] <- list(verb = verb, args = w[-1], dyn = FALSE,
                                         here = character(0))
        w <- w[-1]; d <- d[-1]
        last <- verb
        if (verb == "xargs") by_xargs <- TRUE
        takes <- ag_shell_opts_with_arg[[verb]]
        # A wrapper's options, and for env its assignments and a lone `-`.
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && (w[1] == "-" ||
                                                grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1]))))) {
          # `env -S 'cmd args'` runs the string as a command.
          sp <- if (verb == "env") ag_shell_env_split(w) else list(text = NA_character_,
                                                                   separate = FALSE)
          if (!is.na(sp$text)) out <- c(out, ag_shell_commands(sp$text, depth + 1L, work = work))
          if (verb == "xargs" && !is.na(tk <- ag_shell_xargs_token(w))) token <- c(token, tk)
          drop <- seq_len(min(if (ag_shell_opt_takes(w[1], takes) || sp$separate) 2L else 1L,
                              length(w)))
          w <- w[-drop]; d <- d[-drop]
        }
        if (verb == "timeout" && length(w)) { w <- w[-1]; d <- d[-1] }
      } else {
        break
      }
    }
    if (!length(w)) {
      # A wrapper that xargs runs with no command of its own takes the
      # command from what xargs reads: `... | xargs env`.
      if (by_xargs && last != "xargs") out <- c(out, unread(last, character(0), NULL))
      return(out)
    }
    verb <- basename(w[1])
    args <- w[-1]
    adyn <- d[-1]
    # A name the shell builds from braces, `{curl,http://x}`, or one that
    # find or xargs fills in, `{}`, is not known here.
    braces <- !d[1] && (grepl("\\{[^}]*(,|\\.\\.)[^}]*\\}", w[1]) || grepl("{}", w[1], fixed = TRUE))
    one <- list(verb = verb, args = args, dyn = d[1] || braces, here = here)
    if (braces) one$why <- "brace_expansion"
    out[[length(out) + 1L]] <- one
    if (d[1] || braces) return(out)
    if (verb %in% shells) {
      sc <- ag_shell_script(args, here)
      # Under xargs, a `-c` with no script takes it from what xargs reads,
      # and a script that holds the replaced text has it pasted in.
      if (by_xargs && !sc$stdin && any(grepl("^-[A-Za-z]*c", args)) && !nzchar(sc$inner)) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      } else if (length(token) && nzchar(sc$inner) &&
                 any(vapply(token[nzchar(token)], grepl, NA, x = sc$inner, fixed = TRUE))) {
        out <- c(out, unread(verb, args, "brace_expansion"))
      }
      if (nzchar(sc$inner)) out <- c(out, ag_shell_commands(sc$inner, depth + 1L, work = work))
      # A shell with no script that reads a pipe runs whatever the pipe
      # sends: `echo 'git push' | bash -s`.
      # So does one whose script is a process substitution, `sh <(...)`.
      else if ((sc$stdin && piped) || any(args == "<" & adyn)) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      }
    } else if (verb == "eval") {
      inner <- paste(args, collapse = " ")
      if (nzchar(inner)) out <- c(out, ag_shell_commands(inner, depth + 1L, work = work))
    } else if (verb == "trap") {
      inner <- ag_shell_trap(args)
      if (nzchar(inner)) out <- c(out, ag_shell_commands(inner, depth + 1L, work = work))
    } else if (verb %in% c("source", ".") && any(args == "<" & adyn)) {
      # `source <(...)` runs what the command inside prints.
      out <- c(out, unread(verb, args, "shell_reads_pipe"))
    } else if (verb %in% c("source", ".") && length(args) && !adyn[1] &&
               ag_shell_is_stdin(args[1])) {
      # `. /dev/stdin` runs a here-document given to it, or what a pipe sends.
      text <- paste(here, collapse = "\n")
      if (nzchar(text)) out <- c(out, ag_shell_commands(text, depth + 1L, work = work))
      if (piped) out <- c(out, unread(verb, args, "shell_reads_pipe"))
    } else if (verb == "find" && execs) {
      for (e in which(args %in% c("-exec", "-execdir", "-ok", "-okdir") & !adyn)) {
        at <- seq_along(args) > e
        end <- which(at & args %in% c(";", "+", "\\;"))[1]
        if (!is.na(end)) at <- at & seq_along(args) < end
        if (any(at)) out <- c(out, emit(args[at], adyn[at], character(0), FALSE, execs = FALSE))
      }
    } else if (verb %in% awks) {
      aw <- ag_shell_awk(args)
      for (s in aw$cmds) out <- c(out, ag_shell_commands(s, depth + 1L, work = work))
      if (aw$opaque) out <- c(out, unread(verb, args, "awk_command"))
    }
    out
  }
  out <- list()
  for (k in seq_along(p$cmds)) {
    cm <- p$cmds[[k]]
    w <- cm$words
    d <- cm$dyn
    # Only text with an expansion left for the shell can hold a command
    # substitution: backticks and $( inside single quotes, or in a quoted
    # here-document, are text the shell never runs (file edits with R code in
    # backticks were denied as opaque). The shell expands a command's words,
    # its redirection targets, its here-strings and its here-documents with
    # an unquoted delimiter.
    targets <- vapply(cm$redirs, `[`, "", 2L)
    live <- c(w[d], targets[cm$redir_dyn %ag||% logical(0)],
              cm$here[cm$here_dyn %ag||% logical(0)])
    for (s in substitutions(live)) out <- c(out, ag_shell_commands(s, depth + 1L, work = work))
    # The list of a `for`, `select` or `case` is words, not a command.
    if (length(w) && !d[1] && w[1] %in% c("for", "select", "case")) next
    # Fed by a pipe: the command after `|`, and any command in a group the
    # pipe feeds (`... | (sh)`, `... | while read l; do sh; done`).
    # A process substitution as standard input (`sh < <(...)`) feeds it too.
    piped <- isTRUE(cm$after_pipe) || (k > 1L && identical(p$cmds[[k - 1L]]$pipe, cm$pipe)) ||
      ag_shell_reads_process(cm)
    out <- c(out, emit(w, d, cm$here, piped))
  }
  # The words after a substitution with no close were not told apart: say
  # so, so that a risk check cannot pass the line by having seen nothing.
  if (unclosed) out <- c(out, unread("", character(0), "unclosed_substitution"))
  # A `<<` read as a shift opens a here-document in a shell without that
  # arithmetic form: the commands of that reading count too.
  if (isTRUE(p$ambiguous) && shift) {
    out <- c(out, ag_shell_commands(cmd, depth, shift = FALSE, docs = docs, work = work))
  }
  # So do the commands of each other reading of a here-document inside a
  # substitution, where it closes the substitution somewhere else.
  if (docs == "close") {
    for (m in alt_docs) {
      out <- c(out, ag_shell_commands(cmd, depth, shift = shift, docs = m, work = work))
    }
  }
  # And the commands of the line as a shell without `$'...'` reads it.
  if (shift && docs == "close") {
    plain <- ag_shell_plain_quote(cmd)
    if (!is.na(plain)) out <- c(out, ag_shell_commands(plain, depth, work = work))
  }
  out
}

#' The R code a command runs: `-e` expressions of `Rscript` and `R`, and a
#' here-document fed to either when no file is given.
#' @noRd
ag_shell_r_code <- function(c) {
  if (!c$verb %in% c("Rscript", "R")) return(character(0))
  a <- c$args
  e_at <- which(a %in% c("-e", "--expr"))
  code <- c(a[e_at[e_at < length(a)] + 1L], sub("^--expr=", "", grep("^--expr=", a, value = TRUE)))
  files <- a[!startsWith(a, "-") & !(seq_along(a) %in% (e_at + 1L))]
  if (!length(code) && !length(files)) code <- c$here
  code
}

#' The first risk a command line carries, by rule: `irreversible` (it reaches
#' outside the workspace or cannot be undone) and `network` (it fetches or
#' installs from the network), each the name of what matched or `NA`; and
#' `opaque`, why a command could not be read (`dynamic_command`,
#' `nested_too_deep`, `shell_reads_pipe`, `unclosed_substitution`,
#' `brace_expansion` or `awk_command`)
#' or `NA`. Only
#' commands the line runs are judged (see ag_shell_commands()), and R code
#' those commands run, for package installs and for system() calls of a
#' network tool.
#' @noRd
ag_shell_risks <- function(cmd) {
  irreversible <- NA_character_
  network <- NA_character_
  first <- function(cur, x) if (is.na(cur)) x else cur
  roots <- c("/", "/*", "~", "~/", "~/*", "$HOME", "$HOME/", "$HOME/*", "${HOME}",
             "${HOME}/", "${HOME}/*")
  fetch <- c("curl", "wget", "ssh", "scp", "sftp", "nc", "ncat", "netcat", "ftp", "telnet")
  sub_of <- function(a) {
    o <- a[!startsWith(a, "-")]
    if (length(a) && any(a %in% c("-C", "-c"))) {
      at <- which(a %in% c("-C", "-c"))
      o <- a[-c(at, at + 1L)]
      o <- o[!startsWith(o, "-")]
    }
    if (length(o)) o[1] else ""
  }
  opaque <- NA_character_
  for (c in ag_shell_commands(cmd)) {
    if (c$dyn) {
      opaque <- first(opaque, if (isTRUE(c$too_deep)) "nested_too_deep"
                              else c$why %ag||% "dynamic_command")
      next
    }
    v <- c$verb
    a <- c$args
    if (v %in% c("sudo", "doas")) irreversible <- first(irreversible, "sudo")
    if (v == "git") {
      s <- sub_of(a)
      if (s == "push") irreversible <- first(irreversible, "git_push")
      if (s == "remote") irreversible <- first(irreversible, "git_remote")
      if (s == "config" && any(a %in% c("--global", "--system")))
        irreversible <- first(irreversible, "git_config_global")
      if (s %in% c("clone", "fetch", "pull")) network <- first(network, "git_fetch")
    }
    if (v == "rm" && any(a %in% roots)) irreversible <- first(irreversible, "rm_root")
    if (v %in% c("diskutil", "shutdown", "reboot", "halt", "poweroff") || startsWith(v, "mkfs"))
      irreversible <- first(irreversible, "disk")
    if (v == "dd" && any(startsWith(a, "if="))) irreversible <- first(irreversible, "disk")
    if (v == "chmod" && "-R" %in% a && "/" %in% a) irreversible <- first(irreversible, "chmod_root")
    if (v %in% fetch) network <- first(network, "fetch")
    if (v == "rsync" && any(grepl("^(rsync://|[^/=-][^/]*:)", a))) network <- first(network, "fetch")
    if (v %in% c("pip", "pip3", "npm", "brew", "apt", "apt-get", "gem", "cargo") &&
        "install" %in% a) network <- first(network, "install")
    if (grepl("^python", v) && all(c("-m", "install") %in% a) &&
        any(a %in% c("pip", "pip3"))) network <- first(network, "install")
    code <- paste(ag_shell_r_code(c), collapse = "\n")
    if (nzchar(code)) {
      if (grepl("\\b(install\\.packages|remotes::|devtools::install|pak::|download\\.file)", code,
                perl = TRUE)) network <- first(network, "install")
      calls <- regmatches(code, gregexpr("\\b(system2?|processx::run)\\s*\\([^\n]*", code,
                                         perl = TRUE))[[1]]
      if (any(grepl(paste0("[\"'(\\s](", paste(fetch, collapse = "|"), ")\\b"), calls, perl = TRUE)))
        network <- first(network, "fetch")
    }
  }
  list(irreversible = irreversible, network = network, opaque = opaque)
}
