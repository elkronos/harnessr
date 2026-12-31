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
    # What the whole line says, for the readings nested in it: the text
    # without quotes, backslashes and joined lines (so `s\h` and `'s'h`
    # count), whether it names a shell at all, whether it sets BASH_ENV or
    # ENV in a way that is not read, the aliases it has set so far, and how
    # many words brace expansion may still be written out into.
    plain <- if (size > 0L) gsub("\\\\\n|['\"\\\\]", "", cmd) else ""
    work$line <- plain
    work$shell <- grepl("(^|[^A-Za-z0-9_.])(sh|bash|dash|ksh|zsh)([^A-Za-z0-9_]|$)", plain)
    work$env_unread <- size > 0L && (ag_shell_bash_env_unread(cmd, plain) ||
                                       (work$shell && ag_shell_env_set(plain)))
    work$aliases <- list()
    work$alias_off <- character(0)
    work$braces <- 4096L
    work$mentions <- list()
    work$parsed_text <- character()
    work$parsed <- list()
    # Whether the line may change the working folder, whether it holds a
    # place where text is evaluated as arithmetic, and whether it sets PS4
    # in a way that is not read.
    work$moved <- size > 0L && grepl(ag_shell_moves, plain, perl = TRUE)
    work$arith <- size > 0L && grepl(ag_shell_arith, plain, perl = TRUE)
    work$ps4_unread <- size > 0L && ag_shell_ps4_unread(plain, cmd)
  }
  work$left <- work$left - size - 20
  work
}

# A line that may change the working folder: `cd`, `pushd`, `popd`, zsh's
# `chdir`, `CDPATH`, a `-C` option (`env -C dir`), `--chdir`, `--directory`
# and find's `-execdir`. After one, a relative name may be the standard
# input (see ag_shell_is_stdin()).
ag_shell_moves <- paste0("(?<![A-Za-z0-9_.-])(cd|pushd|popd|chdir)(?![A-Za-z0-9_.-])|CDPATH|",
                         "(^|[ \t;&|(])-[A-Za-z0-9]*C|--chdir|--directory|-execdir|-okdir")

# A line with a place where bash or zsh evaluates text as arithmetic, or
# as a variable's name with a subscript: `((`, `$[`, `[[`, a subscript or a
# substring in an expansion, an assignment to a subscript, and the commands
# that take names or expressions. Text evaluated there has the command
# substitutions inside it run, also when single quotes kept them as text
# where they were written. An indirect expansion (dollar, brace, bang)
# evaluates the subscript in the name it finds. Any mention of `PS4` or
# `PROMPT4` counts as well: its value may come from a variable, an
# argument or a substitution, and a shell that traces its commands runs
# the substitutions in it.
ag_shell_arith <- paste0(
  "\\(\\(|\\$\\[|\\[\\[|\\$\\{[^}]*(\\[|:[^-=+?])|\\$[A-Za-z_][A-Za-z0-9_]*\\[|",
  "[A-Za-z0-9_]\\[.*\\]\\+?=|",
  "(?<![A-Za-z0-9_./-])(let|declare|typeset|local|readonly|export|integer|float|read|unset|",
  "mapfile|readarray|getopts|wait|printf[ \t]+-v)(?![A-Za-z0-9_])|",
  "\\$\\{!|(?<![A-Za-z0-9_])(PS4|PROMPT4)(?![A-Za-z0-9_])")

#' Whether a line mentions `PS4` in a way that is not read
#'
#' A shell that traces its commands (`set -x`, `sh -x`) expands `PS4`
#' before each one and runs the command substitutions in it. A word that
#' is `PS4=value` is read where it stands (see ag_shell_late_texts()).
#' Any other mention that may set it is not: `read PS4`, `for PS4 in`,
#' `printf -v PS4`, an expansion that assigns it. `$PS4`, `unset PS4` and
#' `export PS4` set nothing. zsh's `PROMPT4` is the same variable. Nor
#' does a line made only of commands that set no variable, where the
#' mention is an argument (see ag_shell_sets_nothing()).
#' @param plain The line without quotes, backslashes and joined lines.
#' @param cmd The line as written.
#' @return `TRUE` when a mention is not one of the plain forms.
#' @noRd
ag_shell_ps4_unread <- function(plain, cmd = NULL) {
  if (!grepl("PS4|PROMPT4", plain)) return(FALSE)
  n <- "(?:PS4|PROMPT4)"
  ok <- paste0("(?<![A-Za-z0-9_$])", n, "\\+?=|\\$", n, "(?![A-Za-z0-9_])|\\$\\{", n, "\\}|",
               "(?<![A-Za-z0-9_])(?:unset|export)(?:[ \t]+-[A-Za-z]+)*[ \t]+", n,
               "(?![A-Za-z0-9_=+])")
  ag_shell_count(paste0("(?<![A-Za-z0-9_])", n, "(?![A-Za-z0-9_])"), plain) >
    ag_shell_count(ok, plain) && !ag_shell_sets_nothing(cmd)
}

# Commands that set no variable of the shell that runs them, whatever
# their arguments are.
ag_shell_inert <- c("grep", "egrep", "fgrep", "rg", "echo", "man", "git", "cat", "head", "tail",
                    "less", "wc", "ls", "sort", "uniq", "diff", "cd")

#' Whether every command of a line is one that sets no variable
#'
#' For a mention of `PS4` that is only an argument: `grep -n PS4 file`,
#' `git commit -m 'Read PS4'`. The line is cut at `;`, `&`, `|`, a new line
#' and parentheses outside quotes, and each piece must start with one of
#' `ag_shell_inert`, written plainly. So no piece is an assignment, a
#' keyword, a function, an alias, `eval` or `read`. A line with a
#' substitution, a braced or arithmetic expansion, `$'`, a comment or a
#' here-document is not judged: quotes inside those are not followed here.
#' @param cmd The line as written, or NULL.
#' @return `TRUE` only when every command is known to set nothing.
#' @noRd
ag_shell_sets_nothing <- function(cmd) {
  if (!is.character(cmd) || length(cmd) != 1L || is.na(cmd) || !nzchar(cmd)) return(FALSE)
  if (grepl("`|#|<<|\\$[^A-Za-z0-9_ \t]|\\$$", cmd)) return(FALSE)
  ch <- strsplit(cmd, "", fixed = TRUE)[[1]]
  n <- length(ch)
  # Mark each character as quoted or not, then cut at the operators left.
  quoted <- logical(n)
  state <- ""
  i <- 1L
  while (i <= n) {
    c1 <- ch[i]
    if (state == "") {
      if (c1 == "\\") {
        quoted[i:min(i + 1L, n)] <- TRUE
        i <- i + 1L
      } else if (c1 == "'" || c1 == "\"") {
        state <- c1
        quoted[i] <- TRUE
      }
    } else {
      quoted[i] <- TRUE
      if (c1 == state) {
        state <- ""
      } else if (c1 == "\\" && state == "\"") {
        if (i < n) quoted[i + 1L] <- TRUE
        i <- i + 1L
      }
    }
    i <- i + 1L
  }
  if (state != "") return(FALSE)
  cut <- !quoted & ch %in% c(";", "&", "|", "\n", "(", ")")
  if (all(cut)) return(FALSE)
  piece <- cumsum(cut)[!cut]
  txt <- vapply(split(ch[!cut], piece), paste, "", collapse = "")
  # The first word of each piece, and how many of its characters (with the
  # blanks before it) are quoted: none may be.
  lead <- regmatches(txt, regexpr("^[ \t]*[^ \t<>]*", txt))
  marks <- c(0L, cumsum(quoted[!cut]))
  from <- match(as.integer(names(txt)), piece)
  shut <- marks[from + nchar(lead)] - marks[from]
  word <- trimws(lead, whitespace = "[ \t]")
  some <- nzchar(trimws(txt, whitespace = "[ \t]"))
  if (any(some & (shut > 0L | !word %in% ag_shell_inert))) return(FALSE)
  TRUE
}

#' Names in R code that may start a program, change a file or run text as
#' code. Broad on purpose: a match only keeps the stricter reading.
#' @noRd
ag_shell_r_acts <- paste0("system|shell|pipe|process|sys::|exec|write|file|unlink|sink|save|dump|",
                          "dput|cat *\\(|copy|rename|remove|delete|dir|link|download|source|eval|",
                          "parse|call|get|open|con|png|pdf|::|\\\\")

#' Which words of a command are code given to `Rscript -e` or `R -e` that
#' starts no other program and names no function that may change a file
#' @param w,d The words of a command, and whether each is left to the
#'   shell.
#' @noRd
ag_shell_r_words <- function(w, d) {
  out <- logical(length(w))
  # By its plain name: `./Rscript` is a file of the workspace.
  at <- which(!d & w %in% c("R", "Rscript"))[1]
  if (is.na(at)) return(out)
  # Before it only wrappers written plainly and their numbers.
  if (!all(w[seq_len(at - 1L)] %in% c("timeout", "env", "nice", "nohup", "time") |
           grepl("^[0-9.]+[smh]?$", w[seq_len(at - 1L)]))) return(out)
  after <- which(w == "-e") + 1L
  after <- after[after > at + 1L & after <= length(w)]
  out[after] <- !d[after] & !grepl(ag_shell_r_acts, w[after], ignore.case = TRUE)
  out
}

#' Note whether a line has a place where text is evaluated as arithmetic
#' (see `ag_shell_arith`) outside the code it gives to R
#' @param cmds `ag_shell_parse()$cmds` of the whole line.
#' @param work The line's state (see ag_shell_work()); `arith_outside` is
#'   set in it.
#' @noRd
ag_shell_note_arith <- function(cmds, work) {
  work$arith_outside <- work$arith
  if (!isTRUE(work$arith)) return(invisible())
  line <- work$line
  for (cm in cmds) {
    for (x in cm$words[ag_shell_r_words(cm$words, cm$dyn)]) {
      x <- gsub("\\\\\n|['\"\\\\]", "", x)
      # Only code that holds such a place itself: taking out a lone `[`
      # could break up a `[[` of the shell's own.
      if (grepl(ag_shell_arith, x, perl = TRUE)) line <- sub(x, " ", line, fixed = TRUE)
    }
  }
  # `Rscript` may be a function or an alias of the line's own, and `eval`
  # may read the code again.
  work$arith_outside <- grepl(ag_shell_arith, line, perl = TRUE) ||
    grepl("\\([ \t]*\\)|(?<![A-Za-z0-9_])(function|alias|eval)(?![A-Za-z0-9_])", line, perl = TRUE)
}

#' Text a shell runs later than where it is written
#'
#' Single quotes keep a `$(` or a backtick as text, but the shell runs it
#' all the same when the text is later evaluated as arithmetic or as a
#' name with a subscript (`let 'a[$(cmd)]=1'`, `x='a[$(cmd)]'; (( x ))`),
#' and when it is the value of `PS4` and a shell traces its commands. On a
#' line with a place for the first (see `ag_shell_arith`), every word that
#' holds one is given; on any line, a word that sets `PS4`.
#' @param w,d The words of a command, and whether each is left to the
#'   shell (those are read already).
#' @param work The line's state (see ag_shell_work()).
#' @return The words to read for command substitutions.
#' @noRd
ag_shell_late_texts <- function(w, d, work) {
  held <- !d & (grepl("$(", w, fixed = TRUE) | grepl("`", w, fixed = TRUE))
  if (!any(held)) return(character(0))
  # The code given to R is no text of the shell's: its `x[[1]]` alone does
  # not make the line one that evaluates text later.
  if (isTRUE(work$arith)) {
    own <- !isTRUE(work$arith_outside) & ag_shell_r_words(w, d)
    w[held & !own]
  } else w[held & grepl("^(PS4|PROMPT4)\\+?=", w)]
}

#' Whether a command's name is a pattern the shell fills in
#'
#' The shell runs the file a name with `*`, `?` or `[...]` matches
#' (`/bin/r?`, `/usr/bin/cur[l]`), and zsh runs the command a name that
#' starts with `=` stands for (`=curl`).
#' `[` and `[[` are commands, and `name[i]=value` is an assignment.
#' @param x The first word of a command.
#' @noRd
ag_shell_glob_name <- function(x) {
  grepl("[*?]|\\[.*\\]|^=[^=]", x) && !x %in% c("[", "[[") &&
    !grepl("^[A-Za-z_][A-Za-z0-9_]*\\[.*\\]\\+?=", x)
}

#' Whether a line mentions `BASH_ENV` in a way that is not read
#'
#' bash runs the file `BASH_ENV` names before a `-c` string or a script.
#' Only `BASH_ENV=file` with a plain value is followed (see
#' ag_shell_env_script()). Any other mention may set it some other way
#' (`+=`, `for BASH_ENV in`, `read`, `printf -v`, `${BASH_ENV:=...}`, braces,
#' a name in a variable) and is not read. `$BASH_ENV`, `unset BASH_ENV` and
#' `env -u BASH_ENV` set nothing.
#' @param cmd The line.
#' @param plain The line without quotes, backslashes and joined lines.
#' @return `TRUE` when a mention is not the plain form.
#' @noRd
ag_shell_bash_env_unread <- function(cmd, plain) {
  if (!grepl("BASH_ENV", plain, fixed = TRUE)) return(FALSE)
  count <- function(pat, x) {
    m <- gregexpr(pat, x, perl = TRUE)[[1]]
    if (m[1] < 0L) 0L else length(m)
  }
  value <- "[A-Za-z0-9_./~:@%,+-]*"
  ok <- paste0("(?<![A-Za-z0-9_$])BASH_ENV=(?:", value, "|'", value, "'|\"", value,
               "\")(?=[\\s;&|)<>]|$)")
  # Reading it or unsetting it sets nothing.
  off <- paste0("\\$BASH_ENV(?![A-Za-z0-9_])|\\$\\{BASH_ENV\\}|",
                "(?<![A-Za-z0-9_])unset(?:[ \t]+-v)?(?:[ \t]+[A-Za-z_][A-Za-z0-9_]*)*[ \t]+",
                "BASH_ENV(?![A-Za-z0-9_=+])|",
                "(?<![A-Za-z0-9_-])(?:-u[ \t]*|--unset[= \t])BASH_ENV(?![A-Za-z0-9_=+])")
  count("(?<![A-Za-z0-9_])BASH_ENV(?![A-Za-z0-9_])", plain) > count(ok, cmd) + count(off, plain)
}

#' Whether a line sets `ENV` in a way that is not read
#'
#' A shell started for a person runs the file `ENV` names. `ENV=value`
#' before a command or in `export` is read where it stands (see
#' ag_shell_env_script()); this looks for the other ways to set it: `+=`,
#' `${ENV:=...}`, `for ENV in`, braces, and the bare name given to `read`,
#' `printf -v`, `export` and the like. The caller counts it only on a line
#' that names a shell.
#' @param plain The line without quotes, backslashes and joined lines.
#' @noRd
ag_shell_env_set <- function(plain) {
  if (!grepl("ENV", plain, fixed = TRUE)) return(FALSE)
  name <- "(?<![A-Za-z0-9_$])ENV(?![A-Za-z0-9_=])"
  setters <- "(read|printf|getopts|declare|typeset|local|readonly|export|mapfile|readarray|let)"
  grepl(paste0("(?<![A-Za-z0-9_])ENV\\+=|\\$\\{ENV:?=|[{,]ENV[,}]|",
               "(?<![A-Za-z0-9_])for[ \t]+ENV(?![A-Za-z0-9_])|",
               "(?<![A-Za-z0-9_])", setters, "[ \t][^;&|\n]*", name), plain, perl = TRUE)
}

#' Note the aliases an `alias` command sets, for the rest of the line
#'
#' sh, dash and zsh put an alias's text in place of its name where a later
#' command starts with it.
#' @param args,adyn The words after `alias`, and whether each is left to
#'   the shell.
#' @param work The line's state (see ag_shell_work()): `aliases` gains the
#'   texts by name.
#' @return Whether a definition is one the reader does not follow: a name
#'   the shell builds (`alias $n=rm`), and zsh's `-g` (the name is replaced
#'   anywhere on a line) and `-s`.
#' @noRd
ag_shell_alias_note <- function(args, adyn, work) {
  opts <- cumsum(!startsWith(args, "-")) == 0L
  built <- FALSE
  for (k in which(grepl("^[^=]+=", args))) {
    name <- sub("=.*$", "", args[k])
    if (grepl("[$`]", name)) {
      built <- TRUE
      next
    }
    text <- sub("^[^=]*=", "", args[k])
    work$aliases[[name]] <- utils::head(unique(c(text, work$aliases[[name]])), 8L)
  }
  built || any(grepl("^[-+][A-Za-z]*[gs]", args[opts]))
}

#' The commands a command stands for when its first word is an alias
#' @param w,d The words of a command, and whether each is left to the
#'   shell.
#' @param work The line's state (see ag_shell_work()).
#' @return A list: `texts`, each alias text with the rest of the words
#'   after it (a text that ends in a blank has the next word read as an
#'   alias too), and `off`, the names used, which are not followed again
#'   inside those texts.
#' @noRd
ag_shell_alias_texts <- function(w, d, work) {
  al <- work$aliases
  none <- list(texts = character(0), off = character(0))
  if (!length(al) || !length(w) || d[1]) return(none)
  quote <- function(x, dyn) {
    if (!length(x)) return("")
    out <- paste0("'", gsub("'", "'\\\\''", x), "'")
    if (any(dyn)) out[dyn] <- paste0("\"", gsub("([\"\\\\])", "\\\\\\1", x[dyn]), "\"")
    paste(out, collapse = " ")
  }
  texts <- character(0)
  off <- character(0)
  if (w[1] %in% names(al) && !w[1] %in% work$alias_off) {
    off <- w[1]
    heads <- al[[w[1]]]
    rest <- w[-1]
    rd <- d[-1]
    # A text that ends in a blank: the next word is an alias too.
    while (any(grepl("[ \t]$", heads)) && length(rest) && !rd[1] && rest[1] %in% names(al) &&
           !rest[1] %in% c(off, work$alias_off)) {
      heads <- utils::head(as.vector(outer(heads, al[[rest[1]]], paste)), 8L)
      off <- c(off, rest[1])
      rest <- rest[-1]
      rd <- rd[-1]
    }
    texts <- paste(heads, quote(rest, rd))
  }
  list(texts = texts, off = off)
}

#' The reading of an alias's text, taken again when the last one was the same
#'
#' A line may run one alias thousands of times. A reading depends on its
#' `key` and on the line's state, so the last one is used again only when
#' both are as they were, and only when it changed nothing in that state but
#' the work it used, which is taken off again.
#' @param last An environment that keeps the last reading of one caller.
#' @param key Everything the reading depends on beside `work`, as a list.
#' @param work The line's state (see ag_shell_work()).
#' @param read The reading, evaluated when it is needed.
#' @return The value of `read`.
#' @noRd
ag_shell_read_again <- function(last, key, work, read) {
  state <- function() list(work$aliases, work$alias_off, work$braces, ag_shell_scan$left)
  before <- state()
  if (identical(last$key, key) && identical(last$state, before) && work$left > last$used) {
    work$left <- work$left - last$used
    return(last$value)
  }
  left <- work$left
  value <- read
  if (identical(state(), before) && work$left >= 0) {
    last$key <- key
    last$state <- before
    last$used <- left - work$left
    last$value <- value
  }
  value
}

#' Whether the file `.` or `source` is given may be the standard input
#' @param w,dyn,quoted The file's word, whether it is left to the shell
#'   and whether it held a quote.
#' @param assigned From ag_shell_assigned().
#' @param work The line's state (see ag_shell_work()).
#' @noRd
ag_shell_source_stdin <- function(w, dyn, quoted, assigned, work) {
  rel <- isTRUE(work$moved)
  if (!dyn) return(ag_shell_is_stdin(w, rel = rel))
  vals <- ag_shell_var_values(w, assigned, work)
  if (!is.null(vals)) return(any(ag_shell_is_stdin(vals, rel = rel)))
  refs <- regmatches(w, gregexpr(ag_shell_expansion, w))[[1]]
  simple <- grepl("^\\$([A-Za-z_][A-Za-z0-9_]*|\\{[A-Za-z_][A-Za-z0-9_]*\\})$", refs)
  if (length(refs) && all(simple) &&
      all(vapply(gsub("[${}]", "", refs), ag_shell_from_env, NA, work = work))) {
    return(ag_shell_is_stdin(ag_shell_bare(w), rel = rel))
  }
  ag_shell_is_stdin(w, loose = TRUE, rel = rel)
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
  if (!length(x)) return(list(inner = character(), unclosed = FALSE, alt = character()))
  x <- x[grepl("$(", x, fixed = TRUE) | grepl("`", x, fixed = TRUE)]
  # Read repeated words once. Expand the positions again before checking
  # each command. Braces have a shared scan budget and must be read in order.
  if (length(x) > 1L && anyDuplicated(x) && !any(grepl("{", x, fixed = TRUE))) {
    words <- unique(x)
    parsed <- lapply(words, ag_shell_substitutions, docs = docs)
    commands <- lapply(parsed, `[[`, "inner")
    other <- lapply(parsed, `[[`, "alt")
    return(list(inner = unlist(commands[match(x, words)], use.names = FALSE),
                unclosed = any(vapply(parsed, `[[`, FALSE, "unclosed")),
                alt = unique(unlist(other, use.names = FALSE))))
  }
  inner <- character(0)
  unclosed <- FALSE
  alt <- character(0)
  for (s in x) {
    ch <- strsplit(s, "", fixed = TRUE)[[1]]
    # Only a here-document can change the close. Keep the additional
    # readings for braces too, since they share the parser's scan budget.
    alternatives <- docs == "close" && grepl("[<{]", s)
    i <- 1L
    while (i < length(ch)) {
      if (ch[i] == "$" && ch[i + 1L] == "(") {
        # Read with its quotes, as the parser does. With no close, the
        # rest is read as the command and the line is marked.
        j <- ag_shell_close_paren(ch, i + 1L, docs = docs)
        if (alternatives) {
          readings <- ag_shell_doc_readings(j, function(m) {
            ag_shell_close_paren(ch, i + 1L, docs = m)
          })
          if (length(readings)) alt <- union(alt, readings)
        }
        if (is.na(j)) {
          unclosed <- TRUE
          j <- length(ch) + 1L
        }
        if (j > i + 2L) {
          one <- paste(ch[(i + 2L):(j - 1L)], collapse = "")
          if (ch[i + 2L] == "(") one <- paste0("(", one, ")")
          inner[length(inner) + 1L] <- one
        }
        i <- j
      }
      i <- i + 1L
    }
    if (grepl("`", s, fixed = TRUE)) {
      ticks <- regmatches(s, gregexpr("`[^`]*`", s))[[1]]
      inner <- c(inner, gsub("^`|`$", "", ticks))
    }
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
  if (!length(cm$redirs)) return(FALSE)
  dyn <- cm$redir_dyn %ag||% logical(0)
  any(vapply(seq_along(cm$redirs), function(k) {
    cm$redirs[[k]][1] == "<" && cm$redirs[[k]][2] == "<" && isTRUE(dyn[k])
  }, logical(1)))
}

#' Arguments without each leading `--` (or the `-` zsh takes for it; zsh
#' takes several in a row), which ends the options of `eval` and is not a
#' command
#' @param args Words after the command's name.
#' @noRd
ag_shell_after_dashes <- function(args) {
  while (length(args) && args[1] %in% c("--", "-")) args <- args[-1]
  args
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
#' @param work The current line's state, for reusing parsed commands.
#' @return A list: `cmds`, one entry per simple command, each a list of
#'   `words`, `dyn` (whether each word holds an unresolved `$` or backtick,
#'   or a `$'...'` string with a character given by its code), `brace`
#'   (whether each word holds `{a,b}` or `{a..b}` outside quotes, which sh,
#'   bash and zsh expand into several words), `quoted` (whether each word
#'   held a quote or a backslash), `pattern` (`TRUE` for the words of a
#'   `case` pattern, which the shell matches and does not run), `seq`
#'   (whether the command stands in no group, with `;`, a new line or
#'   nothing on both sides, so that it runs once the line reaches it),
#'   `redirs` (a list of `c(op, target)`), `redir_dyn` (whether each
#'   redirection target holds an unresolved `$` or backtick), `redir_fd`
#'   (the descriptor written before each, `""` when none), `here`
#'   (here-document and here-string text fed to the command), `here_dyn`
#'   (whether the shell expands each of those: a here-string with an
#'   unresolved `$` or backtick, or a here-document whose delimiter was not
#'   quoted), `pipe` (commands joined by `|` share a number) and `after_pipe`
#'   (whether the operator before the command was `|`, or the command
#'   stands in a `(...)`, `{ ...; }`, `if`, `while`, `until`, `for`, `case`
#'   or `select` group, or a `>(...)`, that a pipe feeds), `before` and
#'   `after` (the operators on its two sides), `open` (the groups it stands
#'   in, outermost first, each a list of `id`, `kind` and `before`),
#'   `closes` (whether it is the word that ends a group, such as `}`) and
#'   `branch` (whether a `;;` stands before it); `dynamic`,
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
ag_shell_parse <- function(cmd, shift = TRUE, docs = "close", work = NULL) {
  cmd <- if (is.character(cmd) && length(cmd) == 1L && !is.na(cmd)) cmd else ""
  # Reuse syntax for repeated aliases and substitutions within this line.
  # Always recheck the policy with the current assignments and directory.
  # Brace parsing consumes a separate scan budget, so skip it here.
  reuse <- !is.null(work) && shift && docs == "close" &&
    nchar(cmd) <= 256L && !grepl("{", cmd, fixed = TRUE)
  if (reuse) {
    at <- match(cmd, work$parsed_text)
    if (!is.na(at)) return(work$parsed[[at]])
  }
  ch <- strsplit(cmd, "", fixed = TRUE)[[1]]
  n <- length(ch)
  cmds <- list()
  new_cmd <- function() list(words = character(0), dyn = logical(0), brace = logical(0),
                             quoted = logical(0), redirs = list(), redir_dyn = logical(0), redir_fd = character(0),
                             here = character(0), here_dyn = logical(0), pipe = 0L,
                             feed = 0L, after_pipe = FALSE)
  cur <- new_cmd()
  word <- character(0)
  in_word <- FALSE
  wdyn <- FALSE
  wquoted <- FALSE       # the word held a quote or a backslash
  wbrace <- FALSE        # the word holds `{a,b}` or `{a..b}` outside quotes
  bopen <- logical(0)    # open `{` outside quotes: whether each has a `,` or `..` yet
  last_dot <- 0L         # where the last `.` outside quotes stood
  pending <- NULL        # an operator waiting for its target word
  pending_fd <- ""       # the descriptor written before that operator, if any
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
  grp_arr <- logical(0)     # whether each open group is the body of `name=(...)`
  openers <- c("{", "if", "while", "until", "for", "case", "select")
  closers <- c("}", "fi", "done", "esac")
  skip <- logical(n)     # characters inside here-document bodies
  case_open <- 0L        # `case` commands not yet closed by `esac`
  case_head <- FALSE     # the command just ended was `case word in`
  pat_from <- 0L         # the first command of a case pattern being read, if any
  prev_op <- ""          # the operator before the command being read
  levels <- list()       # the open groups, for telling where a `cd` holds
  level_id <- 0L
  after_break <- FALSE   # a `;;` stands before the command being read
  open_level <- function(kind, before) {
    level_id <<- level_id + 1L
    levels[[length(levels) + 1L]] <<- list(id = level_id, kind = kind, before = before)
  }
  # The groups the leading words of a command open or close. Gives back
  # whether it closes one.
  word_levels <- function(w, plain, before) {
    j <- 1L
    while (j <= length(w) && plain[j]) {
      x <- w[j]
      if (x == "function") {
        j <- j + 2L
      } else if (x == "coproc") {
        j <- j + (if (j + 2L <= length(w) && w[j + 2L] %in% openers) 2L else 1L)
      } else if (x %in% openers) {
        open_level(x, before)
        before <- ""
        if (x %in% c("for", "case", "select")) break
        j <- j + 1L
      } else if (x %in% c("then", "do", "else", "elif", "!", "time")) {
        j <- j + 1L
      } else {
        if (!x %in% closers) break
        n_open <- length(levels)
        if (n_open && levels[[n_open]]$kind != "(") levels <<- levels[-n_open]
        return(TRUE)
      }
    }
    FALSE
  }
  close_level <- function() {
    kinds <- vapply(levels, `[[`, "", "kind")
    if (!length(kinds) || kinds[length(kinds)] == "case") return(invisible())
    at <- which(kinds == "(")
    if (length(at)) levels <<- levels[seq_len(at[length(at)] - 1L)]
  }

  # Commands a process substitution interrupted: the words after its close
  # are theirs again.
  held <- list()
  cur_at <- NA_integer_  # the place of the command being read again, if any
  pipe_max <- 1L
  finish_word <- function() {
    if (!in_word) return(invisible())
    w <- paste(word, collapse = "")
    if (!is.null(pending)) {
      if (pending == "<<" || pending == "<<-") {
        # The shell expands a here-document unless its delimiter was quoted.
        # Shells do not agree on a delimiter that holds a new line.
        if (grepl("\n", w, fixed = TRUE)) unclosed <<- TRUE
        heres[[length(heres) + 1L]] <<- list(delim = w, strip = pending == "<<-",
                                             cmd = if (is.na(cur_at)) length(cmds) + 1L else cur_at,
                                             quoted = wquoted)
      } else if (pending == "<<<") {
        cur$here <<- c(cur$here, w)
        cur$here_dyn <<- c(cur$here_dyn, wdyn)
      } else {
        cur$redirs[[length(cur$redirs) + 1L]] <<- c(pending, w)
        cur$redir_dyn <<- c(cur$redir_dyn, wdyn)
        cur$redir_fd <<- c(cur$redir_fd, pending_fd)
      }
      pending <<- NULL
    } else {
      # Indexed appends let R grow the vectors in place. Using c() here
      # copies every previous word and flag for each new argument.
      at <- length(cur$words) + 1L
      cur$words[at] <<- w
      cur$dyn[at] <<- wdyn
      cur$brace[at] <<- wbrace
      cur$quoted[at] <<- wquoted
    }
    word <<- character(0)
    in_word <<- FALSE
    wdyn <<- FALSE
    wquoted <<- FALSE
    wbrace <<- FALSE
    bopen <<- logical(0)
  }
  # `piped` says the operator that ends this command is `|`.
  # Gives back whether a command ended here.
  # `op` is the operator that ends it.
  finish_cmd <- function(next_pipe = TRUE, piped = FALSE, op = ";") {
    finish_word()
    pending <<- NULL
    ended <- length(cur$words) || length(cur$redirs) || length(cur$here)
    case_head <<- FALSE
    if (!is.na(cur_at)) {
      # The rest of a command a process substitution interrupted. Its groups
      # were read when it was first ended.
      cur$after <<- op
      cur$seq <<- FALSE
      cmds[[cur_at]] <<- cur
      cur_at <<- NA_integer_
      cur <<- new_cmd()
      prev_op <<- op
      op_pipe <<- piped
      if (next_pipe) { pipe_max <<- pipe_max + 1L; pipe_id <<- pipe_max }
      if (!piped) pat_from <<- 0L
      return(TRUE)
    }
    # Whether the command runs for sure, in this shell, once the line
    # reaches it: in no group, after `;`, `&`, a new line or nothing, and
    # before `;`, a new line or nothing.
    cur$seq <<- !length(grp_kind) && prev_op %in% c("", ";", "\n", "&") &&
      op %in% c("", ";", "\n")
    if (ended) {
      cur$before <<- prev_op
      cur$after <<- op
      cur$branch <<- after_break
      after_break <<- FALSE
    }
    if (ended || op != "\n") prev_op <<- op
    if (ended) {
      # The words of `name=(...)` are elements: the shell runs none of them,
      # and a keyword among them opens and closes nothing.
      cur$array <<- length(grp_arr) > 0L && grp_arr[length(grp_arr)]
      # A `case` written out as the command's first word, after `do`,
      # `then` and the like, opens one, and `esac` closes it.
      plain <- !cur$dyn & !cur$quoted
      lead <- cumsum(!(plain & cur$words %in% c("do", "then", "else", "elif", "{", "!",
                                                "time"))) == 0L
      head <- which(!lead)[1]
      if (!cur$array && !is.na(head) && plain[head]) {
        nw <- length(cur$words)
        if (cur$words[head] == "case") {
          case_open <<- case_open + 1L
          case_head <<- nw > head && plain[nw] && cur$words[nw] == "in"
        } else if (cur$words[head] == "esac") {
          case_open <<- max(case_open - 1L, 0L)
        }
      }
      cur$pipe <<- pipe_id
      # The commands of a process substitution send their words to the pipeline
      # it stands in, or take them from it (`xargs rm < <(ls)`, `>(xargs rm)`).
      cur$feed <<- if (length(held)) held[[length(held)]]$feed else pipe_id
      cur$after_pipe <<- op_pipe || any(grp_fed)
      # A keyword opens or closes a group only when written out: a quoted
      # `"fi"` is a command's name.
      first <- if (length(cur$words) && plain[1] && !cur$array) cur$words[1] else ""
      if (first %in% openers) {
        grp_kind <<- c(grp_kind, first)
        grp_fed <<- c(grp_fed, cur$after_pipe)
        grp_arr <<- c(grp_arr, FALSE)
      } else if (first %in% closers && length(grp_kind) &&
                 grp_kind[length(grp_kind)] != "(") {
        grp_kind <<- grp_kind[-length(grp_kind)]
        grp_fed <<- grp_fed[-length(grp_fed)]
        grp_arr <<- grp_arr[-length(grp_arr)]
      }
      cur$closes <<- !cur$array && word_levels(cur$words, plain, cur$before)
      cur$open <<- levels
      cmds[[length(cmds) + 1L]] <<- cur
    }
    cur <<- new_cmd()
    op_pipe <<- piped
    if (next_pipe) { pipe_max <<- pipe_max + 1L; pipe_id <<- pipe_max }
    # Only a `|` leaves a case pattern open: `sh|bash)`.
    if (!piped) pat_from <<- 0L
    ended
  }
  # The commands read since a `;;`, or since `case word in` and a new line,
  # are a pattern when a `)` ends them: the shell matches them and runs
  # nothing. One with a redirection or a here-document is left a command.
  end_pattern <- function(from) {
    if (case_open < 1L || from < 1L || from > length(cmds) || length(heres)) return(invisible())
    for (k in from:length(cmds)) {
      if (!length(cmds[[k]]$redirs) && !length(cmds[[k]]$here)) cmds[[k]]$pattern <<- TRUE
    }
  }
  # A `(` opens a group; `fed` says a pipe feeds it. A `)` closes the
  # nearest one (the `)` of a case pattern has none to close).
  open_paren <- function(fed, arr = FALSE) {
    grp_kind <<- c(grp_kind, "(")
    grp_fed <<- c(grp_fed, fed || any(grp_fed))
    grp_arr <<- c(grp_arr, arr)
  }
  close_paren <- function() {
    # Inside a `case` the `)` ends a pattern: it closes no group.
    if (length(grp_kind) && grp_kind[length(grp_kind)] == "case") return(invisible())
    at <- which(grp_kind == "(")
    if (!length(at)) return(invisible())
    keep <- seq_len(at[length(at)] - 1L)
    grp_kind <<- grp_kind[keep]
    grp_fed <<- grp_fed[keep]
    grp_arr <<- grp_arr[keep]
  }
  # Whether the word being read, with a `(` right after it, opens an array
  # assignment: `name=`, `name+=` or `name[i]=` written plainly, where an assignment
  # may stand. That is before the command's name (only assignments come
  # earlier) or among the words of a command that declares variables.
  opens_array <- function() {
    if (!in_word || wquoted || wdyn || length(word) > 255L) return(FALSE)
    if (!grepl("^[A-Za-z_][A-Za-z0-9_]*(\\[[^]]*\\])?\\+?=$", paste(word, collapse = ""))) {
      return(FALSE)
    }
    plain <- !cur$dyn & !cur$quoted
    lead <- cumsum(!(plain & cur$words %in% c("do", "then", "else", "elif", "{", "!",
                                              "time"))) == 0L
    before <- cur$words[!lead]
    if (!length(before)) return(TRUE)
    if (plain[!lead][1] && before[1] %in% c("declare", "typeset", "local", "readonly",
                                            "export")) return(TRUE)
    all(grepl("^[A-Za-z_][A-Za-z0-9_]*(\\[.*\\])?\\+?=", before) & !cur$quoted[!lead])
  }
  add <- function(x) {
    if (length(x) == 1L) word[length(word) + 1L] <<- x
    else word <<- c(word, x)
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
    if (docs == "close") {
      readings <- ag_shell_doc_readings(j, find)
      if (length(readings)) alt_docs <<- union(alt_docs, readings)
    }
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
          buf[length(buf) + 1L] <- ch[j + 1L]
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
          part <- ch[j:min(e, n)]
          buf[length(buf) + seq_along(part)] <- part
          j <- e + 1L
          next
        }
        buf[length(buf) + 1L] <- ch[j]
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
            buf[length(buf) + 1L] <- plain[[esc]]
          } else {
            if (esc %in% c("x", "u", "U", "c", 0:7)) {
              dynamic <- TRUE
              wdyn <- TRUE
            }
            buf[length(buf) + 1:2] <- c(ch[j], esc)
          }
          j <- j + 2L
          next
        }
        buf[length(buf) + 1L] <- ch[j]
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
      # A new line that ends no command leaves a pattern open.
      from <- pat_from
      ended <- finish_cmd(op = "\n")
      pat_from <- if (!ended) from else if (case_head && case_open > 0L) length(cmds) + 1L else 0L
      i <- read_heres(i + 1L)
    } else if (c1 == ";" || c1 == "(" || c1 == ")") {
      # A `(` right after `|` is a group the pipe feeds.
      fed <- c1 == "(" && op_pipe && !in_word && !length(cur$words)
      if (c1 == "(" && c2 == "(" && may_look(i)) {
        # `((...))` is an arithmetic command where the two closes meet.
        e <- ag_shell_close_paren(ch, i + 1L, arith = TRUE)
        arith_span(if (!is.na(e) && e < n && ch[e + 1L] == ")") e + 1L else NA_integer_)
      }
      from <- pat_from
      arr <- c1 == "(" && opens_array()
      before <- prev_op
      ended <- finish_cmd(op = c1)
      if (c1 == "(") open_level("(", if (ended) "" else before) else if (c1 == ")") close_level()
      if (c1 == ";" && c2 == ";") after_break <- TRUE
      if (c1 == ")") end_pattern(from)
      if (c1 == ";" && c2 == ";" && case_open > 0L) pat_from <- length(cmds) + 1L
      if (c1 == "(") {
        open_paren(fed, arr)
      } else if (c1 == ")") {
        # The close of a process substitution gives the word back to the
        # command it stands in.
        n_grp <- length(grp_kind)
        close_paren()
        nh <- length(held)
        if (nh && length(grp_kind) < n_grp && length(grp_kind) == held[[nh]]$depth) {
          cur_at <- held[[nh]]$at
          cur <- cmds[[cur_at]]
          pipe_id <- held[[nh]]$pipe
          held <- held[-nh]
        }
      }
      i <- i + (if (c1 == ";" && c2 == ";") 2L else 1L)
    } else if (c1 == "|") {
      if (c2 == "|") {
        finish_cmd(op = "||")
        i <- i + 2L
      } else {
        finish_cmd(next_pipe = FALSE, piped = TRUE, op = "|")
        i <- i + (if (c2 == "&") 2L else 1L)
      }
    } else if (c1 == "&") {
      if (c2 == ">") {
        finish_word()
        app <- i + 2L <= n && ch[i + 2L] == ">"
        pending <- if (app) "&>>" else "&>"
        i <- i + (if (app) 3L else 2L)
      } else {
        finish_cmd(op = if (c2 == "&") "&&" else "&")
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
        pending_fd <- paste(word, collapse = "")
        word <- character(0)
        in_word <- FALSE
      } else {
        finish_word()
        pending_fd <- ""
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
        at <- cur_at
        finish_cmd(next_pipe = FALSE, op = "<(")
        if (is.na(at)) at <- length(cmds)
        held[[length(held) + 1L]] <- list(at = at, pipe = pipe_id, feed = cmds[[at]]$feed,
                                          depth = length(grp_kind))
        pipe_max <- pipe_max + 1L
        pipe_id <- pipe_max
        # What is written to `>(cmd)` is that command's input.
        open_paren(c1 == ">")
        open_level("(", "")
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
      # Braces outside quotes that sh, bash and zsh expand into words:
      # `{a,b}` and `{a..b}`.
      if (c1 == "{") {
        bopen[length(bopen) + 1L] <- FALSE
      } else if (length(bopen)) {
        if (c1 == "," || (c1 == "." && last_dot == i - 1L)) {
          bopen[length(bopen)] <- TRUE
        } else if (c1 == "}") {
          if (bopen[length(bopen)]) wbrace <- TRUE
          bopen <- bopen[-length(bopen)]
        }
      }
      if (c1 == ".") last_dot <- i
      add(c1)
      i <- i + 1L
    }
  }
  finish_cmd(op = "")
  if (length(heres)) read_heres(n + 1L)
  result <- list(cmds = cmds, dynamic = dynamic, unclosed = unclosed, ambiguous = ambiguous,
                 alt_docs = alt_docs, text = paste(ch[!skip], collapse = ""))
  if (reuse) {
    # Bound the cache even on lines with thousands of distinct commands.
    at <- length(work$parsed_text) + 1L
    if (at <= 8L) {
      work$parsed_text[at] <- cmd
      work$parsed[[at]] <- result
    }
  }
  result
}

# Options that take their value as the next word, by command. A reader that
# drops an option must drop its value too, or the value is read as the
# command's name. Options whose value is optional and attached (`xargs -i`,
# `xargs -l`) are not here: their next word is the command.
ag_shell_opts_with_arg <- list(
  env = c("-u", "-C", "-S", "-P", "--unset", "--chdir", "--split-string"),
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
  ionice = c("-c", "-n", "-p", "-P", "-u", "--class", "--classdata", "--pid", "--pgid", "--uid"),
  flock = c("-w", "-E", "--wait", "--timeout", "--conflict-exit-code"),
  chrt = c("-T", "-P", "-D", "--sched-runtime", "--sched-period", "--sched-deadline"),
  script = c("-c", "-t", "-E", "-I", "-O", "-B", "-T", "-m", "-o", "--command", "--echo",
             "--log-in", "--log-out", "--log-io", "--log-timing", "--logging-format",
             "--output-limit"),
  caffeinate = c("-t", "-w"), watch = c("-n", "--interval"), arch = c("-arch", "-e", "-d"),
  parallel = c("-j", "-P", "-a", "-N", "-n", "-L", "-I", "-d", "-S", "-C", "-E", "-s", "--jobs",
               "--max-procs", "--arg-file", "--max-args", "--max-replace-args", "--max-lines",
               "--delimiter", "--delay", "--timeout", "--retries", "--joblog", "--results",
               "--tmpdir", "--wd", "--workdir", "--sshlogin", "--colsep", "--memfree", "--load",
               "--nice", "--halt", "--tagstring", "--env"),
  `xvfb-run` = c("-e", "-f", "-n", "-p", "-s", "-w", "--error-file", "--auth-file",
                 "--server-num", "--xauth-protocol", "--server-args", "--wait"),
  strace = c("-a", "-b", "-e", "-E", "-I", "-o", "-O", "-p", "-P", "-s", "-S", "-u", "-U", "-X",
             "--attach", "--argv0", "--columns", "--detach-on", "--env", "--interruptible",
             "--output", "--string-limit", "--summary-columns", "--summary-sort-by",
             "--summary-syscall-overhead", "--trace", "--trace-path", "--user"),
  ltrace = c("-a", "-A", "-D", "-e", "-F", "-l", "-n", "-o", "-p", "-s", "-u", "-w", "-x",
             "--align", "--config", "--debug", "--indent", "--library", "--output", "--where"),
  fakeroot = c("-l", "-f", "-s", "-i", "-b", "--lib", "--faked"),
  unshare = c("-S", "-G", "-R", "-w", "-l", "--setuid", "--setgid", "--root", "--wd",
              "--propagation", "--setgroups", "--map-user", "--map-users", "--map-group",
              "--map-groups", "--monotonic", "--boottime", "--load-interp"),
  numactl = c("-C", "-i", "-m", "-N", "-p", "-P", "-w", "--physcpubind", "--interleave",
              "--membind", "--cpunodebind", "--preferred", "--preferred-many",
              "--weighted-interleave"),
  prlimit = c("-p", "-o", "--pid", "--output"),
  `systemd-run` = c("-E", "-H", "-M", "-p", "-u", "--description", "--gid", "--host", "--machine",
                    "--nice", "--on-active", "--on-boot", "--on-calendar", "--on-startup",
                    "--on-unit-active", "--on-unit-inactive", "--path-property", "--property",
                    "--service-type", "--setenv", "--slice", "--socket-property",
                    "--timer-property", "--uid", "--unit", "--working-directory"),
  pkexec = c("-u", "--user"),
  su = c("-c", "-g", "-G", "-s", "-w", "--command", "--session-command", "--group",
         "--supp-group", "--shell", "--whitelist-environment"),
  runuser = c("-c", "-g", "-G", "-s", "-u", "-w", "--command", "--session-command", "--group",
              "--supp-group", "--shell", "--user", "--whitelist-environment"),
  git = c("-C", "-c", "--git-dir", "--work-tree", "--namespace", "--super-prefix",
          "--config-env", "--attr-source"), truncate = c("-s", "-r", "--size", "--reference"),
  # `-r file` gives touch its times: that file is only read.
  touch = c("-r", "-t", "-d", "-A", "--reference", "--date", "--time"),
  chmod = "--reference", chown = c("--reference", "--from"),
  install = c("-m", "-o", "-g", "-t", "-S", "--mode", "--owner", "--group", "--target-directory",
              "--suffix", "--strip-program"),
  cp = c("-t", "-S", "--target-directory", "--suffix", "--no-preserve", "--sparse"),
  mv = c("-t", "-S", "--target-directory", "--suffix"),
  ln = c("-t", "-S", "--target-directory", "--suffix"),
  scp = c("-c", "-D", "-F", "-i", "-J", "-l", "-o", "-P", "-S", "-X"),
  rsync = c("-e", "-f", "-B", "-M", "-T", "-@", "--rsh", "--filter", "--exclude", "--exclude-from",
            "--include", "--include-from", "--files-from", "--rsync-path", "--remote-option",
            "--temp-dir", "--backup-dir", "--suffix", "--partial-dir", "--compare-dest",
            "--copy-dest", "--link-dest", "--chmod", "--chown", "--usermap", "--groupmap",
            "--max-size", "--min-size", "--max-delete", "--max-alloc", "--block-size",
            "--modify-window", "--timeout", "--contimeout", "--bwlimit", "--port", "--address",
            "--sockopts", "--log-file", "--log-file-format", "--out-format", "--outbuf", "--info",
            "--debug", "--password-file", "--compress-level", "--zl", "--compress-choice", "--zc",
            "--skip-compress", "--checksum-choice", "--cc", "--checksum-seed", "--protocol",
            "--iconv", "--stop-after", "--stop-at", "--write-batch", "--only-write-batch",
            "--read-batch"))

# Commands that run the command given after their options, and how many
# words of their own some of them take first (the lock file of flock, the
# processors of taskset). ag_shell_commands() and
# ag_shell_writes_protected() both read this one list.
ag_shell_wrappers <- c("env", "nohup", "nice", "timeout", "stdbuf", "command", "builtin", "exec",
                       "xargs", "sudo", "doas", "time", "setsid", "ionice", "flock", "taskset",
                       "chrt", "busybox", "unbuffer", "chroot", "script", "caffeinate",
                       "watch", "arch", "xvfb-run", "strace", "ltrace", "fakeroot", "setarch",
                       "unshare", "numactl", "prlimit", "systemd-run", "pkexec", "runuser", "su",
                       "linux32", "linux64")
# Those that start a shell when they are given no command.
ag_shell_wrapper_shells <- c("script", "chroot", "su", "runuser", "unshare", "fakeroot", "setarch")
ag_shell_wrapper_operands <- c(timeout = 1L, flock = 1L, taskset = 1L, chrt = 1L, chroot = 1L,
                               script = 1L)

#' How many words `coproc` takes before its command: itself, and a name
#' when a group follows it (`coproc NAME { ...; }`)
#' @param w Words, `coproc` first.
#' @noRd
ag_shell_coproc <- function(w) {
  if (length(w) > 2L && w[3] %in% c("{", "if", "while", "until", "for", "case", "select")) 2L
  else 1L
}

#' The words of a wrapper in the order the readers take them
#'
#' `setarch x86_64 -R cmd` names the machine before its options: that word is
#' left out. `su` and `runuser` take options behind the user's name too
#' (`su user -c 'cmd'`): they come first here, and the user, the lone `-` and
#' the `--` are left out. What is left goes to the user's shell, as `sh file`,
#' or with `runuser -u user cmd` is the command itself.
#' @param verb The wrapper.
#' @param w The words after it.
#' @return A list: `at`, the places of the words to read, in order, and `sh`,
#'   how many of them come before the arguments of a shell, `NA` for none.
#' @noRd
ag_shell_wrapper_order <- function(verb, w) {
  at <- seq_along(w)
  if (verb == "setarch" && length(w) && !startsWith(w[1], "-")) at <- at[-1]
  if (!verb %in% c("su", "runuser")) return(list(at = at, sh = NA_integer_))
  takes <- ag_shell_opts_with_arg[[verb]]
  opts <- integer(0)
  rest <- integer(0)
  named <- FALSE
  j <- 1L
  while (j <= length(w)) {
    if (w[j] == "--") {
      rest <- c(rest, at[at > j])
      break
    }
    if (startsWith(w[j], "-") && nchar(w[j]) > 1L) {
      n <- if (ag_shell_opt_takes(w[j], takes)) 2L else 1L
      if (verb == "runuser" && grepl("^(-[flmpP]*u|--user)", w[j])) named <- TRUE
      opts <- c(opts, at[at >= j & at < j + n])
      j <- j + n
      # Behind `runuser -u user` the command starts at the first word that is
      # no option, and its own options follow.
      next
    }
    if (named) {
      rest <- at[at >= j]
      break
    }
    if (w[j] != "-") rest <- c(rest, j)
    j <- j + 1L
  }
  if (named) return(list(at = c(opts, rest), sh = NA_integer_))
  rest <- rest[-1]
  list(at = c(opts, rest), sh = if (length(rest)) length(opts) else NA_integer_)
}

#' The command string a wrapper's option carries, when a word is one:
#' `env -S`, `script -c`, `su -c` and `runuser -c`
#' @param verb The wrapper.
#' @param w Words, the option first.
#' @return As ag_shell_env_split().
#' @noRd
ag_shell_run_option <- function(verb, w) {
  if (verb == "env") return(ag_shell_env_split(w))
  none <- list(text = NA_character_, separate = FALSE)
  flags <- switch(verb, script = "^-[aefqr]*c", su = , runuser = "^-[flmpP]*c", return(none))
  a <- w[1]
  if (a %in% c("--command", "--session-command") || grepl(paste0(flags, "$"), a)) {
    return(list(text = if (length(w) > 1L) w[2] else "", separate = TRUE))
  }
  if (grepl("^--(session-)?command=", a)) return(list(text = sub("^[^=]*=", "", a), separate = FALSE))
  if (grepl(paste0(flags, "."), a)) return(list(text = sub(flags, "", a), separate = FALSE))
  none
}

#' The folder an option of `env`, `sudo` or `git` runs the command in
#'
#' `env -C dir`, `sudo -D dir`, `git -C dir` and the long forms, with the value
#' attached or in the next word, and last in a bundle (`-iC dir`). git changes
#' to its `--work-tree` as well before it writes files. The `-C` of sudo and
#' doas is something else.
#' @param verb The command.
#' @param w Words, the option first.
#' @param dyn Whether the shell expands each word.
#' @return `NULL` when the option names no folder, else a list: `dir`, and
#'   `dyn`, whether the shell expands it.
#' @noRd
ag_shell_run_folder <- function(verb, w, dyn) {
  letter <- switch(verb, env = , git = "C", sudo = "D", return(NULL))
  long <- if (verb == "git") "--work-tree" else "--chdir"
  a <- w[1]
  value <- NA_character_
  if (startsWith(a, paste0(long, "="))) {
    value <- substring(a, nchar(long) + 2L)
  } else if (grepl("^-[^-]", a)) {
    l <- strsplit(substring(a, 2L), "", fixed = TRUE)[[1]]
    at <- which(paste0("-", l) %in% ag_shell_opts_with_arg[[verb]])[1]
    if (is.na(at) || l[at] != letter) return(NULL)
    if (at < length(l)) value <- substring(a, at + 2L)
  } else if (a != long) {
    return(NULL)
  }
  if (!is.na(value)) return(list(dir = value, dyn = dyn[1]))
  if (length(w) > 1L) list(dir = w[2], dyn = dyn[2])
}

#' The command line a `parallel` call runs, and the words it is filled with
#'
#' GNU parallel joins the words before `:::` (or `--`, in the moreutils
#' version) and gives them to a shell, with each item in place of `{}`, or
#' after them when they hold none.
#' @param args The words after `parallel`.
#' @return A list: `text`, the command line, `""` when the commands
#'   themselves are the items; `items`, the words after the `:::`; and
#'   `folder`, the folder `--wd` runs them in, if given.
#' @noRd
ag_shell_parallel <- function(args) {
  takes <- ag_shell_opts_with_arg$parallel
  folder <- NULL
  while (length(args) && startsWith(args[1], "-") && args[1] != "--") {
    if (args[1] %in% c("--wd", "--workdir") && length(args) > 1L) folder <- args[2]
    if (grepl("^--(wd|workdir)=", args[1])) folder <- sub("^[^=]*=", "", args[1])
    args <- args[-seq_len(min(length(args), if (ag_shell_opt_takes(args[1], takes)) 2L else 1L))]
  }
  end <- which(args == "--" | grepl("^::::?\\+?$", args))[1]
  text <- paste(if (is.na(end)) args else args[seq_len(end - 1L)], collapse = " ")
  if (nzchar(text) && !grepl("{", text, fixed = TRUE)) text <- paste(text, "{}")
  list(text = text, items = if (is.na(end)) character(0) else args[-seq_len(end)], folder = folder)
}

#' Whether a command that a find runs on each file only reads it
#'
#' Read narrowly: `sed` with one script made of plain print, delete, quit
#' and substitute commands, given only the files found (`{}`). A sed script
#' can write a file (`w`) or run a command (`e`), so anything else counts as
#' a write, and so does a word left to the shell. perl always counts as one:
#' its patterns can hold code, and `-n` opens a name such as `cmd|` as a
#' command.
#' @param w,d The command's words, and whether each is left to the shell.
#' @noRd
ag_shell_exec_reads <- function(w, d) {
  # By its plain name: `./sed` is a file of the workspace.
  if (any(d) || !identical(w[1], "sed")) return(FALSE)
  a <- w[-1]
  opts <- cumsum(!startsWith(a, "-")) == 0L
  o <- a[opts]
  rest <- a[!opts]
  if (length(rest) < 2L || !all(rest[-1] == "{}")) return(FALSE)
  if (!all(grepl("^-[nEru]*e?$", o)) || any(grepl("e$", o[-length(o)]))) return(FALSE)
  # A `[` must close before the next `/`: sed takes a `/` in brackets as
  # text, which would shift where the command is read. A `]` that comes
  # first, also after a `^`, does not close them.
  part <- "([^/\\\\\n\\[]|\\\\.|\\[\\^?[^/\\[\\]\n^][^/\\[\\]\n]*\\])*"
  addr <- paste0("([0-9]+|\\$|/", part, "/)")
  one <- paste0("[ ]*(", addr, "([ ]*,[ ]*", addr, ")?)?[ ]*!?[ ]*([pdq=]|s/", part, "/", part,
                "/[gpI0-9]*)[ ]*")
  grepl(paste0("^", one, "(;", one, ")*;?$"), rest[1], perl = TRUE)
}

# The tests and options of find that take the word behind them.
ag_shell_find_takes <- c(
  "-name", "-iname", "-path", "-ipath", "-wholename", "-iwholename", "-regex", "-iregex", "-lname",
  "-ilname", "-type", "-xtype", "-newer", "-anewer", "-cnewer", "-samefile", "-inum", "-links", "-size",
  "-perm", "-user", "-group", "-uid", "-gid", "-mtime", "-mmin", "-atime", "-amin", "-ctime", "-cmin",
  "-used", "-fstype", "-context", "-maxdepth", "-mindepth", "-regextype", "-printf", "-fprint",
  "-fprint0", "-fls", "-flags")

#' A `-regex` of find as patterns for grepl()
#'
#' find matches the whole path. By default `\\(`, `\\)` and `\\|` group and a
#' plain `(` is itself; with some values of `-regextype` it is the other way
#' round. Both readings are given when they differ.
#' @noRd
ag_shell_find_regex <- function(x) {
  parts <- regmatches(x, gregexpr("\\[\\^?\\]?[^]]*\\]|\\\\.|.", x, perl = TRUE))[[1]]
  bare <- parts %in% c("(", ")", "|", "{", "}")
  escaped <- parts %in% c("\\(", "\\)", "\\|", "\\{", "\\}")
  parts[bare] <- paste0("\\", parts[bare])
  parts[escaped] <- substring(parts[escaped], 2L)
  paste0("^(", unique(c(x, paste(parts, collapse = ""))), ")$")
}

#' The actions of a find that a search by name leads to a given path
#'
#' Reads the expression as find does: `-o` splits it, a `!` turns a test
#' round, and a group is a test of its own. So a name counts for the actions
#' behind it that need it, and not where it is what the find leaves out
#' (`! \\( -name a -o -name b \\)`, `-path ./a -prune -o`).
#' @param args The words after `find`.
#' @param test A function of a name test and its value that says how it goes
#'   for the path, as four logicals: it may be true, it may be false, it
#'   names the path when true, and it names it when false.
#' @return Indices into `args` of `-delete` and of the `-exec` kinds.
#' @noRd
ag_shell_find_reach <- function(args, test) {
  n <- length(args)
  names8 <- ag_shell_find_takes[1:8]
  acts <- c("-delete", "-exec", "-execdir", "-ok", "-okdir")
  if (!any(args %in% names8) || !any(args %in% acts)) return(integer(0))
  got <- integer(0)
  i <- 1L
  yes <- c(TRUE, FALSE, FALSE, FALSE)
  open <- c(TRUE, TRUE, FALSE, FALSE)
  turn <- function(a) a[c(2L, 1L, 4L, 3L)]
  both <- function(a, b) c(a[1] && b[1], a[2] || b[2], a[3] || b[3], (a[2] && a[4]) || (b[2] && b[4]))
  either <- function(a, b) turn(both(turn(a), turn(b)))
  ors <- c("-o", "-or")
  expr <- function(so_far) {
    force(so_far)
    out <- NULL
    repeat {
      one <- chain(if (is.null(out)) so_far else both(so_far, turn(out)))
      out <- if (is.null(out)) one else either(out, one)
      if (i > n || !args[i] %in% c(ors, ",")) return(out)
      if (args[i] == ",") out <- NULL
      i <<- i + 1L
    }
  }
  chain <- function(so_far) {
    force(so_far)
    out <- yes
    while (i <= n && !args[i] %in% c(")", ors, ",")) {
      if (args[i] %in% c("-a", "-and")) i <<- i + 1L
      else {
        # Read before both(), which may not look at its second argument.
        one <- primary(both(so_far, out))
        out <- both(out, one)
      }
    }
    out
  }
  primary <- function(so_far) {
    force(so_far)
    turned <- FALSE
    while (i <= n && args[i] %in% c("!", "-not")) {
      turned <- !turned
      i <<- i + 1L
    }
    if (i > n) return(open)
    w <- args[i]
    at <- i
    i <<- i + 1L
    out <- open
    if (w == "(") {
      out <- expr(so_far)
      if (i <= n && args[i] == ")") i <<- i + 1L
    } else if (w %in% acts) {
      if (so_far[1] && so_far[3]) got <<- c(got, at)
      if (w == "-delete") return(if (turned) turn(yes) else yes)
      end <- which(args %in% c(";", "+", "\\;") & seq_len(n) > at)[1]
      i <<- if (is.na(end)) n + 1L else end + 1L
    } else if (w %in% c("-prune", "-print", "-print0", "-true")) {
      out <- yes
    } else if (w == "-false") {
      out <- turn(yes)
    } else if (w %in% ag_shell_find_takes) {
      if (w %in% names8 && at < n) out <- test(w, args[at + 1L])
      i <<- i + 1L
    }
    if (turned) turn(out) else out
  }
  # Groups too deep to follow: any name may lead to any action.
  if (sum(args == "(") > 100L) {
    named <- any(vapply(which(args %in% names8 & seq_len(n) < n),
                        function(k) test(args[k], args[k + 1L])[3], NA))
    return(if (named) which(args %in% acts) else integer(0))
  }
  while (i <= n) {
    expr(yes)
    i <- i + 1L
  }
  got
}

#' The commit `git checkout` or `git restore` takes files from, and the paths
#' they go to
#' @param sub `"checkout"` or `"restore"`.
#' @param args The words after git's own options, the subcommand first.
#' @return `NULL` when no commit is named, else a list of `commit` and `paths`.
#' @noRd
ag_shell_git_source <- function(sub, args) {
  args <- args[-1]
  dashes <- which(args == "--")[1]
  opt <- startsWith(args, "-") & (is.na(dashes) | seq_along(args) < dashes)
  if (sub == "restore") {
    split <- which(opt & (args %in% c("-s", "--source") | grepl("^-[SWqp]+s$", args)))
    split <- split[split < length(args)]
    commit <- c(args[split + 1L],
                sub("^(--source=|-[SWqp]*s)", "", grep("^(--source=|-[SWqp]*s.)", args[opt], value = TRUE)))
    if (!length(commit)) return(NULL)
    rest <- args[!opt & !seq_along(args) %in% (split + 1L)]
    return(list(commit = commit[length(commit)], paths = rest[rest != "--"]))
  }
  if (sub != "checkout") return(NULL)
  rest <- args[!opt]
  # Before a `--` stands the commit. Without one the first word is it when
  # more words follow, unless it can only be a path.
  if (rest[1] %in% c(NA, "--") || length(rest) < 2L || grepl("^[./:]|/$", rest[1])) return(NULL)
  list(commit = rest[1], paths = rest[-1][rest[-1] != "--"])
}

#' The operands of `sed`, `perl` and `ruby`, and whether an option gave the
#' script
#'
#' With no script in an option, the first operand is the script. The letters
#' of a bundle are read in turn: one that takes a value has the rest of the
#' word (`-es/a/b/`, `-i.bak`, and perl's `-pie`, a suffix `e`), or the next
#' word when nothing is left (`-ne 's/a/b/'`). `-E` is a flag to sed, more
#' code to perl and an encoding to ruby; `-f` gives a script to sed alone.
#' @param verb The command.
#' @param w The words after it.
#' @return A list: `at`, the places of the operands, and `script`.
#' @noRd
ag_shell_script_operands <- function(verb, w) {
  code <- switch(verb, sed = c("e", "f"), perl = c("e", "E"), "e")
  # Letters with a value of their own, in the word or the next one, and those
  # whose value is only ever in the word.
  value <- switch(verb, sed = character(0), perl = "I", c("E", "I", "r", "C", "X"))
  rest <- switch(verb, sed = c("i", "I"), perl = c("i", "M", "m", "F", "x", "C", "D", "V"),
                 c("i", "F", "x", "K", "T", "W"))
  at <- integer(0)
  script <- FALSE
  j <- 1L
  while (j <= length(w)) {
    a <- w[j]
    if (a == "--") {
      at <- c(at, seq_along(w)[seq_along(w) > j])
      break
    }
    if (!startsWith(a, "-") || a == "-") {
      # perl and ruby read no option behind the first operand.
      if (verb != "sed") {
        at <- seq.int(j, length(w))
        break
      }
      at <- c(at, j)
    } else if (startsWith(a, "--")) {
      # GNU sed takes a long option cut short, too.
      name <- sub("=.*$", "", a)
      if (verb == "sed" && ((nchar(name) > 2L && startsWith("--expression", name)) ||
                            (nchar(name) > 3L && startsWith("--file", name)))) {
        script <- TRUE
        if (name == a) j <- j + 1L
      }
    } else {
      l <- strsplit(substring(a, 2L), "", fixed = TRUE)[[1]]
      hit <- which(l %in% c(code, value, rest))[1]
      if (!is.na(hit)) {
        if (l[hit] %in% code) script <- TRUE
        if (hit == length(l) && !l[hit] %in% rest) j <- j + 1L
      }
    }
    j <- j + 1L
  }
  list(at = at, script = script)
}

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

#' The last step of a path, as text
#'
#' `basename()` cuts a word longer than the host's longest path and warns; a
#' command word may be longer than that. A name in `ag_shell_same` comes back
#' as the plain one (`grm` is `rm`).
#' @param x Words.
#' @noRd
ag_shell_base <- function(x) {
  if (any(grepl("/", x, fixed = TRUE))) x <- sub("^.*/", "", sub("/+$", "", x))
  at <- match(x, names(ag_shell_same))
  x[!is.na(at)] <- unname(ag_shell_same[at[!is.na(at)]])
  x
}

# The names Homebrew's coreutils, findutils and sed go by on a Mac.
ag_shell_same <- local({
  x <- c("env", "nohup", "nice", "timeout", "stdbuf", "xargs", "rm", "rmdir", "unlink", "shred",
         "truncate", "touch", "tee", "mv", "chmod", "chown", "cp", "ln", "install", "dd", "sed",
         "find")
  stats::setNames(x, paste0("g", x))
})

# One expansion the shell makes in a word: `${...}`, `$(...)`, backticks,
# `$name` or a special parameter.
ag_shell_expansion <- paste0("\\$\\{[^}]*\\}|\\$\\([^)]*\\)|`[^`]*`|",
                             "\\$[A-Za-z_][A-Za-z0-9_]*|\\$[0-9@*#?!$-]")

#' Whether a word names the standard input as a file (`/dev/stdin`,
#' `/dev/fd/0`, `/proc/self/fd/0`): a shell or `source` given one reads its
#' commands from there
#'
#' The name is read as the system reads it: upper case counts as lower (a
#' Mac does not tell `/DEV` from `/dev`), a doubled `/` and a `/./` step
#' count for nothing (`//dev/stdin`, `/dev/./stdin`, `/dev/fd//0`), each
#' `name/..` pair is taken out, however many there are, and steps up from
#' the working folder may reach the root (`../../dev/stdin`). A name with
#' `*`, `?` or `[` is a pattern the shell fills in, and is one when it can
#' match a spelling of the standard input (`/dev/stdi?`). On a line that
#' may change the working folder (`cd /dev`, `cd /dev/fd`), a relative name
#' is one when it is what is left of a spelling: `stdin`, `fd/0`, `0`,
#' `self/fd/0`.
#' @param x Words.
#' @param loose Whether each expansion in a word (`$x`, `$(...)`) may stand
#'   for any text.
#' @param rel Whether the line may change the working folder (see
#'   `ag_shell_moves`).
#' @noRd
ag_shell_is_stdin <- function(x, loose = FALSE, rel = FALSE) {
  if (!length(x)) return(logical(0))
  x <- tolower(x)
  if (loose) x <- gsub(ag_shell_expansion, "\001", x)
  out <- logical(length(x))
  # Only a name with `dev` or `proc` in it, or one the shell fills in, can
  # be one; after a change of folder, any relative name.
  for (k in which(grepl("dev|proc|[*?[\001]", x) | (rel & !startsWith(x, "/")))) {
    out[k] <- ag_shell_is_stdin_one(x[k], rel && !startsWith(x[k], "/"))
  }
  out
}

#' ag_shell_is_stdin() for one word, in lower case, with `\001` where an
#' expansion stood
#' @noRd
ag_shell_is_stdin_one <- function(x, rel = FALSE) {
  parts <- strsplit(x, "/", fixed = TRUE)[[1]]
  parts <- parts[nzchar(parts) & parts != "."]
  if (any(parts == "..")) {
    # A `..` takes back the step before it; one with no step before it
    # climbs from the working folder, which may be the root.
    keep <- character(length(parts))
    n <- 0L
    for (s in parts) {
      if (s != "..") {
        n <- n + 1L
        keep[n] <- s
      } else if (n > 0L) {
        n <- n - 1L
      }
    }
    parts <- keep[seq_len(n)]
  }
  y <- paste(parts, collapse = "/")
  if (!grepl("[*?[\001]", y)) {
    return(grepl("^dev/(stdin|fd/[0-9]+)$|^proc/[^/]+/fd/[0-9]+$", y) ||
             (rel && grepl("^(stdin|[0-9]+|([^/]+/)?fd/[0-9]+)$", y)))
  }
  # A pattern: read as a regular expression and tried on each spelling.
  # More than fourteen characters that must each match one cannot fit.
  y <- gsub("\001+", "\001", gsub("\\*+", "*", y))
  ch <- strsplit(y, "", fixed = TRUE)[[1]]
  rx <- character(length(ch))
  need <- 0L
  i <- 1L
  while (i <= length(ch)) {
    c1 <- ch[i]
    if (c1 == "*") {
      rx[i] <- "[^/]*"
    } else if (c1 == "\001") {
      rx[i] <- ".*"
    } else {
      need <- need + 1L
      if (need > 14L) return(FALSE)
      close <- if (c1 == "[") match("]", ch[-seq_len(i + 1L)]) + i + 1L else NA_integer_
      if (c1 == "?") {
        rx[i] <- "[^/]"
      } else if (!is.na(close)) {
        set <- paste(ch[(i + 1L):(close - 1L)], collapse = "")
        rx[i] <- paste0("[", sub("^!", "^", gsub("\\\\", "\\\\\\\\", set)), "]")
        i <- close
      } else {
        rx[i] <- if (grepl("[A-Za-z0-9_/]", c1)) c1 else paste0("\\", c1)
      }
    }
    i <- i + 1L
  }
  rx <- paste0("^", paste(rx, collapse = ""), "$")
  spellings <- c("dev/stdin", paste0("dev/fd/", 0:9), paste0("proc/self/fd/", 0:9))
  if (rel) spellings <- c(spellings, "stdin", paste0("fd/", 0:9), 0:9, paste0("self/fd/", 0:9))
  # A set the reader cannot follow is taken to match.
  tryCatch(any(grepl(rx, spellings, perl = TRUE)), error = function(e) TRUE,
           warning = function(w) TRUE)
}

#' Words with the expansions of variables taken out (`$x`, `${x}`, `$(...)`,
#' backticks): what is left when each comes to nothing
#' @param x Words.
#' @noRd
ag_shell_bare <- function(x) {
  gsub(ag_shell_expansion, "", x)
}

#' The variables a list of commands sets
#'
#' @param cmds `ag_shell_parse()$cmds`.
#' @param vars The variables known from the command these are nested in.
#' @return A list of the values given to each name (an assignment, or the
#'   list of a `for name in`, with `""` added). Three more entries tell what
#'   a word that is nothing but one variable holds. `" known"` has, by name,
#'   the values written out for it; `NA` stands for a value that is not
#'   known (the shell builds it, it is added with `+=`, or the assignment
#'   stands before a command and so does not reach that command's own
#'   words). `" sure"` has, by name, the place of the first command that
#'   sets it for sure to a value that is not empty (see `seq` in
#'   ag_shell_parse()). `" loops"` has, by command, the variables of the
#'   `for` loops whose body the command stands in.
#' @noRd
ag_shell_assigned <- function(cmds, vars = list()) {
  assigned <- vars
  known <- vars[[" known"]] %ag||% list()
  sure <- list()
  loops <- vector("list", length(cmds))
  open <- character(0)   # open loops: the variable of a `for`, or ""
  setters <- c("export", "declare", "typeset", "readonly", "local")
  lead <- c("do", "then", "else", "elif", "{", "!", "time")
  for (k in seq_along(cmds)) {
    cm <- cmds[[k]]
    w <- cm$words
    if (!length(w)) next
    plain_word <- !cm$dyn & !(cm$quoted %ag||% FALSE)
    head <- which(!(plain_word & w %in% lead))[1]
    first <- if (!is.na(head) && plain_word[head]) w[head] else ""
    if (first == "done" && length(open)) open <- open[-length(open)]
    if (length(open)) loops[[k]] <- open[nzchar(open)]
    is_set <- grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w)
    alone <- all(is_set[-1]) && (is_set[1] || w[1] %in% setters)
    for (j in which(is_set)) {
      m <- regmatches(w[j], regexec("^([A-Za-z_][A-Za-z0-9_]*)(\\+?)=(.*)$", w[j]))[[1]]
      assigned[[m[2]]] <- c(assigned[[m[2]]], m[4])
      plain <- alone && !cm$dyn[j] && !nzchar(m[3]) && !grepl("[$`]", m[4])
      known[[m[2]]] <- c(known[[m[2]]], if (plain) m[4] else NA_character_)
      if (plain && nzchar(m[4]) && isTRUE(cm$seq) && is.null(sure[[m[2]]])) sure[[m[2]]] <- k
    }
    if (first %in% c("for", "select", "while", "until")) {
      name <- ""
      if (first == "for" && head + 2L <= length(w) && w[head + 2L] == "in") {
        at <- seq_along(w) > head + 2L
        name <- w[head + 1L]
        plain <- any(at) && !any(cm$dyn[at] | cm$brace[at]) && !any(grepl("[$`]", w[at]))
        known[[name]] <- c(known[[name]], if (plain) w[at] else NA_character_)
      }
      open <- c(open, name)
    }
    for (j in which(w == "for")) {
      if (j + 2L <= length(w) && w[j + 2L] == "in") {
        assigned[[w[j + 1L]]] <- c(assigned[[w[j + 1L]]], w[-seq_len(j + 2L)], "")
        # A `for` that is not the command's first word is not followed.
        if (j != head || !plain_word[j]) known[[w[j + 1L]]] <- NA_character_
      }
    }
  }
  assigned[[" known"]] <- known
  assigned[[" sure"]] <- sure
  assigned[[" loops"]] <- loops
  assigned
}

#' The values a word that is nothing but one variable is known to have
#'
#' Known when every assignment of the variable on the line gives it a
#' written-out value, and the line says nothing else about the name that
#' could set it (see ag_shell_only_set()).
#' @param w One word (`$x` or `${x}`).
#' @param assigned From ag_shell_assigned().
#' @param work The line's state (see ag_shell_work()).
#' @param at The place of the command the word stands in, if known.
#' @return The values, or NULL when the word is something else or a value
#'   is not known. The attribute `sure` says the variable is set by then,
#'   to a value that is not empty: by an assignment that runs for sure
#'   before the command, or by the `for` loop the command stands in.
#' @noRd
ag_shell_var_values <- function(w, assigned, work, at = NA_integer_) {
  if (!grepl("^\\$([A-Za-z_][A-Za-z0-9_]*|\\{[A-Za-z_][A-Za-z0-9_]*\\})$", w)) return(NULL)
  name <- gsub("[${}]", "", w)
  v <- assigned[[" known"]][[name]]
  if (is.null(v) || anyNA(v) || !ag_shell_only_set(name, work)) return(NULL)
  v <- unique(v)
  first <- assigned[[" sure"]][[name]]
  attr(v, "sure") <- !is.na(at) && all(nzchar(v)) &&
    ((!is.null(first) && first < at) || name %in% assigned[[" loops"]][at][[1]])
  v
}

#' Count the places a pattern matches in the line
#' @noRd
ag_shell_count <- function(pat, x) {
  m <- gregexpr(pat, x, perl = TRUE)[[1]]
  if (m[1] < 0L) 0L else length(m)
}

#' Whether the words of the line may spell a variable's name that is not
#' written out: an `eval`, or a command that sets or unsets a variable
#' whose name the shell builds (`export $n=...`, `printf -v "$n"`)
#' @param work The line's state (see ag_shell_work()).
#' @noRd
ag_shell_names_built <- function(work) {
  if (is.null(work$evals)) {
    setters <- paste0("(read|declare|typeset|local|readonly|export|getopts|mapfile|readarray|",
                      "let|unset)")
    work$evals <- grepl(paste0("(?<![A-Za-z0-9_])(eval|", setters,
                               "[ \t]([^;&|\n]*[ \t])?[A-Za-z0-9_]*[$`]|",
                               "printf[ \t]+-v[ \t]*[A-Za-z0-9_]*[$`])"),
                        work$line %ag||% "", perl = TRUE)
  }
  work$evals
}

#' Whether the line sets a variable only by plain assignment or `for`
#'
#' True when every mention of the name is `$x`, `${x}`, `x=...` or `for x
#' in`. Any other mention may set or unset it (`read x`, `unset x`,
#' `printf -v x`, `${x:=...}`, `x+=`).
#' @param name A variable's name.
#' @param work The line's state (see ag_shell_work()).
#' @noRd
ag_shell_only_set <- function(name, work) {
  if (ag_shell_names_built(work)) return(FALSE)
  key <- paste("set", name)
  if (is.null(work$mentions[[key]])) {
    line <- work$line %ag||% ""
    reads <- paste0("\\$", name, "(?![A-Za-z0-9_])|\\$\\{", name, "\\}|",
                    "(?<![A-Za-z0-9_$])", name, "=|",
                    "(?<![A-Za-z0-9_])for[ \t]+", name, "[ \t]+in(?![A-Za-z0-9_])")
    work$mentions[[key]] <-
      ag_shell_count(paste0("(?<![A-Za-z0-9_])", name, "(?![A-Za-z0-9_])"), line) ==
      ag_shell_count(reads, line)
  }
  work$mentions[[key]]
}

#' Whether a variable can only come from outside the line: the line reads
#' it and says nothing else about it
#'
#' Such a value is not one the line chose. Any mention of the name that is
#' not `$x`, `${x}` or `${x:-word}` (or `+`, `?`) may set it (`read x`, `printf -v x`, `${x:=...}`,
#' `for x`), and so may an `eval` or a command given a name the shell
#' builds (`export $n=...`), which may spell any name.
#' @param name A variable's name.
#' @param work The line's state (see ag_shell_work()).
#' @noRd
ag_shell_from_env <- function(name, work) {
  if (ag_shell_names_built(work)) return(FALSE)
  # Find names that occur outside a plain $name once per line. When
  # thousands of different variables occur, scanning for each in turn
  # costs more than parsing the commands. Check braced forms below.
  if (is.null(work$other_names)) {
    line <- work$line %ag||% ""
    pos <- gregexpr("(?<![A-Za-z0-9_$])[A-Za-z_][A-Za-z0-9_]*", line, perl = TRUE)
    work$other_names <- unique(regmatches(line, pos)[[1]])
  }
  if (!name %in% work$other_names) return(TRUE)
  key <- paste("env", name)
  if (is.null(work$mentions[[key]])) {
    line <- work$line %ag||% ""
    work$mentions[[key]] <-
      ag_shell_count(paste0("(?<![A-Za-z0-9_])", name, "(?![A-Za-z0-9_])"), line) ==
      ag_shell_count(paste0("\\$", name, "(?![A-Za-z0-9_])|\\$\\{", name, "(\\}|:?[-+?])"), line)
  }
  work$mentions[[key]]
}

#' How a word the shell expands may come out, where a shell looks for its
#' options and its script
#'
#' @param w One word that holds an expansion.
#' @param quoted Whether the word held a quote (so it stays one word, and
#'   is a word even when empty).
#' @param assigned From ag_shell_assigned().
#' @param work The line's state (see ag_shell_work()).
#' @param at The place of the command the word stands in, if known.
#' @return `"plain"`: a word that is not empty, no option and no spelling of
#'   the standard input (every variable in it is set on the line to such a
#'   value, or comes from outside the line and cannot give an option).
#'   `"vanish"`: such a word that may also come to no word at all, being
#'   nothing but variables, not quoted, and not set for sure by then.
#'   `"unknown"`: anything else.
#' @noRd
ag_shell_word_kind <- function(w, quoted, assigned, work, at = NA_integer_) {
  # A single variable from the environment has no literal part. Only an
  # unquoted expansion can disappear from the argument list.
  if (grepl("^\\$[A-Za-z_][A-Za-z0-9_]*$", w)) {
    name <- substring(w, 2L)
    if (is.null(assigned[[" known"]][[name]]) && ag_shell_from_env(name, work)) {
      return(if (quoted) "plain" else "vanish")
    }
  }
  bare <- ag_shell_bare(w)
  rel <- isTRUE(work$moved)
  if (grepl("^[-+]", bare)) return("unknown")
  refs <- regmatches(w, gregexpr(ag_shell_expansion, w))[[1]]
  if (!length(refs) || grepl("[$`]", bare)) return("unknown")
  # `${x:-word}` with `x` from outside the line: that value, or the word.
  m <- regmatches(w, regexec("^\\$\\{([A-Za-z_][A-Za-z0-9_]*):?-([^$`{}]*)\\}$", w))[[1]]
  if (length(m) && ag_shell_from_env(m[2], work)) {
    ok <- nzchar(m[3]) && !grepl("^[-+]", m[3]) && !ag_shell_is_stdin(m[3], rel = rel) &&
      (quoted || !grepl("[ \t\n]", m[3]))
    return(if (ok) "plain" else "unknown")
  }
  simple <- grepl("^\\$([A-Za-z_][A-Za-z0-9_]*|\\{[A-Za-z_][A-Za-z0-9_]*\\})$", refs)
  if (all(simple)) {
    vals <- lapply(refs, ag_shell_var_values, assigned = assigned, work = work, at = at)
    if (!any(vapply(vals, is.null, NA))) {
      sure <- all(vapply(vals, function(v) isTRUE(attr(v, "sure")), NA))
      if (length(refs) > 1L && any(lengths(vals) > 1L)) return("unknown")
      s <- w
      if (length(refs) == 1L) {
        s <- vapply(vals[[1]], function(v) sub(refs, v, w, fixed = TRUE), "")
      } else {
        for (k in seq_along(refs)) s <- sub(refs[k], vals[[k]], s, fixed = TRUE)
      }
      ok <- all(nzchar(s)) && !any(grepl("^[-+]", s)) && !any(ag_shell_is_stdin(s, rel = rel)) &&
        (quoted || !any(grepl("[ \t\n]", s)))
      if (!ok) return("unknown")
      return(if (quoted || nzchar(bare) || sure) "plain" else "vanish")
    }
    outside <- vapply(gsub("[${}]", "", refs), ag_shell_from_env, NA, work = work)
    if (all(outside | !vapply(vals, is.null, NA))) {
      if (any(ag_shell_is_stdin(bare, rel = rel))) return("unknown")
      return(if (quoted || nzchar(bare)) "plain" else "vanish")
    }
    return("unknown")
  }
  # A substitution, a `${x:-word}` or a positional parameter may give any
  # text. Kept whole by quotes, with text beside it that no option holds,
  # the word is a name all the same.
  named <- quoted && grepl("[^A-Za-z+-]", bare) && !grepl("\\$[@*]|\\[[@*]\\]", w) &&
    !any(ag_shell_is_stdin(w, loose = TRUE, rel = rel))
  if (named) "plain" else "unknown"
}

#' The words a word with braces outside quotes comes out as
#'
#' Comma lists (`{a,b}`), ranges (`{1..3}`, `{a..c}`) and braces inside
#' braces, as bash and zsh expand them.
#' @param w One word.
#' @param max The most words to give.
#' @return The words, or NULL when there are more than `max` or the braces
#'   nest deeper than 20.
#' @noRd
ag_shell_braces <- function(w, max = 64L) {
  ch <- strsplit(w, "", fixed = TRUE)[[1]]
  n <- length(ch)
  pair <- integer(n)
  open <- integer(0)
  for (i in which(ch == "{" | ch == "}")) {
    if (ch[i] == "{") {
      open <- c(open, i)
      if (length(open) > 20L) return(NULL)
    } else if (length(open)) {
      pair[open[length(open)]] <- i
      open <- open[-length(open)]
    }
  }
  range <- function(x) {
    m <- regmatches(x, regexec("^(-?[0-9]+)\\.\\.(-?[0-9]+)(\\.\\.-?[0-9]+)?$", x))[[1]]
    if (length(m)) {
      a <- suppressWarnings(as.numeric(m[2:3]))
      if (anyNA(a) || abs(a[2] - a[1]) >= max) return(NULL)
      v <- seq(a[1], a[2])
      width <- if (any(grepl("^-?0[0-9]", m[2:3]))) max(nchar(m[2:3])) else 0L
      # A step leaves some out; all are judged.
      padded <- if (width > 0L) formatC(v, width = width, flag = "0", format = "d")
      return(unique(c(as.character(v), padded)))
    }
    m <- regmatches(x, regexec("^([A-Za-z])\\.\\.([A-Za-z])(\\.\\.-?[0-9]+)?$", x))[[1]]
    if (length(m)) return(intToUtf8(seq(utf8ToInt(m[2]), utf8ToInt(m[3])), multiple = TRUE))
    NA
  }
  expand <- function(lo, hi) {
    out <- ""
    i <- lo
    while (i <= hi) {
      j <- if (ch[i] == "{") pair[i] else 0L
      alts <- NA
      if (j > 0L && j <= hi) {
        # The commas of this pair, those of pairs inside it left out.
        cuts <- integer(0)
        k <- i + 1L
        while (k < j) {
          if (ch[k] == "{" && pair[k] > 0L) k <- pair[k]
          else if (ch[k] == ",") cuts <- c(cuts, k)
          k <- k + 1L
        }
        if (length(cuts)) {
          from <- c(i, cuts) + 1L
          to <- c(cuts, j) - 1L
          alts <- character(0)
          for (s in seq_along(from)) {
            one <- if (from[s] > to[s]) "" else expand(from[s], to[s])
            if (is.null(one)) return(NULL)
            alts <- c(alts, one)
            if (length(alts) > max) return(NULL)
          }
        } else if (j > i + 1L) {
          alts <- range(paste(ch[(i + 1L):(j - 1L)], collapse = ""))
          if (is.null(alts)) return(NULL)
        }
      }
      if (length(alts) == 1L && is.na(alts)) {
        # No expansion starts here: the text up to the next `{` is itself.
        e <- i + 1L
        while (e <= hi && ch[e] != "{") e <- e + 1L
        out <- paste0(out, paste(ch[i:(e - 1L)], collapse = ""))
        i <- e
      } else {
        out <- as.vector(outer(out, alts, paste0))
        if (length(out) > max) return(NULL)
        i <- j + 1L
      }
    }
    out
  }
  if (!n) return(w)
  expand(1L, n)
}

#' Words with each one that holds braces outside quotes replaced by what
#' the shell makes of it
#' @param w,d,b,q Words, and whether each is left to the shell, holds
#'   braces outside quotes, and held a quote.
#' @param work The line's state (see ag_shell_work()); `braces` is how many
#'   words may still be made on this line.
#' @return A list of `w`, `d`, `b` and `q` (`b` now `FALSE` throughout),
#'   and `many`, the words that came to more words than are written out;
#'   those are left as they were.
#' @noRd
ag_shell_brace_words <- function(w, d, b, q, work) {
  if (!any(b)) return(list(w = w, d = d, b = b, q = q, many = character(0)))
  made <- lapply(seq_along(w), function(k) {
    if (!b[k]) return(w[k])
    if (work$braces < 0L) return(NULL)
    e <- ag_shell_braces(w[k])
    work$braces <- work$braces - length(e)
    e
  })
  lost <- vapply(made, is.null, NA)
  made[lost] <- as.list(w[lost])
  times <- lengths(made)
  list(w = unlist(made), d = rep(d, times), b = rep(FALSE, sum(times)), q = rep(q, times),
       many = w[lost])
}

#' Whether a word built by brace expansion may come out as an option
#'
#' `{-c,'cmd'}`, `-c{,}` and `-{c,x}` each give a word that starts with `-`.
#' The test is on the safe side: a `-` at the start of the word or right
#' after a `{`, a `,` or a `}`, or an expansion anywhere in the word
#' (`{$x,}` with `x=-exec`).
#' @param w Words.
#' @param b Whether each holds braces outside quotes (see ag_shell_parse()).
#' @noRd
ag_shell_brace_option <- function(w, b) {
  b & (grepl("(^|[{},])-", ag_shell_bare(w)) | grepl("[$`]", w))
}

#' The worse of two readings of `BASH_ENV` or `ENV` (see
#' ag_shell_env_script()): two variables may both be set, and the one that
#' is not read counts
#' @noRd
ag_shell_env_worse <- function(a, b) {
  rank <- c("none", "file", "stdin", "unread")
  rank[max(match(a, rank), match(b, rank))]
}

#' What an assignment of `BASH_ENV` or `ENV` names
#'
#' bash runs the file `BASH_ENV` names before a script or a `-c` string, and
#' a shell started for a person runs the file `ENV` names. `ENV` is a
#' common name for other things, so it counts only on a line that names a
#' shell at all.
#' @param w Words that may be assignments.
#' @param d Whether each holds an unresolved `$` or backtick.
#' @param shell Whether the line names a shell (see ag_shell_work()).
#' @param rel Whether the line may change the working folder, as in
#'   ag_shell_is_stdin().
#' @return `"none"` when no word sets either, `"file"` for a file by name,
#'   `"stdin"` for a spelling of the standard input and `"unread"` for a
#'   value the shell builds (an expansion, braces, `+=`).
#' @noRd
ag_shell_env_script <- function(w, d, shell = TRUE, rel = FALSE) {
  at <- grepl(if (shell) "^(BASH_ENV|ENV)\\+?=" else "^BASH_ENV\\+?=", w)
  if (!any(at)) return("none")
  v <- sub("^[^=]*=", "", w[at])
  if (any(d[at] | grepl("[$`<{]", v) | grepl("^[A-Z_]+\\+=", w[at]))) return("unread")
  if (any(ag_shell_is_stdin(v, rel = rel))) return("stdin")
  if (any(nzchar(v))) "file" else "none"
}

#' Whether a parsed command takes its standard input from a file by name,
#' `cmd < file`: a shell with no script then reads that file, as it would a
#' script given as an operand
#'
#' Every redirection of the standard input counts, since the last one is
#' what the command reads (`sh < f <&3` reads descriptor 3): each must be a
#' `<` from a name that is written out and is no spelling of the standard
#' input. A descriptor other than the standard input (`3< file`) is not it.
#' @param cm One entry of `ag_shell_parse()$cmds`.
#' @param rel Whether the line may change the working folder, as in
#'   ag_shell_is_stdin().
#' @noRd
ag_shell_reads_file <- function(cm, rel = FALSE) {
  if (!length(cm$redirs)) return(FALSE)
  dyn <- cm$redir_dyn %ag||% logical(0)
  fd <- cm$redir_fd %ag||% character(0)
  ops <- vapply(cm$redirs, `[`, "", 1L)
  at <- which(ops %in% c("<", "<&", "<>") & (fd %in% c("", "0"))[seq_along(ops)])
  if (!length(at)) return(FALSE)
  all(vapply(at, function(k) {
    r <- cm$redirs[[k]]
    r[1] == "<" && !isTRUE(dyn[k]) && !ag_shell_is_stdin(r[2], rel = rel) && !grepl("[$`]", r[2])
  }, logical(1)))
}

# Primaries of find that take no value: a word after one of them is not
# its value.
ag_shell_find_bare <- c("-print", "-print0", "-delete", "-prune", "-quit", "-ls", "-depth",
                        "-empty", "-o", "-or", "-a", "-and", "-not", "-nouser", "-nogroup",
                        "-mount", "-xdev", "-follow", "-daystart", "-noleaf", "-true",
                        "-false", "-readable", "-writable", "-executable", "-d", "-E", "-H",
                        "-L", "-P", "-X", "-s", "-x", "-nowarn", "-warn")

#' The words of a find as far as the line tells what its variables hold
#'
#' A word that is one variable given one written-out value on the line is
#' replaced by that value, split at blanks when the word was not quoted
#' (`x='-exec rm'; find . $x a ';'`). The text an `xargs -I` replaces is
#' written as an expansion that stays one word.
#' @param args,adyn,ab,aq The words given to find, and whether each is
#'   left to the shell, holds braces outside quotes, and held a quote.
#' @param assigned From ag_shell_assigned().
#' @param token The texts an xargs before the find replaces, if any.
#' @param work The line's state (see ag_shell_work()).
#' @return A list of `args`, `adyn`, `ab` and `aq`, and `loose`: whether a
#'   word may give find an `-exec` and its command that the reader cannot
#'   follow. That is a word that is nothing but an expansion, not quoted
#'   (so the shell may split it into several words), not set as above and
#'   not from outside the line, standing among find's tests where it is
#'   neither the value of the test before it nor a word of a written-out
#'   `-exec` command.
#' @noRd
ag_shell_find_words <- function(args, adyn, ab, aq, assigned, token, work) {
  for (tk in token[nzchar(token)]) {
    at <- grepl(tk, args, fixed = TRUE)
    args[at] <- gsub(tk, "${found}", args[at], fixed = TRUE)
    adyn <- adyn | at
    aq <- aq | at
  }
  whole <- adyn & !nzchar(ag_shell_bare(args))
  if (!any(whole)) return(list(args = args, adyn = adyn, ab = ab, aq = aq, loose = FALSE))
  n <- length(args)
  at <- seq_len(n)
  lit <- !adyn
  # Among the tests: after the first written-out word that starts one.
  tests <- cumsum(lit & grepl("^[-(!]", args)) > 0L
  prev <- c("", args[-n])[at]
  value <- c(FALSE, lit[-n])[at] & startsWith(prev, "-") & !prev %in% ag_shell_find_bare
  # Inside a written-out `-exec`: after it and before its `;` or `+`.
  execs <- cummax(ifelse(lit & args %in% c("-exec", "-execdir", "-ok", "-okdir"), at, 0L))
  ends <- cummax(ifelse(args %in% c(";", "+", "\\;"), at, 0L))
  inside <- c(0L, execs[-n])[at] > c(0L, ends[-n])[at]
  loose <- FALSE
  for (k in which(whole & !aq & tests & !value & !inside)) {
    if (!is.null(ag_shell_var_values(args[k], assigned, work))) next
    refs <- regmatches(args[k], gregexpr(ag_shell_expansion, args[k]))[[1]]
    simple <- grepl("^\\$([A-Za-z_][A-Za-z0-9_]*|\\{[A-Za-z_][A-Za-z0-9_]*\\})$", refs)
    if (!all(simple) ||
        !all(vapply(gsub("[${}]", "", refs), ag_shell_from_env, NA, work = work))) {
      loose <- TRUE
      break
    }
  }
  # The one value written out for a variable is put in its place, also
  # where the line may set it some other way as well: the words are then
  # read both ways.
  vals <- lapply(at, function(k) {
    one <- whole[k] && args[k] != "${found}" &&
      grepl("^\\$([A-Za-z_][A-Za-z0-9_]*|\\{[A-Za-z_][A-Za-z0-9_]*\\})$", args[k])
    v <- if (one) unique(assigned[[" known"]][[gsub("[${}]", "", args[k])]])
    if (length(v) != 1L || is.na(v)) return(NULL)
    if (aq[k]) return(v)
    v <- strsplit(v, "[ \t\n]+")[[1]]
    v[nzchar(v)]
  })
  set <- !vapply(vals, is.null, NA)
  if (any(set)) {
    made <- lapply(at, function(k) if (set[k]) vals[[k]] else args[k])
    times <- lengths(made)
    args <- unlist(made) %ag||% character(0)
    adyn <- rep(adyn & !set, times)
    ab <- rep(ab & !set, times)
    aq <- rep(aq, times)
  }
  list(args = args, adyn = adyn, ab = ab, aq = aq, loose = loose)
}

#' Where the `-exec`, `-execdir`, `-ok` and `-okdir` of a find stand
#'
#' The words are compared with the expansions of variables taken out, so
#' `-exec$x` is one, and so is a word that an expansion may complete
#' (`-ex$e`, `${x}ec`, `-$e`). A word that is nothing but an expansion may be
#' one too (`x=-exec; find . $x sh -c 'cmd' ';'`): it is taken for one when
#' the word after it is no option and a `;` or `+` comes later, unless it is
#' an argument of a written-out `-exec` command that ends in `{}` and the
#' terminator (`-exec grep "$pat" {} +`). At most four such words are
#' followed.
#' @param args The words given to find.
#' @param adyn Whether each holds an unresolved `$` or backtick.
#' @return Indices into `args`, with the attribute `many` when more words
#'   than are followed may be one.
#' @noRd
ag_shell_find_execs <- function(args, adyn) {
  n <- length(args)
  if (!n) return(integer(0))
  names4 <- c("-exec", "-execdir", "-ok", "-okdir")
  bare <- ifelse(adyn, ag_shell_bare(args), args)
  is_exec <- bare %in% names4
  # A word partly written: each expansion may be any text.
  for (k in which(adyn & !is_exec & nzchar(bare) & nchar(bare) <= 8L)) {
    rx <- gsub("([^A-Za-z0-9_\001])", "\\\\\\1", gsub(ag_shell_expansion, "\001", args[k]))
    is_exec[k] <- any(grepl(paste0("^", gsub("\001", ".*", rx, fixed = TRUE), "$"), names4,
                            perl = TRUE))
  }
  ends <- args %in% c(";", "+", "\\;")
  at <- seq_len(n)
  nxt <- c(args[-1], "")
  nxt2 <- c(args[-(1:2)], "", "")[at]
  last_end <- if (any(ends)) max(which(ends)) else 0L
  maybe <- adyn & !nzchar(bare) & at < n & !grepl("^[-(!)]", nxt) & at < last_end - 1L
  if (any(maybe)) {
    last_exec <- cummax(ifelse(!adyn & args %in% names4, at, 0L))
    seen_end <- cummax(ifelse(ends, at, 0L))
    inside <- c(0L, last_exec[-n])[at] > c(0L, seen_end[-n])[at]
    maybe <- maybe & !(inside & nxt == "{}" & nxt2 %in% c(";", "+", "\\;"))
  }
  built <- adyn & is_exec
  cand <- maybe | built
  many <- sum(cand) > 4L
  if (many) {
    drop <- which(cand)[-(1:4)]
    maybe[drop] <- FALSE
    is_exec[drop] <- FALSE
  }
  out <- which(is_exec | maybe)
  # The words read again for each position: bounded, so a line of many
  # unterminated positions stays linear.
  if (length(out) > 4L) {
    end_at <- rev(cummin(rev(ifelse(ends, at, n + 1L))))
    span <- end_at[out] - out
    keep <- cumsum(span) <= max(4096L, 2L * n)
    if (!all(keep)) {
      out <- out[keep]
      many <- TRUE
    }
  }
  if (many) attr(out, "many") <- TRUE
  out
}

#' The program of an awk call
#' @param args The words given to awk.
#' @return The first operand; `NA` when the program is a file (`-f file`);
#'   `""` when the call carries none.
#' @noRd
ag_shell_awk_program <- function(args) {
  i <- 1L
  while (i <= length(args)) {
    a <- args[i]
    if (a %in% c("-f", "--file") || grepl("^(-f.|--file=)", a)) return(NA_character_)
    if (a == "--") return(if (i < length(args)) args[i + 1L] else "")
    if (a %in% c("-F", "-v", "--field-separator", "--assign")) i <- i + 2L
    else if (startsWith(a, "-") && nchar(a) > 1L) i <- i + 1L
    else return(a)
  }
  ""
}

#' Whether xargs gives an awk call its program: the call carries none, so
#' the program is among the words xargs reads, or the program holds the
#' text xargs replaces
#' @param args The words given to awk.
#' @param token The texts xargs replaces, if any.
#' @return `"none"`, `"read"` (the program is read by xargs) or `"pasted"`.
#' @noRd
ag_shell_awk_fed <- function(args, token) {
  prog <- ag_shell_awk_program(args)
  if (is.na(prog)) return("none")
  if (!nzchar(prog)) return("read")
  for (tk in token[nzchar(token)]) if (grepl(tk, prog, fixed = TRUE)) return("pasted")
  "none"
}

#' The text xargs replaces with each item it reads, when an option sets one
#'
#' `-I` and `-J` may close a bundle of other letters (`-tI {}`) and may
#' carry the text attached (`-tI{}`).
#' @param w Words, the option first.
#' @return The text (`{}` unless given), or `NA` when the first word is not
#'   such an option. With `-J`, which puts every word read in place of the
#'   text and not one item, the attribute `all` is set.
#' @noRd
ag_shell_xargs_token <- function(w) {
  a <- w[1]
  tk <- NA_character_
  if (grepl("^-[0-9A-Za-z]*[IJ]$", a)) {
    tk <- if (length(w) > 1L) w[2] else "{}"
  } else if (grepl("^-[0-9A-Za-z]*?[IJ].", a, perl = TRUE)) {
    tk <- sub("^-[0-9A-Za-z]*?[IJ]", "", a, perl = TRUE)
  } else if (a %in% c("-i", "--replace")) {
    tk <- "{}"
  } else if (grepl("^-i.", a)) {
    tk <- substring(a, 3L)
  } else if (startsWith(a, "--replace=")) {
    tk <- sub("^[^=]*=", "", a)
  }
  if (!is.na(tk) && grepl("^-[0-9A-Za-z]*?J", a, perl = TRUE) &&
      !grepl("^-[0-9A-Za-z]*?I", sub("J.*$", "", a), perl = TRUE)) attr(tk, "all") <- TRUE
  tk
}

#' What a shell (`sh`, `bash` and the like) runs, from its arguments
#'
#' Options are read up to the first operand: `-c` may be bundled in any
#' place (`-ce`, `-ec`), `--` ends the options, and `-o`, `-O`, `--rcfile`
#' and `--init-file` take a value.
#' @param args The shell's words after its name.
#' @param here Here-document and here-string text fed to it.
#' @param rel Whether the line may change the working folder, as in
#'   ag_shell_is_stdin().
#' @return A list: `inner`, the command text it runs when that is known (the
#'   `-c` string, or the here text when it reads standard input), else `""`;
#'   `stdin`, whether it reads its commands from standard input (no
#'   script operand, `-s`, or a script operand that names the standard
#'   input, `/dev/stdin`; not with `--version` or `--help`, which print and
#'   stop); `has_c`, whether `-c` was given; `at`, the place of the first
#'   operand among the arguments (one past them when there is none); and
#'   `dyn_at`, the places of the words with an expansion read before `-c`
#'   was seen, among the options or as the script name.
#' @noRd
ag_shell_script <- function(args, here = character(0), rel = FALSE) {
  n <- length(args)
  i <- 1L
  has_c <- FALSE
  has_s <- FALSE
  maybe <- FALSE
  quits <- FALSE
  dyn_at <- integer(0)
  while (i <= n) {
    a <- args[i]
    if (grepl("[$`]", a)) {
      # A word the shell expands may come to nothing (`sh $x -c '...'`) or
      # to the rest of the word (`sh ${x}-c '...'`).
      a <- ag_shell_bare(a)
      if (!nzchar(a) && has_c) break
      if (!has_c) dyn_at <- c(dyn_at, i)
      if (!nzchar(a)) {
        maybe <- TRUE; i <- i + 1L; next
      }
    }
    if (a == "--" || a == "-") { i <- i + 1L; break }
    if (startsWith(a, "--")) {
      if (a %in% c("--version", "--help")) quits <- TRUE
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
  res <- function(inner, stdin) list(inner = inner, stdin = stdin, has_c = has_c, at = i,
                                     dyn_at = dyn_at)
  if (has_c) return(res(if (length(ops)) ops[1] else "", FALSE))
  # With no `-c` after it, the expanded word was the script.
  if (maybe || quits) return(res("", FALSE))
  if (length(ops) && !has_s && !ag_shell_is_stdin(ops[1], rel = rel)) return(res("", FALSE))
  res(paste(here, collapse = "\n"), TRUE)
}

#' Whether the expansions among a shell's options and script name leave
#' what it runs unknown
#'
#' Unknown when one of them may be an option (`x=-c; sh $x 'cmd'`), the
#' standard input, or nothing at all with no script after it (`sh $x`
#' reads the pipe when `x` is empty). See ag_shell_word_kind().
#' @param sc From ag_shell_script().
#' @param args,aq The shell's words, and whether each held a quote.
#' @param assigned From ag_shell_assigned().
#' @param work The line's state (see ag_shell_work()).
#' @param at The place of the shell's command, if known.
#' @noRd
ag_shell_script_unknown <- function(sc, args, aq, assigned, work, at = NA_integer_) {
  if (!length(sc$dyn_at)) return(FALSE)
  kinds <- vapply(sc$dyn_at, function(j) {
    ag_shell_word_kind(args[j], isTRUE(aq[j]), assigned, work, at)
  }, "")
  if (any(kinds == "unknown")) return(TRUE)
  if (sc$has_c || !any(kinds == "vanish")) return(FALSE)
  # Words that may vanish: the script is then the first operand, if one
  # is sure to be there.
  if (sc$at > length(args)) return(TRUE)
  sc$at %in% sc$dyn_at && kinds[match(sc$at, sc$dyn_at)] != "plain"
}

#' The string literals an awk program pipes its output to
#'
#' The strings are taken out from left to right first, so the `|` in
#' `$1 "|" $2 "|" $3` is not read as a pipe to a command ` $2 `. A quote in
#' a regular expression or a comment would shift that reading: the string
#' that starts at it then holds the `/` that ends the expression, or a new
#' line. Such a program is not read here, nor is one that may write a file
#' (a `>` after `print` outside its strings, `@include "inplace"`, an option such as `-i
#' inplace`), that has more code in a file (`-f`), or that joins the command
#' from parts (`| "tee " $1`): those keep the stricter reading.
#' @param args The words given to awk.
#' @return The command texts, or NULL when the strings cannot be told
#'   apart for sure.
#' @noRd
ag_shell_awk_pipes <- function(args) {
  str <- "\"((?:[^\"\\\\]|\\\\[\\s\\S])*)\""
  out <- character(0)
  if (any(grepl("^-", args) & !grepl("^-[Fv]", args))) return(NULL)
  for (a in args) {
    if (grepl("\001", a, fixed = TRUE)) return(NULL)
    m <- gregexpr(str, a, perl = TRUE)
    lits <- regmatches(a, m)[[1]]
    bare <- a
    if (length(lits)) regmatches(bare, m) <- list(sprintf("\001%d\001", seq_along(lits)))
    # A `>` writes a file behind print or printf in one statement, and
    # compares elsewhere (`NR>1`).
    part <- grep(">", strsplit(bare, "[;}\n]")[[1]], fixed = TRUE, value = TRUE)
    if (grepl("[\"@]", bare) || any(grepl("\\bprintf?\\b", sub(">[^>]*$", "", part), perl = TRUE)) ||
        any(grepl("\n", lits, fixed = TRUE)) ||
        (grepl("/", bare, fixed = TRUE) && any(grepl("/", lits, fixed = TRUE)))) return(NULL)
    hit <- regmatches(bare, gregexpr("(?<!\\|)\\|&?\\s*\001[0-9]+\001", bare, perl = TRUE))[[1]]
    whole <- gregexpr("(?<!\\|)\\|&?\\s*\001[0-9]+\001[ \t]*(?=[;}\n#]|$)", bare, perl = TRUE)[[1]]
    if (length(hit) != sum(whole > 0L)) return(NULL)
    if (length(hit)) {
      text <- lits[as.integer(gsub("^[^\001]*\001|\001", "", hit))]
      out <- c(out, gsub("\\\\(.)", "\\1", substr(text, 2L, nchar(text) - 1L)))
    }
  }
  out
}

#' Every string an awk program may pipe its output to, when its strings
#' cannot be told apart: each `|` with a quote behind it is tried, also one
#' inside the text of another
#' @param txt The program.
#' @param str The pattern of a string literal, its text in a group.
#' @noRd
ag_shell_awk_near <- function(txt, str) {
  m <- gregexpr(paste0("(?=(?<!\\|)\\|&?\\s*", str, ")"), txt, perl = TRUE)[[1]]
  if (m[1] < 0L) return(character(0))
  at <- attr(m, "capture.start")[, 1L]
  gsub("\\\\(.)", "\\1", substring(txt, at, at + attr(m, "capture.length")[, 1L] - 1L))
}

#' The commands an awk program hands to a shell
#'
#' Reads `system("...")`, `print ... | "..."` and `"..." | getline` when the
#' command is one string literal. A `system()` call or a `getline` pipe whose
#' command is built some other way cannot be read, and neither can a
#' `print` or `printf` piped to a command that is not one string literal
#' (`print | cmd`, `print | ("sort " f)`). The `||` operator is not a pipe.
#' A `|` inside a string is text: see ag_shell_awk_pipes().
#' @param args The words given to awk.
#' @param dyn Whether each is left to the shell.
#' @return A list: `cmds`, the command texts read, and `opaque`, whether a
#'   command is run that could not be read.
#' @noRd
ag_shell_awk <- function(args, dyn = FALSE) {
  txt <- paste(args, collapse = "\n")
  str <- "\"((?:[^\"\\\\]|\\\\.)*)\""
  grab <- function(pat) {
    m <- regmatches(txt, gregexpr(pat, txt, perl = TRUE))[[1]]
    gsub("\\\\(.)", "\\1", sub(pat, "\\1", m, perl = TRUE))
  }
  count <- function(pat) length(regmatches(txt, gregexpr(pat, txt, perl = TRUE))[[1]])
  sys_lit <- grab(paste0("\\bsystem\\s*\\(\\s*", str, "\\s*\\)"))
  in_lit <- grab(paste0(str, "\\s*(?<!\\|)\\|&?\\s*getline"))
  out_lit <- (if (!any(dyn)) ag_shell_awk_pipes(args)) %ag||%
    ag_shell_awk_near(txt, str)
  # With string literals emptied, a `|` after print that is followed by a
  # name or `(` pipes to a command the program builds.
  bare <- gsub(str, "\"\"", txt, perl = TRUE)
  out_built <- grepl("\\bprintf?\\b[^|;}\n]*(?<!\\|)\\|&?\\s*[A-Za-z_(]", bare, perl = TRUE)
  list(cmds = c(sys_lit, in_lit, out_lit),
       opaque = count("\\bsystem\\s*\\(") > length(sys_lit) ||
         count("(?<!\\|)\\|&?\\s*getline") > length(in_lit) || out_built)
}

#' The commands a `sed`, `git`, `sort`, `rg` or `make` call is told to run
#'
#' GNU sed runs the text of its `e` command, and with the `e` flag of `s` or
#' an `e` alone the line it has made, which is not known here. git runs an
#' alias that starts with `!`, the program some settings name, and the
#' commands given to `bisect run`, `difftool -x`, `grep -O`, `rebase -x` and
#' `submodule foreach`. `sort --compress-program`, `rg --pre` and
#' `make SHELL=` name a program. A command or a setting in a file is not seen.
#' @param verb The command.
#' @param args,adyn The words after it, and whether each is left to the shell.
#' @param vars The variables the line sets (see ag_shell_assigned()).
#' @return A list: `cmds`, command texts; `words`, the places in `args` of a
#'   command given as words; and `opaque`, whether one runs that is not known.
#' @noRd
ag_shell_told <- function(verb, args, adyn, vars = list()) {
  out <- list(cmds = character(0), words = integer(0), opaque = FALSE)
  if (verb == "sed") {
    got <- ag_shell_sed_runs(args, adyn)
    out[names(got)] <- got
  } else if (verb == "git") {
    got <- ag_shell_git_runs(args)
    out[names(got)] <- got
  } else if (verb == "sort") {
    out$cmds <- ag_shell_opt_values(args, "", "--compress-program", 4L, takes = "ktoST")
  } else if (verb == "rg") {
    takes <- "efgtTABCmrjMEd"
    out$cmds <- c(ag_shell_opt_values(args, "", "--pre", 5L, takes = takes),
                  ag_shell_opt_values(args, "", "--hostname-bin", 14L, takes = takes))
  } else if (verb == "make") {
    out$cmds <- ag_shell_make_shell(args, adyn, vars)
  }
  out
}

#' The commands a make call runs its recipes with, from `SHELL=` words
#'
#' make runs `<shell> -c '<recipe>'`, so each comes back with a `-c` of its own
#' and is not taken for a shell that reads its standard input. A usual shell
#' with plain options is left out: one named with no folder or in a system one,
#' or found as in `$SHELL` or `$(which bash)`.
#' @param args,adyn,vars As in ag_shell_told().
#' @noRd
ag_shell_make_shell <- function(args, adyn, vars) {
  set <- "^SHELL\\s*[:?+!]*=\\s*"
  at <- grep(set, args)
  shell <- sub(set, "", args[at])
  dir <- "(/bin/|/usr/bin/|/usr/local/bin/|/opt/homebrew/bin/)?"
  name <- paste0(dir, "(sh|bash|rbash|zsh|dash|ksh|ash|mksh)([.]exe)?")
  find <- paste0("(shell\\s+)?(which|command\\s+-v|type\\s+-[pP])\\s+", name, "\\s*")
  # `-o` and `-O` take a name, also at the end of other letters: `-euo pipefail`.
  opts <- "(\\s+([-+][A-Za-z]*[oO]\\s+\\w+|[-+][A-Za-z]+|--(login|norc|noprofile|posix)))*\\s*$"
  named <- paste0("^(", dir, "env\\s+)?", name, opts)
  found <- paste0("^(\\$\\(", find, "\\)|`", find, "`)", opts)
  from_var <- paste0("^\\$(SHELL|BASH|\\{(SHELL|BASH)(:?-", name, ")?\\})", opts)
  # The variable is the caller's own, unless the line gives it another value.
  given <- c(vars[["SHELL"]], vars[["BASH"]])
  own <- all(grepl(named, given) | grepl(found, given) | grepl(from_var, given))
  usual <- grepl(named, shell) | grepl(found, shell) | (own & adyn[at] & grepl(from_var, shell))
  # In a folder the shell fills in, as in `$PREFIX/bin/bash`, the name is still
  # known. What a `$(...)` there runs is read with the rest of the line.
  folder <- paste0("^(\\$\\([^()]*\\)|(?!\\$\\()[^\\s;&|<>])*/(?=", name, "(\\s|$))")
  shell[adyn[at]] <- sub(folder, "./", shell[adyn[at]], perl = TRUE)
  keep <- nzchar(shell) & !usual
  if (any(keep)) paste(shell[keep], "-c true") else character(0)
}

#' The values an option is given among a command's words, up to a `--`
#'
#' Short options may stand together in one word (`-ix cmd`): its letters are read
#' up to the first that takes a value, which is the rest of the word.
#' @param args The words.
#' @param letter,long The option's two forms; `letter` may be `""`.
#' @param min The characters of `long` that are enough to name it.
#' @param attached Whether the value is taken only when it is in the same word.
#' @param takes The letters of other options that take a value, which is the
#'   next word when nothing follows the letter.
#' @param ends The letters of those that take one only from the same word.
#' @noRd
ag_shell_opt_values <- function(args, letter, long, min, attached = FALSE, takes = "", ends = "") {
  out <- character(0)
  valued <- strsplit(paste0(letter, takes, ends), "")[[1]]
  i <- 1L
  while (i <= length(args) && args[i] != "--") {
    a <- args[i]
    wants <- mine <- FALSE
    value <- ""
    if (startsWith(a, "--")) {
      name <- sub("=.*$", "", a)
      mine <- nchar(name) >= min && startsWith(long, name)
      wants <- mine && name == a && !attached
      value <- substring(a, nchar(name) + 2L)
    } else if (startsWith(a, "-")) {
      ch <- strsplit(substring(a, 2L), "")[[1]]
      at <- which(ch %in% valued)[1]
      if (!is.na(at)) {
        mine <- ch[at] == letter
        value <- substring(a, at + 2L)
        wants <- !nzchar(value) && (if (mine) !attached else grepl(ch[at], takes, fixed = TRUE))
      }
    }
    if (wants) {
      i <- i + 1L
      if (i <= length(args)) value <- args[i]
    }
    if (mine) out <- c(out, value)
    i <- i + 1L
  }
  out[nzchar(out)]
}

#' The commands a git call is told to run (see ag_shell_told())
#' @noRd
ag_shell_git_runs <- function(args) {
  runs <- paste0("^(diff\\.external|diff\\..*\\.(textconv|command)|core\\.(editor|sshcommand|fsmonitor)|",
                 "sequence\\.editor|filter\\..*\\.(clean|smudge|process)|(difftool|mergetool)\\..*\\.cmd)$")
  config <- function(key, value) {
    if (!nzchar(value)) return(NULL)
    # An alias with no `!` is a git command.
    if (grepl("^alias\\.", key, ignore.case = TRUE)) {
      return(if (startsWith(value, "!")) substring(value, 2L) else paste("git", value))
    }
    if (grepl(runs, key, ignore.case = TRUE) && !tolower(value) %in% c("true", "false")) value
  }
  cmds <- character(0)
  i <- 1L
  while (i <= length(args) && startsWith(args[i], "-")) {
    if (args[i] == "-c" && i < length(args) && grepl("=", args[i + 1L], fixed = TRUE)) {
      cmds <- c(cmds, config(sub("=.*$", "", args[i + 1L]), sub("^[^=]*=", "", args[i + 1L])))
    }
    i <- i + if (args[i] %in% ag_shell_opts_with_arg$git) 2L else 1L
  }
  if (i > length(args)) return(list(cmds = cmds))
  a <- args[-seq_len(i)]
  words <- integer(0)
  if (args[i] == "config") {
    at <- grep(paste0("^alias\\.|", runs), a, ignore.case = TRUE)[1]
    if (!is.na(at) && at < length(a)) cmds <- c(cmds, config(a[at], a[at + 1L]))
  } else if (args[i] == "bisect") {
    if (length(a) > 1L && a[1] == "run") words <- i + seq_along(a)[-1]
  } else if (args[i] == "submodule") {
    at <- match("foreach", a)
    if (!is.na(at)) {
      rest <- seq_along(a) > at
      rest <- which(rest & cumsum(rest & !startsWith(a, "-")) > 0L)
      # One word is given to a shell; more are a command and its words.
      if (length(rest) == 1L) cmds <- c(cmds, a[rest]) else words <- i + rest
    }
  } else if (args[i] == "difftool") {
    cmds <- c(cmds, ag_shell_opt_values(a, "x", "--extcmd", 5L, takes = "t", ends = "BCDGIMOSUXl"))
  } else if (args[i] == "rebase") {
    cmds <- c(cmds, ag_shell_opt_values(a, "x", "--exec", 4L, takes = "sXC", ends = "Sr"))
  } else if (args[i] == "grep") {
    cmds <- c(cmds, ag_shell_opt_values(a, "O", "--open-files-in-pager", 4L, attached = TRUE,
                                        takes = "efABCm"))
  }
  list(cmds = cmds, words = words)
}

#' The commands the scripts of a sed call run (see ag_shell_told()). The
#' script is read from `-e` options, or is the first operand.
#' @noRd
ag_shell_sed_runs <- function(args, adyn) {
  # What the shell fills in is one mark, which stands for a number at most.
  args[adyn] <- gsub(ag_shell_expansion, "\001", args[adyn])
  given <- character(0)
  operand <- NULL
  file <- FALSE
  i <- 1L
  while (i <= length(args)) {
    a <- args[i]
    nxt <- if (i < length(args)) args[i + 1L] else ""
    if (a == "--") {
      if (is.null(operand) && i < length(args)) operand <- nxt
      break
    }
    if (a == "--sandbox") return(list())
    if (grepl("^--e(x[a-z]*)?(=|$)", a)) {
      given <- c(given, if (grepl("=", a, fixed = TRUE)) sub("^[^=]*=", "", a) else nxt)
      if (!grepl("=", a, fixed = TRUE)) i <- i + 1L
    } else if (grepl("^--fi[a-z]*(=|$)", a)) {
      file <- TRUE
      if (!grepl("=", a, fixed = TRUE)) i <- i + 1L
    } else if (grepl("^-[^-]", a)) {
      # Letters up to one that takes the rest of the word, or the next one.
      rest <- sub("^-[^efli]*", "", a)
      letter <- substr(rest, 1L, 1L)
      value <- substring(rest, 2L)
      if (letter %in% c("e", "f", "l") && !nzchar(value)) {
        value <- nxt
        i <- i + 1L
      }
      if (letter == "e") given <- c(given, value)
      if (letter == "f") file <- TRUE
    } else if (!startsWith(a, "--") && is.null(operand)) {
      operand <- a
    }
    i <- i + 1L
  }
  if (!length(given) && !file) given <- operand
  if (!length(given)) return(list())
  ag_shell_sed_script(paste(given, collapse = "\n"))
}

#' The commands one sed script runs, read as GNU sed reads it. Reading stops
#' at what is no sed command, which sed refuses too.
#' @param text The script, with `\001` for each part the shell fills in.
#' @noRd
ag_shell_sed_script <- function(text) {
  ch <- strsplit(text, "", fixed = TRUE)[[1]]
  n <- length(ch)
  i <- 1L
  cmds <- character(0)
  opaque <- FALSE
  digits <- c(0:9, "\001")
  blanks <- c(" ", "\t")
  at <- function(k) if (k <= n) ch[k] else ""
  skip <- function(set) while (i <= n && ch[i] %in% set) i <<- i + 1L
  upto <- function(set) while (i <= n && !ch[i] %in% set) i <<- i + 1L
  # To the end of the line, over a line break behind a backslash.
  line <- function() {
    from <- i
    while (i <= n && ch[i] != "\n") i <<- i + if (ch[i] == "\\") 2L else 1L
    if (from > n) "" else paste(ch[seq.int(from, length.out = min(i, n + 1L) - from)], collapse = "")
  }
  # Past the next `delim`. In a pattern, one inside brackets is text.
  # Brackets with no close are looked for once, so a long script stays linear.
  closes <- TRUE
  classes <- TRUE
  past <- function(delim, pattern) {
    while (i <= n && ch[i] != delim) {
      step <- if (ch[i] == "\\") 2L else 1L
      if (pattern && closes && ch[i] == "[") {
        k <- i + 1L
        if (at(k) == "^") k <- k + 1L
        if (at(k) == "]") k <- k + 1L
        while (k <= n && ch[k] != "]") {
          if (classes && ch[k] == "[" && at(k + 1L) %in% c(":", ".", "=")) {
            end <- k + 2L
            while (end < n && !(ch[end] == ch[k + 1L] && ch[end + 1L] == "]")) end <- end + 1L
            if (end < n) k <- end + 1L else classes <<- FALSE
          }
          k <- k + 1L
        }
        if (k <= n) step <- k - i + 1L else closes <<- FALSE
      }
      i <<- i + step
    }
    i <<- i + 1L
  }
  address <- function() {
    c <- at(i)
    if (c %in% c("$", "+", "~", digits)) {
      i <<- i + 1L
      skip(c(digits, "~"))
    } else if (c %in% c("/", "\\")) {
      if (c == "\\") i <<- i + 1L
      delim <- at(i)
      i <<- i + 1L
      past(delim, TRUE)
      skip(c("I", "M"))
    }
    skip(blanks)
  }
  repeat {
    skip(c(blanks, "\n", "\r", ";", "}"))
    if (i > n) break
    if (!ch[i] %in% c("+", "~")) address()
    if (at(i) == ",") {
      i <- i + 1L
      skip(blanks)
      address()
    }
    skip(c("!", blanks))
    c <- at(i)
    i <- i + 1L
    if (c %in% c("{", "}")) next
    if (c == "#") {
      upto("\n")
    } else if (c == "e") {
      skip(blanks)
      run <- line()
      # The text may stand on the next line, behind a backslash.
      plain <- sub("^\\\\[ \t]*\n?[ \t]*", "", run)
      if (nzchar(plain)) cmds <- c(cmds, unique(c(plain, gsub("\\\\(.)", "\\1", plain)))) else opaque <- TRUE
    } else if (c %in% c("a", "i", "c", "r", "R", "w", "W", "v")) {
      line()
    } else if (c %in% c("b", "t", "T", ":")) {
      skip(blanks)
      upto(c(blanks, ";", "\n", if (c != ":") "}"))
    } else if (c %in% c("s", "y")) {
      delim <- at(i)
      i <- i + 1L
      past(delim, c == "s")
      past(delim, FALSE)
      if (i > n + 1L) break
      while (c == "s" && at(i) %in% c("g", "p", "i", "I", "m", "M", "e", digits)) {
        if (ch[i] == "e") opaque <- TRUE
        i <- i + 1L
      }
      if (c == "s" && at(i) == "w") line()
      skip(blanks)
      if (!at(i) %in% c("", ";", "}", "\n", "#", "\r")) break
    } else if (c %in% c("=", "d", "D", "g", "G", "h", "H", "n", "N", "p", "P", "x", "z", "F", "l", "L", "q", "Q")) {
      skip(c(blanks, digits))
      if (!at(i) %in% c("", ";", "}", "\n", "#", "\r")) break
    } else {
      break
    }
  }
  # A part the shell fills in is left to it in the command as well.
  list(cmds = gsub("\001", "$v", cmds, fixed = TRUE), opaque = opaque)
}

#' Whether a shell command writes to a protected path
#'
#' Judges each write the command makes: an output redirection, or a writing
#' command (`rm`, `mv`, `cp`, `tee`, `sed -i`, `git checkout`, `find
#' -delete` and the like) and the paths it is given. Reading a protected
#' file, writing to `/dev/null`, and here-document text are not writes.
#' After `cd` into a protected path every relative write counts, up to the
#' close of the subshell it stands in. After a `cd` out of the workspace no
#' relative write does, where the shell is sure to have made it: not after
#' `cd dir &`, `cd dir | cmd`, `cmd || cd dir`, `! cd dir`, `pushd`,
#' `popd`, or the close of the group the `cd` stands in, and not in the
#' `||` branch behind it. A `cd` that fails, or that a failed `&&` skips,
#' before a `;` is not seen. A write whose target or arguments hold an
#' unresolved `$` or backtick is denied when any protected name appears
#' anywhere in the command, and so is a command with a `$(`, `${` or backtick
#' that never closes, whose words cannot be told apart. The string of `env -S`
#' is read as a command, and so are the command a `trap` sets, the body after
#' `function name`, the command of a `find -exec` and every command
#' substitution the shell expands. A variable the line set is known inside a
#' substitution, `eval` and `trap`, which run in the same shell, and not
#' inside `sh -c`.
#' Substitutions nested more than three deep are not read and are denied
#' when a protected name is on the line. A shell with no script
#' (`/dev/stdin` as the script included, in any spelling) runs what its
#' standard input sends, a pipe or the input of the command around it, and
#' is denied when a protected name is on the line, the text of a
#' here-document included; a file given by name as its input (`sh <
#' run.sh`) is a script like an operand. So is a command that xargs takes
#' whole from what it reads (`xargs env`, `xargs sh -c`, `xargs awk`,
#' `xargs find`), a value of `BASH_ENV` or `ENV` that is the standard input
#' or that the shell builds, and a word built by brace expansion where it
#' may be an option or a command: among a wrapper's options, in a shell's
#' options, `-c` string or script name, in the words of `eval` and `trap`,
#' and in a find where it may give `-exec`. The text after `=` in an
#' `alias` is read as a command, and again with the words after it where a
#' later command starts with the alias's name. A path a writing command,
#' `cd`, `find`, `dd`, `git` or a redirection is given with braces outside
#' quotes is judged as each word it comes out as (`rm t{ests,mp}/a.R`);
#' with more than 64 words it is denied when its letters could spell a
#' protected name. A shell's option or script name that an expansion may
#' turn into `-c`, the standard input or nothing (`sh $x`), a find word
#' that may be an `-exec` the reader cannot follow, an awk program that
#' runs a command it builds, and `BASH_ENV` (or `ENV` on a line that names
#' a shell) set in any way but a plain `NAME=file` are denied when a
#' protected name is on the line. So are a command whose name is a pattern
#' the shell fills in (`/bin/r?`), and `PS4` set in a way that is not read.
#' On a line that may change the working folder, a relative name that is
#' what is left of a spelling of the standard input (`cd /dev; sh stdin`)
#' is the standard input. A substitution kept as text by single quotes is
#' read as a command where the line may evaluate the text later, as
#' arithmetic or as the value of `PS4` (see ag_shell_late_texts()). The
#' words of a `case` pattern are not
#' commands. The text xargs
#' replaces (`-I {}`) stands for an unknown word in a shell script it is
#' pasted into, and the words of the pipeline, and the lines of a
#' here-document given to xargs, are judged as commands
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
#' @param named_all Whether the line this command is nested in names a
#'   protected path anywhere, the text of a here-document included.
#' @param absent The protected paths known not to exist, which no pattern
#'   (`*.md`) can match.
#' @return A list: `deny` and `inside`.
#' @noRd
ag_shell_writes_protected <- function(cmd, protected, inside = FALSE,
                                      named_outer = FALSE, depth = 0L, roots = NULL,
                                      away = FALSE, shift = TRUE, docs = "close", vars = list(),
                                      work = NULL, named_all = FALSE, absent = NULL) {
  top <- is.null(work)
  work <- ag_shell_work(work, cmd)
  if (top) work$absent <- absent
  aliases_in <- work$aliases
  inside_in <- inside
  away_in <- away
  names_protected <- function(x) {
    x <- x[nzchar(x)]
    if (!length(x)) return(FALSE)
    if (is.null(work$path_patterns)) {
      stem <- gsub("([][{}()+*^$|\\\\.?])", "\\\\\\1", sub("/+$", "", protected))
      work$path_patterns <- if (length(stem)) {
        paste0("(?i)(^|[^A-Za-z0-9_.-]|\\./)", stem, "([/'\"\\s;&|)]|$)")
      } else character()
    }
    any(vapply(work$path_patterns, function(pattern) {
      any(grepl(pattern, x, perl = TRUE))
    }, logical(1)))
  }
  # Where a literal path lies: "outside" the workspace, the path relative
  # to its root, or NA when it cannot be told (a glob, a ".." step, an
  # absolute path with no roots known), which is judged by name.
  roots <- sub("/+$", "", roots[nzchar(roots %ag||% character(0))])
  # Absolute names are compared without case, and /var is /private/var on a
  # Mac.
  flat <- function(p) {
    p <- tolower(p)
    if (!any(startsWith(p, "/private/"))) return(p)
    sub("^/private(?=/(var|tmp|etc)(/|$))", "", p, perl = TRUE)
  }
  flat_roots <- flat(roots)
  flat_under <- paste0(flat_roots, "/")
  # An absolute path relative to the workspace, or NULL when it is outside.
  from_root <- function(x) {
    f <- flat(x)
    under <- flat_roots[f == flat_roots | startsWith(f, flat_under)]
    if (length(under)) sub("^/+", "", substring(x, nchar(x) - nchar(f) + nchar(under[1]) + 1L))
  }
  locate <- function(x) {
    x <- gsub("/+", "/", x)
    if (grepl("[*?[{]", x) || grepl("(^|/)\\.\\.(/|$)", x)) return(NA_character_)
    if (grepl("^[/~]", x)) {
      if (!length(roots)) return(NA_character_)
      x <- from_root(x)
      if (is.null(x)) return("outside")
    } else if (away) {
      return("outside")
    }
    sub("^(\\./)+", "", x)
  }
  # Whether a pattern may match a protected path, a file under one or a
  # folder above one. A step that is all wildcard (`*`) matches nothing by
  # itself, so `rm -rf *` and `rm */*.o` are not judged. NULL when where the
  # pattern starts is not known.
  glob_protected <- function(x) {
    x <- gsub("/+", "/", x)
    if (grepl("^[/~]", x)) {
      if (!length(roots)) return(NULL)
      rel <- from_root(x)
      if (is.null(rel)) {
        # Its folders before the first wildcard say whether it can get there.
        lead <- flat(sub("[^/]*[*?[].*$", "", x))
        return(if (!any(startsWith(flat_under, lead))) FALSE)
      }
      x <- rel
    } else if (away) {
      return(FALSE)
    }
    x <- sub("^(\\./)+", "", x)
    # Most patterns start with a letter no protected path starts with.
    lead <- tolower(sub("[*?[/].*$", "", x))
    near <- setdiff(protected[startsWith(tolower(protected), lead)], work$absent)
    if (!length(near)) return(FALSE)
    s <- strsplit(x, "/", fixed = TRUE)[[1]]
    any(vapply(strsplit(sub("/+$", "", near), "/", fixed = TRUE), function(pr) {
      n <- min(length(s), length(pr))
      n > 0L && any(grepl("[^*?]", s[seq_len(n)])) &&
        all(vapply(seq_len(n), function(j) step_matches(s[j], pr[j]), NA))
    }, NA))
  }
  # Whether one step of a pattern matches a name. The shell tells case apart
  # in a pattern. A `[` with no close is itself.
  step_matches <- function(step, name) {
    set <- grepl("\\[[^/]+\\]", step)
    if (!set && !grepl("[*?]", step)) return(tolower(step) == tolower(name))
    if (startsWith(name, ".") && !startsWith(step, ".")) return(FALSE)
    rx <- utils::glob2rx(if (set) gsub("[!", "[^", step, fixed = TRUE) else step)
    if (set) rx <- gsub("\\[", "[", rx, fixed = TRUE)
    tryCatch(suppressWarnings(grepl(rx, name)), error = function(e) TRUE)
  }
  # A literal path is protected when it lies at or under a protected path,
  # read from the root: "t/DESCRIPTION" is not "DESCRIPTION".
  literal_protected <- function(x) {
    any(vapply(x, function(one) {
      at <- locate(one)
      if (is.na(at)) {
        told <- if (grepl("[*?[]", one) && !grepl("(^|/)\\.\\.(/|$)|\\{", one)) {
          glob_protected(one)
        }
        return(told %ag||% names_protected(one))
      }
      if (identical(at, "outside")) return(FALSE)
      at <- tolower(at)
      any(vapply(tolower(sub("/+$", "", protected)), function(pr) {
        at == pr || startsWith(at, paste0(pr, "/"))
      }, logical(1)))
    }, logical(1)))
  }
  # Which protected paths lie in one of the folders `x`, so that what is done
  # to all in it reaches them. A folder that cannot be placed (a "..", a
  # pattern) holds none.
  held_in <- function(x) {
    held <- logical(length(protected))
    for (one in x) {
      at <- tolower(sub("/+$", "", locate(one)))
      if (is.na(at) || identical(at, "outside")) next
      held <- held | at %in% c("", ".") | startsWith(tolower(protected), paste0(at, "/"))
    }
    held
  }
  # How a name test of find goes for the protected path number `k`: see
  # ag_shell_find_reach(). A pattern that starts with a wildcard (`*.md`) names
  # a path it matches only when it holds a name of it (`*DESCRIPTION*`,
  # `*AGENTS*`).
  find_test <- function(k) {
    pr <- sub("/+$", "", protected[k])
    dir <- endsWith(protected[k], "/")
    # The names a pattern is searched for: the last one, or for a test of the
    # whole path any of its folders too. Without the dot in front and the
    # extension, unless little is left.
    steps <- strsplit(tolower(pr), "/", fixed = TRUE)[[1]]
    core <- sub("^\\.", "", steps)
    if (!dir) core[length(core)] <- sub("(.)\\.[^.]*$", "\\1", core[length(core)])
    core <- ifelse(nchar(core) < 3L, steps, core)
    function(test, x) {
      open <- c(TRUE, TRUE, FALSE, FALSE)
      regex <- grepl("regex$", test)
      # A `$` at the end of a regex is its end, not a variable.
      if (grepl("[$`]", if (regex) sub("[$]$", "", x) else x)) return(open)
      named <- function() names_protected(x) && grepl(work$path_patterns[k], x, perl = TRUE)
      if (regex && named()) return(c(TRUE, FALSE, TRUE, FALSE))
      wild <- regex || grepl("[*?[]", x)
      if (wild && protected[k] %in% work$absent) return(open)
      by_path <- !grepl("name$", test) || grepl("wholename$", test)
      at <- if (by_path) unique(c(paste0("./", pr), pr, paste0(roots, "/", pr))) else basename(pr)
      # Case counts in a pattern only.
      same <- !wild || grepl("^-i", test)
      if (same) {
        x <- tolower(x)
        at <- tolower(at)
      }
      # Whether each reading of the pattern `p` matches one of `y`.
      fits <- function(p, y) {
        rx <- if (regex) ag_shell_find_regex(p) else gsub("[!", "[^", utils::glob2rx(p), fixed = TRUE)
        if (!regex && grepl("\\[[^/]+\\]", p)) rx <- gsub("\\[", "[", rx, fixed = TRUE)
        vapply(rx, function(r) {
          tryCatch(any(suppressWarnings(grepl(r, y))), error = function(e) FALSE)
        }, NA)
      }
      holds <- function(p) {
        if (regex) p <- gsub("\\.[*+?]", "", p)
        p <- tolower(gsub("[][*?+^$()|\\\\]", "", p))
        any(vapply(if (by_path) core else core[length(core)], grepl, NA, x = p, fixed = TRUE))
      }
      covers <- fits(x, at)
      if (dir && by_path) covers <- covers | (fits(x, paste0(at, "/x")) & fits(x, paste0(at, "/x/y.z")))
      # `*tests*.R` matches some files of a folder: its part up to a wildcard
      # holds the name and matches the folder.
      some_in <- function() {
        cuts <- gregexpr(if (regex) ".*" else "*", x, fixed = TRUE)[[1]]
        if (cuts[1] < 1L) return(FALSE)
        parts <- substring(x, 1L, cuts + regex)
        parts <- utils::head(parts[vapply(parts, holds, NA)], 50L)
        for (p in parts) if (any(fits(p, paste0(at, "/")))) return(TRUE)
        FALSE
      }
      lead <- sub("[*?[].*$", "", x)
      hit <- any(covers) ||
        (by_path && !regex && (any(startsWith(lead, paste0(at, "/"))) || (wild && named()))) ||
        (dir && by_path && wild && some_in())
      if (!hit) return(open)
      text <- if (regex) sub("^([.*^\\\\]*/)+", "", x) else if (by_path) sub("^([.*]*/)+", "", x) else x
      from_wild <- !nzchar(text) || grepl(if (regex) "^([.^([]|\\\\[^.])" else "^[*?[]", text)
      c(TRUE, !all(covers), !from_wild || named() || holds(x), FALSE)
    }
  }
  sinks <- c("/dev/null", "/dev/stdout", "/dev/stderr", "/dev/tty")
  relative <- function(x) !grepl("^[/~]", x) & !x %in% sinks
  p <- ag_shell_parse(cmd, shift, docs, work)
  if (top) ag_shell_note_arith(p$cmds, work)
  alias_last <- new.env(parent = emptyenv())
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
  named_text <- NA   # whether the whole text names one, found when first asked
  named_line <- function() {
    if (named_all || named_any || inside) return(TRUE)
    if (is.na(named_text)) named_text <<- names_protected(paste(cmd, collapse = "\n"))
    named_text
  }
  unclosed_deny <- isTRUE(p$unclosed) && named_line()

  # Variables this command sets, so `L=$(mktemp -d); cat > $L/t.R` is known
  # not to name a protected path. A variable set from a loop list counts too.
  assigned <- ag_shell_assigned(p$cmds, vars)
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
  # Whether a word that starts with a variable this line set may be a
  # protected path by one of the values it was given.
  known_protected <- function(x) {
    refs <- sub("^\\$\\{?([A-Za-z_][A-Za-z0-9_]*)[\\s\\S]*$", "\\1",
                grep("^\\$\\{?[A-Za-z_]", x, value = TRUE), perl = TRUE)
    vals <- unlist(assigned[intersect(refs, names(assigned))])
    length(vals) > 0L && names_protected(vals)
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
        if (ag_shell_opt_takes(w[j], takes)) j <- j + 1L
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
  shells <- c("sh", "bash", "zsh", "dash", "ksh", "ash", "mksh", "rbash")

  deny <- unclosed_deny
  # `BASH_ENV`, or `ENV` on a line that names a shell, set in a way that is
  # not read: a shell may run a script the line names nowhere else.
  if (top && isTRUE(work$env_unread) && named_line()) deny <- TRUE
  # So is `PS4` set in a way that is not read.
  if (top && isTRUE(work$ps4_unread) && named_line()) deny <- TRUE
  # Whether a word braces build may name a protected path, when its words
  # are too many to write out: every character of the path must be one the
  # word holds or a range gives.
  could_name <- function(x) {
    if (!length(x)) return(FALSE)
    if (inside) return(TRUE)
    have <- unique(strsplit(tolower(paste(x, collapse = "")), "", fixed = TRUE)[[1]])
    if (any(grepl("..", x, fixed = TRUE))) have <- c(have, 0:9, "-")
    if (any(grepl("[A-Za-z]\\.\\.[A-Za-z]", x))) have <- c(have, letters)
    any(vapply(tolower(sub("/+$", "", protected)), function(pr) {
      all(strsplit(pr, "", fixed = TRUE)[[1]] %in% have)
    }, logical(1)))
  }
  # The words of each pipeline, found once: a command fed by xargs takes
  # its paths from them.
  pipe_ids <- vapply(p$cmds, function(o) o$feed, 0L)
  pipes <- list()
  words_of <- function(o) c(o$words, vapply(o$redirs, `[`, "", 2))
  # The words written with a quote, or as a redirection target: a pattern
  # in one reaches xargs as text. The shell fills in a pattern in any other
  # word before the pipeline runs, so xargs is sent file names.
  kept_of <- function(o) {
    c(o$words[o$quoted %ag||% rep(TRUE, length(o$words))], vapply(o$redirs, `[`, "", 2))
  }
  pipe_words <- function(id) {
    key <- as.character(id)
    if (is.null(pipes[[key]])) {
      same <- which(pipe_ids == id)
      per <- lapply(p$cmds[same], words_of)
      all_words <- unlist(per) %ag||% character(0)
      pipes[[key]] <<- list(same = same, per = per, words = all_words,
                            uniq = unique(all_words), named = NA, hit = list(),
                            denied = list(),
                            kept = unique(unlist(lapply(p$cmds[same], kept_of))))
    }
    pipes[[key]]
  }
  # Where a `cd` holds. A `cd` out of the workspace makes later relative
  # writes harmless, so it counts only where the shell is sure to have made
  # it: not past the group it stands in, not in a pipe, in the background,
  # behind `||` or `!`, or in the other branch of an `if` or `case`. A `cd`
  # into a protected path counts everywhere after it but past the close of
  # a subshell. For each open group: `away` and `inside` where it opened,
  # `start` where its current list of commands began, and `held`, a `cd`
  # that counts again once an `||` behind it is over.
  tracks <- isTRUE(work$moved)
  # Whether the close of a subshell gives nothing back. The `)` of a `case`
  # pattern may be taken for that close, and an alias may stand for `case` or
  # `(`. In a loop, a `cd` holds for the commands before it too.
  sticky <- tracks &&
    (grepl("(?<![A-Za-z0-9_])(case|alias)(?![A-Za-z0-9_])", work$line, perl = TRUE) ||
       any(vapply(p$cmds, function(o) {
         any(vapply(o$open, `[[`, "", "kind") %in% c("while", "until", "for", "select")) &&
           any(grepl(ag_shell_moves, o$words, perl = TRUE))
       }, NA)))
  stack <- list(list(id = 0L, kind = "", away = away, inside = inside, start = away,
                     held = FALSE))
  next_part <- function(op) {
    at <- length(stack)
    if (op == "&") {
      away <<- stack[[at]]$start
      stack[[at]]$held <<- FALSE
    } else if (op %in% c("", ";", "\n")) {
      if (stack[[at]]$held) away <<- TRUE
      stack[[at]]$held <<- FALSE
      stack[[at]]$start <<- away
    } else if (op == "||" && away && !stack[[at]]$start) {
      stack[[at]]$held <<- TRUE
      away <<- FALSE
    }
  }
  # The shell may be back in the workspace: no `cd` before counts, in any
  # group around this place (`cd /tmp || { cd /work; }`).
  back <- function() {
    away <<- FALSE
    for (g in seq_along(stack)) stack[[g]]$held <<- FALSE
  }
  enter <- function(cm) {
    ids <- vapply(cm$open, `[[`, 0L, "id")
    while (length(stack) > 1L && !stack[[length(stack)]]$id %in% ids) {
      g <- stack[[length(stack)]]
      stack <<- stack[-length(stack)]
      if (g$kind == "(") {
        away <<- g$away && (away || !sticky)
        if (!sticky) inside <<- g$inside
      } else {
        away <<- away && g$away
      }
    }
    if (isTRUE(cm$branch) || (length(cm$words) && !cm$dyn[1] &&
                              cm$words[1] %in% c("else", "elif"))) {
      away <<- away && stack[[length(stack)]]$away
      stack[[length(stack)]]$held <<- FALSE
    }
    fresh <- cm$open[!ids %in% vapply(stack, `[[`, 0L, "id")]
    if (!length(fresh) && !isTRUE(cm$closes)) next_part(cm$before)
    for (g in fresh) {
      next_part(g$before)
      stack[[length(stack) + 1L]] <<- list(id = g$id, kind = g$kind, away = away,
                                           inside = inside, start = away, held = FALSE)
    }
  }
  # Words as the text of a command, to be read again: what is left to the
  # shell stays so.
  as_text <- function(w, dyn) {
    paste(ifelse(dyn, paste0("\"", gsub("([\"\\\\])", "\\\\\\1", w), "\""),
                 paste0("'", gsub("'", "'\\\\''", w), "'")), collapse = " ")
  }
  # A command that an option runs in another folder (`env -C tests rm a.R`)
  # is judged as after a `cd` there, and the next one is not. A folder outside
  # the workspace excuses nothing here.
  shell_at <- NULL
  run_in <- function(dir, dyn) {
    if (is.null(shell_at)) shell_at <<- list(inside = inside, away = away)
    if (names_protected(dir) || (dyn && known_protected(dir))) inside <<- TRUE
    at <- if (dyn) NA_character_ else locate(dir)
    if (is.na(at) || (grepl("^/", dir) && !identical(at, "outside"))) away <<- FALSE
  }
  leave <- function() {
    if (is.null(shell_at)) return(NULL)
    inside <<- shell_at$inside
    away <<- shell_at$away
    shell_at <<- NULL
  }
  for (k in seq_along(p$cmds)) {
    leave()
    cm <- p$cmds[[k]]
    if (tracks) enter(cm)
    w <- cm$words
    d <- cm$dyn
    # Output redirections: `2>&1` and `>&2` move a descriptor, not a file.
    for (r in cm$redirs) {
      op <- r[1]
      if (op %in% c("<", "<&")) next
      if (op == ">&" && grepl("^([0-9]+-?|-)$", r[2])) next
      to <- r[2]
      # zsh writes to every word a target with braces comes out as.
      if (grepl("\\{[^{}]*(,|\\.\\.)", to)) {
        made <- ag_shell_braces(to)
        if (is.null(made) && could_name(to)) deny <- TRUE
        to <- made %ag||% to
      }
      if (hits(to, grepl("[$`]", to))) deny <- TRUE
    }
    # Commands in a substitution the shell expands (a word, a redirection
    # target, a here-string, a here-document with an unquoted delimiter)
    # run too, in a shell of their own.
    targets <- vapply(cm$redirs, `[`, "", 2L)
    # So do those of a word evaluated later, as arithmetic or as PS4.
    subs <- ag_shell_substitutions(c(w[d], targets[cm$redir_dyn %ag||% logical(0)],
                                     cm$here[cm$here_dyn %ag||% logical(0)],
                                     ag_shell_late_texts(w, d, work)), docs)
    if (length(subs$alt)) alt_docs <- union(alt_docs, subs$alt)
    if (subs$unclosed && named_line()) deny <- TRUE
    for (s in subs$inner) {
      if (depth >= 3L) {
        if (named_line()) deny <- TRUE
        next
      }
      if (ag_shell_writes_protected(s, protected, inside = inside, named_outer = named_any,
                                    depth = depth + 1L, roots = roots, away = away,
                                    vars = assigned, work = work, named_all = named_line())$deny) {
        deny <- TRUE
      }
    }
    # A case pattern is matched, not run.
    if (isTRUE(cm$pattern)) next
    # Leading keywords, assignments and wrappers before the command itself.
    b <- cm$brace
    q <- cm$quoted %ag||% rep(FALSE, length(w))
    fed <- FALSE
    token <- NULL        # what xargs replaces with each item, if set
    pastes <- FALSE      # xargs puts every word it reads in one place (`-J`)
    last <- ""           # the wrapper read last
    env_script <- "none" # what an assignment of BASH_ENV or ENV names
    built <- FALSE       # a wrapper's option or value came from braces
    describes <- FALSE   # `command -v`: the words after it are not run
    unsure <- FALSE      # a `cd` here moves another process, or may have failed
    ran <- FALSE         # an option gave the wrapper its command
    cut <- function(n) {
      drop <- seq_len(min(n, length(w)))
      if (any(b[drop])) built <<- TRUE
      w <<- w[-drop]; d <<- d[-drop]; b <<- b[-drop]; q <<- q[-drop]
    }
    # The words as ag_shell_wrapper_order() gives them, with the shell that
    # takes the last ones put before them.
    reorder <- function(o) {
      put <- function(x, sh) {
        x <- x[o$at]
        if (is.na(o$sh)) x else append(x, sh, after = o$sh)
      }
      if (any(b[!seq_along(b) %in% o$at])) built <<- TRUE
      w <<- put(w, "sh"); d <<- put(d, FALSE); b <<- put(b, FALSE); q <<- put(q, FALSE)
    }
    note_env <- function(x, dyn) {
      env_script <<- ag_shell_env_worse(env_script,
                                        ag_shell_env_script(x, dyn, !isFALSE(work$shell),
                                                            isTRUE(work$moved)))
    }
    # A command read from text, in a shell of its own unless `vars` says
    # which variables it knows.
    nested <- function(text, vars = list(), all = FALSE) {
      got <- ag_shell_writes_protected(text, protected, inside = inside, named_outer = named_any,
                                       depth = depth + 1L, roots = roots, away = away, vars = vars,
                                       work = work, named_all = named_line())
      if (all) got else got$deny
    }
    repeat {
      if (!length(w)) break
      if (w[1] == "function" && !d[1]) {
        # `function name { ...; }`: the body runs when the name is called.
        cut(2L)
      } else if (w[1] == "coproc" && !d[1]) {
        unsure <- TRUE
        cut(ag_shell_coproc(w))
      } else if (w[1] %in% keywords && !d[1]) {
        if (w[1] %in% c("!", "until")) unsure <- TRUE
        cut(1L)
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1]) && !(w[1] %in% keywords)) {
        note_env(w[1], d[1])
        cut(1L)
      } else if (ag_shell_base(w[1]) %in% ag_shell_wrappers) {
        verb <- ag_shell_base(w[1])
        if (!verb %in% c("command", "builtin", "time")) unsure <- TRUE
        # `./script` is a file of the workspace, which starts no shell.
        if (grepl("^[^/]+/", w[1])) ran <- TRUE
        if (verb == "xargs") fed <- TRUE
        last <- verb
        cut(1L)
        reorder(ag_shell_wrapper_order(verb, w))
        takes <- opts_with_arg[[verb]]
        # A wrapper's options, and for env its assignments and a lone `-`.
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && (w[1] == "-" ||
                                                grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1]))))) {
          at <- ag_shell_run_folder(verb, w, d)
          if (!is.null(at)) run_in(at$dir, at$dyn)
          # `env -S 'cmd args'` and `script -c 'cmd'` run the string as a
          # command.
          sp <- ag_shell_run_option(verb, w)
          if (!is.na(sp$text)) ran <- TRUE
          if (!is.na(sp$text) && nzchar(sp$text) && nested(sp$text)) deny <- TRUE
          if (verb == "xargs" && !is.na(tk <- ag_shell_xargs_token(w))) {
            token <- c(token, tk)
            if (isTRUE(attr(tk, "all"))) pastes <- TRUE
          }
          if (verb == "env") note_env(w[1], d[1])
          if (verb == "command" && grepl("^-[A-Za-z]*[vV]", w[1])) describes <- TRUE
          cut(if (ag_shell_opt_takes(w[1], takes) || sp$separate) 2L else 1L)
        }
        if (length(w) && verb %in% names(ag_shell_wrapper_operands)) {
          cut(ag_shell_wrapper_operands[[verb]])
        }
        # `flock file -c 'cmd'` gives the string to a shell.
        if (verb == "flock" && length(w) && w[1] %in% c("-c", "--command")) {
          w <- c("sh", "-c", w[-1])
          d <- c(FALSE, d)
          b <- c(FALSE, b)
          q <- c(FALSE, q)
        }
        # `watch 'cmd args'` gives the string to a shell.
        if (verb == "watch" && length(w) == 1L) {
          w <- c("sh", "-c", w)
          d <- c(FALSE, FALSE, d)
          b <- c(FALSE, FALSE, b)
          q <- c(FALSE, FALSE, q)
        }
        # `command -v name` says what the name is and runs nothing.
        if (describes) cut(length(w))
      } else {
        break
      }
    }
    # A wrapper's option or value built from braces may be any words.
    if (built && named_line()) deny <- TRUE
    # `BASH_ENV=file` and `ENV=file` name a script a shell runs first: the
    # here-document when it is the standard input, else not read.
    if (env_script %in% c("stdin", "unread")) {
      text <- paste(cm$here, collapse = "\n")
      if (env_script == "stdin" && nzchar(text)) {
        if (nested(text)) deny <- TRUE
      } else if (named_line()) {
        deny <- TRUE
      }
    }
    if (!length(w)) {
      # A wrapper that xargs runs with no command of its own takes the
      # command from what xargs reads.
      if (fed && last != "xargs" && named_line()) deny <- TRUE
      # With no command these start a shell, which reads the standard input.
      if (last %in% ag_shell_wrapper_shells && !ran && named_line()) deny <- TRUE
      next
    }
    verb <- ag_shell_base(w[1])
    args <- w[-1]
    adyn <- d[-1]
    ab <- b[-1]
    aq <- q[-1]
    # Where the first word is an alias set earlier on the line, the text
    # it stands for is judged too, with the rest of the words after it.
    al <- ag_shell_alias_texts(w, d, work)
    if (length(al$texts)) {
      off <- work$alias_off
      work$alias_off <- c(off, al$off)
      for (text in al$texts) {
        key <- list(text, inside, away, named_any, named_line())
        if (ag_shell_read_again(alias_last, key, work, nested(text, assigned))) deny <- TRUE
      }
      work$alias_off <- off
    }
    # The paths a writing command is given are judged as the shell makes
    # them: a word with braces stands for each word it comes out as.
    args_in <- args
    adyn_in <- adyn
    ab_in <- ab
    if (any(ab) && !d[1] && !b[1] &&
        verb %in% c(any_verbs, dest_verbs, "cd", "pushd", "find", "dd", "git", "sed", "perl",
                    "ruby")) {
      bw <- ag_shell_brace_words(args, adyn, ab, aq, work)
      if (could_name(bw$many)) deny <- TRUE
      args <- bw$w
      adyn <- bw$d
      ab <- bw$b
      aq <- bw$q
    }
    # A command fed by xargs takes its paths from the rest of the pipeline,
    # and from a here-document or here-string given to xargs.
    lines <- if (fed) unlist(strsplit(cm$here, "\n", fixed = TRUE)) else character(0)
    # Whether a word of the pipeline, or a line given to xargs, is a
    # protected path.
    piped_hit <- function() {
      if (!fed) return(FALSE)
      pw <- pipe_words(cm$feed)
      key <- paste(inside, away)
      if (is.null(pw$hit[[key]])) {
        pw$hit[[key]] <- hits(pw$uniq)
        pipes[[as.character(cm$feed)]] <<- pw
      }
      pw$hit[[key]] || hits(lines)
    }
    # Whether one names a protected path.
    piped_named <- function() {
      if (!fed) return(FALSE)
      pw <- pipe_words(cm$feed)
      if (is.na(pw$named)) {
        pw$named <- names_protected(pw$uniq)
        pipes[[as.character(cm$feed)]] <<- pw
      }
      pw$named || names_protected(lines)
    }
    # Whether a word another command of the pipeline holds, or a line
    # given to xargs, is a protected write when read as a command. Each
    # word of the pipeline is judged once.
    sent_denied <- function() {
      pw <- pipe_words(cm$feed)
      key <- paste(inside, away)
      if (is.null(pw$denied[[key]])) {
        pw$denied[[key]] <- pw$uniq[vapply(pw$uniq, function(x) {
          work$sent <- !x %in% pw$kept
          on.exit(work$sent <- NULL)
          nested(x)
        }, NA)]
        pipes[[as.character(cm$feed)]] <<- pw
      }
      own <- pw$per[[match(k, pw$same)]]
      for (x in pw$denied[[key]]) if (sum(pw$words == x) > sum(own == x)) return(TRUE)
      any(vapply(unique(lines), nested, NA))
    }
    # The folder of `-t dir`, also last in a bundle (`-vt dir`) or attached
    # (`-tdir`). To rsync `-t` keeps the times and to scp it is not one.
    tdir <- character(0)
    if (verb %in% c("cp", "ln", "install", "mv")) {
      bundle <- "^-[abdfilnprsuvxDHLPTRZ]*t"
      t_at <- which(args == "--target-directory" | grepl(paste0(bundle, "$"), args))
      tdir <- c(args[t_at[t_at < length(args)] + 1L],
                sub("^--target-directory=", "", grep("^--target-directory=", args, value = TRUE)),
                sub(bundle, "", grep(paste0(bundle, "."), args, value = TRUE)))
    }
    hits_fed <- function(paths, dyn) hits(paths, dyn) || piped_hit() || (fed && inside)
    # Whether something feeds the command's standard input beside a file
    # given by name: a pipe, or a process substitution.
    pipe_fed <- isTRUE(cm$after_pipe) || ag_shell_reads_process(cm) ||
      (k > 1L && identical(p$cmds[[k - 1L]]$pipe, cm$pipe))
    from_file <- ag_shell_reads_file(cm, isTRUE(work$moved)) && !pipe_fed
    # A command that git, sed and the like are told to run, as
    # ag_shell_commands() reads it: ag_shell_told() knows the forms for both.
    if (!d[1] && !b[1]) {
      told <- ag_shell_told(verb, args, adyn, assigned)
      run_told <- function(text, vars = list()) {
        if (depth >= 3L) return(named_line())
        nested(text, vars) ||
          # What xargs reads comes after the words of the command.
          (fed && (inside || piped_named()) && ag_shell_any_write(paste(text, "x"), work))
      }
      for (text in unique(told$cmds)) if (run_told(text)) deny <- TRUE
      at <- told$words
      if (length(at) && run_told(as_text(args[at], adyn[at]), assigned)) deny <- TRUE
      if (told$opaque && named_line()) deny <- TRUE
    }

    if (d[1] || b[1]) {
      # The command itself is not resolved, or the shell builds it from
      # braces: it may be any write.
      if (named_any || inside) deny <- TRUE
    } else if (ag_shell_glob_name(w[1]) && !isTRUE(work$sent) && !isTRUE(cm$array)) {
      # The name is a pattern: the shell runs whatever file matches.
      if (named_line()) deny <- TRUE
    } else if (verb %in% c("cd", "pushd")) {
      if (names_protected(args) || known_protected(args[adyn])) inside <- TRUE
      # Where the shell now is: known for one literal folder, absolute or
      # relative without "..", and otherwise taken to be the workspace, so
      # relative writes are judged as before.
      to <- args[!startsWith(args, "-")]
      at <- if (length(to) == 1L && !adyn[match(to, args)]) locate(to) else NA_character_
      # `pushd +1` turns the stack of folders: where to is not known.
      if (verb == "pushd" && any(grepl("^[-+][0-9]", args))) at <- NA_character_
      if (identical(at, "outside")) {
        # The tool runs `sh`, which may have no `pushd`.
        if (verb == "cd" && !unsure && !cm$before %in% c("|", "||")) {
          if (cm$after == "||") stack[[length(stack)]]$held <- TRUE
          else if (!cm$after %in% c("|", "&")) away <- TRUE
        }
      } else if (is.na(at) || grepl("^/", to)) {
        back()
      }
    } else if (verb == "popd") {
      # Back to a folder that is not known: taken to be the workspace.
      back()
    } else if (verb %in% any_verbs) {
      o <- operands(verb, args, adyn)
      if (hits_fed(o$w, o$d)) deny <- TRUE
      if (length(tdir) && hits(tdir, grepl("[$`]", tdir))) deny <- TRUE
    } else if (verb %in% dest_verbs) {
      o <- operands(verb, args, adyn)
      dest <- if (length(tdir)) tdir
              else if (length(o$w)) o$w[length(o$w)]
              else character(0)
      # `-S` takes no value on a Mac: the word behind it may be the last path.
      if (verb %in% c("cp", "install", "ln") && any(args == "-S")) {
        dest <- unique(c(dest, args[length(args)]))
      }
      ddyn <- if (length(dest)) grepl("[$`]", dest) else logical(0)
      if (length(dest) && hits(dest, ddyn)) deny <- TRUE
      if (fed && (inside || piped_named())) deny <- TRUE
    } else if (verb == "dd") {
      of <- sub("^of=", "", grep("^of=", args, value = TRUE))
      if (length(of) && hits(of, grepl("[$`]", of))) deny <- TRUE
    } else if (verb %in% c("sed", "perl", "ruby")) {
      # `-i` alone or behind letters that take no value: the `i` of
      # `-MList::Util` or `-Ilib` is not one. BSD sed has `-I` as well.
      inplace <- any(grepl(if (verb == "sed") "^(--in-place|-[nErsuzabl]*[iI])"
                           else "^-[acdflnpsStTuUvwWX0-9]*i", args))
      if (inplace) {
        o <- ag_shell_script_operands(verb, args)
        # The empty suffix of BSD `sed -i ''` is no operand.
        at <- o$at[nzchar(args[o$at])]
        files <- args[at]
        fdyn <- adyn[at]
        if (!o$script && length(files)) {
          files <- files[-1]
          fdyn <- fdyn[-1]
        }
        if (hits_fed(files, fdyn)) deny <- TRUE
      }
    } else if (verb == "patch") {
      if (names_protected(c(args, cm$here)) || inside || suspect(args, adyn)) deny <- TRUE
    } else if (verb == "git") {
      own <- 1L
      while (own <= length(args) && startsWith(args[own], "-")) {
        rest <- seq.int(own, length(args))
        at <- ag_shell_run_folder("git", args[rest], adyn[rest])
        if (!is.null(at)) run_in(at$dir, at$dyn)
        own <- own + if (ag_shell_opt_takes(args[own], opts_with_arg$git)) 2L else 1L
      }
      o <- operands("git", args, adyn)
      sub_cmd <- if (length(o$w)) o$w[1] else ""
      rest <- o$w[-1]
      rdyn <- o$d[-1]
      if (sub_cmd %in% c("checkout", "restore", "rm", "mv")) {
        if (hits_fed(rest, rdyn)) deny <- TRUE
        # Files of another commit put over a whole folder (`git checkout
        # HEAD~1 .`) reach the protected ones in it. `git checkout .` only
        # undoes changes and is left alone.
        from <- ag_shell_git_source(sub_cmd, args[seq_along(args) >= own])
        if (!is.null(from) && !from$commit %in% c("HEAD", "@") &&
            (any(from$paths %in% c(":/", ":/.")) || any(held_in(from$paths)))) deny <- TRUE
      } else if (sub_cmd %in% c("apply", "am")) {
        if (names_protected(c(rest, cm$here)) || inside || suspect(rest, rdyn)) deny <- TRUE
      }
    } else if (verb == "find") {
      # Braces may build `-exec` and its command, and so may the words
      # xargs reads. The braces are judged on the words as written.
      execs_in <- ag_shell_find_execs(args_in, adyn_in)
      brace_built <- any(ag_shell_brace_option(args_in, ab_in)) ||
        (length(execs_in) && any(ab_in[seq_along(ab_in) > min(execs_in)]))
      fw <- ag_shell_find_words(args, adyn, ab, aq, assigned, if (!pastes) token, work)
      args <- fw$args
      adyn <- fw$adyn
      ab <- fw$ab
      first_expr <- which(grepl("^[-(!]", args))[1]
      paths <- if (is.na(first_expr)) args else args[seq_len(first_expr - 1L)]
      pdyn <- if (is.na(first_expr)) adyn else adyn[seq_len(first_expr - 1L)]
      exec_at <- ag_shell_find_execs(args, adyn)
      # A word that may give `-exec` and its command and cannot be
      # followed, or more such words than are followed.
      if ((brace_built || fw$loose || isTRUE(attr(exec_at, "many")) ||
           (fed && (!length(token) || pastes))) && named_line()) {
        deny <- TRUE
      }
      # A `+` ends the command only after `{}`, and a `\;` that kept its
      # backslash never does: the words behind one are still arguments.
      ends_for_sure <- function(w, end) {
        !is.na(end) && (w[end] == ";" || (w[end] == "+" && end > 1L && w[end - 1L] == "{}"))
      }
      exec_writes <- any(vapply(exec_at, function(e) {
        tail_w <- args[-seq_len(e)]
        end <- which(tail_w %in% c(";", "+", "\\;"))[1]
        inner <- if (is.na(end)) tail_w else tail_w[seq_len(end - 1L)]
        if (!length(inner)) return(FALSE)
        # `cp` stays a write wherever it copies to: the file found keeps its
        # own name there (`cp {} .` on a DESCRIPTION), `-execdir` runs beside
        # it, and `cp -l` makes a second name for it.
        ag_shell_base(inner[1]) %in% c(any_verbs, dest_verbs, "sed", "perl") &&
          !(ends_for_sure(tail_w, end) && ag_shell_exec_reads(inner, adyn[e + seq_along(inner)]))
      }, logical(1)))
      found_protected <- names_protected(paths) || piped_named() || inside || suspect(paths, pdyn)
      if (("-delete" %in% args || exec_writes) && found_protected) deny <- TRUE
      # A search by name from a folder above a protected path finds it, as
      # `find . -name DESCRIPTION` does. A command run on it is judged below as
      # if it was typed with that path.
      by_name <- list()
      if (!found_protected) {
        reach <- paths[!pdyn | !vapply(paths, safe_text, NA)]
        held <- if ((!length(paths) && !away) || any(grepl("[$`]", reach))) seq_along(protected)
                else which(held_in(reach))
        for (pk in held) {
          for (e in ag_shell_find_reach(args, find_test(pk))) {
            if (args[e] == "-delete") deny <- TRUE
            else by_name[[length(by_name) + 1L]] <- list(at = e, path = protected[pk])
          }
        }
      }
      # The command of each `-exec` is judged as a command too, so a shell
      # or a wrapper given there is read (`-exec sh -c 'rm ...' \;`).
      for (run in c(lapply(exec_at, function(e) list(at = e)), by_name)) {
        if (deny) break
        e <- run$at
        tail_w <- args[-seq_len(e)]
        tail_d <- adyn[-seq_len(e)]
        end <- which(tail_w %in% c(";", "+", "\\;"))[1]
        if (!is.na(end)) {
          tail_d <- tail_d[seq_len(end - 1L)]
          tail_w <- tail_w[seq_len(end - 1L)]
        }
        if (!length(tail_w) || ag_shell_base(tail_w[1]) == "find") next
        # `{}` stands for a path found: unknown when the search may reach a
        # protected path.
        at <- grepl("{}", tail_w, fixed = TRUE)
        if (!is.null(run$path)) {
          if (!any(at)) next
          path <- sub("/+$", "", run$path)
          if (away && length(roots)) path <- paste0(roots[1], "/", path)
          tail_w[at] <- gsub("{}", path, tail_w[at], fixed = TRUE)
        } else if (found_protected) {
          tail_w[at] <- gsub("{}", "${found}", tail_w[at], fixed = TRUE)
          tail_d <- tail_d | at
        }
        if (nested(as_text(tail_w, tail_d), assigned[names(assigned) != "found"])) deny <- TRUE
      }
    } else if (verb %in% c("source", ".")) {
      # `source <(...)` runs what the command inside prints.
      if (any(args == "<" & adyn) && named_line()) deny <- TRUE
      # A `--` before the file ends the options.
      first <- if (length(args) && args[1] == "--" && !adyn[1]) 2L else 1L
      if (length(args) >= first && ab[first] && named_line()) deny <- TRUE
      # `. /dev/stdin` runs a here-document given to it, or what its
      # standard input sends: a pipe, or the input of the command around it.
      if (length(args) >= first &&
          ag_shell_source_stdin(args[first], adyn[first], aq[first], assigned, work)) {
        text <- paste(cm$here, collapse = "\n")
        if (nzchar(text) && nested(text, assigned)) deny <- TRUE
        if ((pipe_fed || (!nzchar(text) && !from_file)) && named_line()) deny <- TRUE
      }
    } else if (verb == "alias") {
      # `alias name='cmd'`: the text runs where the name stands later.
      if (ag_shell_alias_note(args, adyn, work) && named_line()) deny <- TRUE
      for (a in grep("^[^=]+=.", args, value = TRUE)) {
        if (nested(sub("^[^=]*=", "", a), assigned)) deny <- TRUE
      }
    } else if (verb %in% c("export", "declare", "typeset", "readonly", "local")) {
      # A later shell runs the script an exported BASH_ENV names.
      if (ag_shell_env_script(args, adyn, !isFALSE(work$shell), isTRUE(work$moved)) %in% c("stdin", "unread") &&
          named_line()) deny <- TRUE
    } else if (verb %in% c("awk", "gawk", "mawk", "nawk")) {
      # The commands an awk program hands to a shell are judged as
      # commands; one it builds is not read.
      aw <- ag_shell_awk(args, adyn)
      for (text in aw$cmds) if (nested(text)) deny <- TRUE
      if (aw$opaque && named_line()) deny <- TRUE
      # Under xargs, an awk with no program takes it from what xargs reads,
      # and a program that holds the replaced text has it pasted in.
      if (fed && ag_shell_awk_fed(args, token) != "none" && named_line()) deny <- TRUE
    } else if (verb == "parallel") {
      pl <- ag_shell_parallel(args)
      if (!is.null(pl$folder)) run_in(pl$folder, grepl("[$`]", pl$folder))
      if (nzchar(pl$text)) {
        if (nested(pl$text)) deny <- TRUE
        # The items may come from the pipeline, as they do for xargs.
        fed <- TRUE
        if ((inside || piped_named() || names_protected(pl$items)) &&
            ag_shell_any_write(pl$text, work)) deny <- TRUE
      } else if (named_line()) {
        deny <- TRUE
      }
    } else if (verb %in% shells || verb %in% c("eval", "trap")) {
      sc <- if (verb %in% shells) ag_shell_script(args, cm$here, isTRUE(work$moved)) else NULL
      inner <- if (verb == "eval") paste(ag_shell_after_dashes(args), collapse = " ")
               else if (verb == "trap") ag_shell_trap(args)
               else sc$inner
      # Braces the shell expands in the words of eval or trap, or in a
      # shell's options, `-c` string or script name, are not read.
      if (any(if (verb %in% shells) ab[seq_len(min(sc$at, length(ab)))] else ab) &&
          named_line()) deny <- TRUE
      # An expansion among a shell's options, or as its script, that may
      # be `-c`, the standard input or nothing at all.
      if (verb %in% shells && ag_shell_script_unknown(sc, args, aq, assigned, work, k) &&
          named_line()) deny <- TRUE
      # A shell with no script runs what its standard input sends, which is
      # not read here: a pipe, or the input of the command around it. So
      # does one whose script is `<(...)`.
      if (!nzchar(inner) && verb %in% shells &&
          ((isTRUE(sc$stdin) && !from_file) || any(args == "<" & adyn)) &&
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
        if (pasted && sent_denied()) deny <- TRUE
      }
      if (nzchar(inner)) {
        got <- nested(inner, if (verb %in% shells) list() else assigned, all = TRUE)
        if (got$deny) deny <- TRUE
        # A `cd` in `eval` moves this shell.
        if (verb == "eval" && grepl(ag_shell_moves, inner, perl = TRUE)) {
          if (got$inside) inside <- TRUE
          back()
        }
        if (fed && (inside || piped_named()) && ag_shell_any_write(inner, work)) deny <- TRUE
      }
    }
  }
  leave()
  # A `<<` read as a shift opens a here-document in a shell without that
  # arithmetic form: a write in that reading counts too.
  again <- function(shift, docs) {
    work$aliases <- aliases_in
    ag_shell_writes_protected(cmd, protected, inside = inside_in, named_outer = named_outer,
                              depth = depth, roots = roots, away = away_in, shift = shift,
                              docs = docs, vars = vars, work = work, named_all = named_all)$deny
  }
  if (isTRUE(p$ambiguous) && shift && !deny) deny <- again(FALSE, docs)
  # And so does a write in each other reading of a here-document inside a
  # substitution, where it closes the substitution somewhere else.
  if (docs == "close") for (m in alt_docs) if (!deny) deny <- again(shift, m)
  # And a write in the line as a shell without `$'...'` reads it.
  if (!deny && shift && docs == "close") {
    plain <- ag_shell_plain_quote(cmd)
    if (!is.na(plain)) {
      work$aliases <- aliases_in
      deny <- ag_shell_writes_protected(plain, protected, inside = inside_in,
                                        named_outer = named_outer, depth = depth,
                                        roots = roots, away = away_in, vars = vars,
                                        work = work, named_all = named_all)$deny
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
#' any bundle, `-ce` included, and after `--`) or a here-document, `eval`
#' (after a leading `--`), `trap`, `env -S`, the text after `=` in an
#' `alias`, the command of each `find -exec`, `-execdir`, `-ok` and
#' `-okdir` (`-exec$x` included), the string an awk program gives to
#' `system()` or a pipe, and
#' every command substitution (`$(...)` or backticks) the shell expands: in
#' any word, an assignment's value included, in a redirection target, in a
#' here-string and in a here-document whose delimiter is not quoted. The
#' name after `function` is not a command. Where a `<<` is a shift to one
#' shell and a here-document to another (see ag_shell_parse()), or shells
#' close a substitution that holds a here-document in different places (see
#' ag_shell_close_paren()), the commands of every reading are given, and
#' so are those of a line with `$'` as a shell without ANSI-C quoting reads
#' it (see ag_shell_plain_quote()). A shell or `source` given `/dev/stdin`
#' as its script reads a here-document fed to it, and so does a shell with
#' `BASH_ENV=/dev/stdin` before it. The words after `command -v` are
#' looked up, not run, and are not commands, and neither are the words of
#' a `case` pattern. Where a command starts with the name of an alias set
#' earlier on the line, the alias's text is read with the rest of the
#' words after it. A find word that is one variable given one written-out
#' value on the line is read as that value. Text
#' written to a file and never
#' expanded (a here-document with a quoted delimiter fed to `cat`, say) and
#' words inside code are not commands.
#'
#' A command whose name cannot be read comes back with `dyn = TRUE`. With no
#' `why` it is reported as `dynamic_command`: a shell with an expansion
#' among its options or as its script that may be `-c`, the standard input
#' or nothing at all (`x=-c; sh $x 'cmd'`, `sh $x`; not a variable the line
#' sets for sure to a plain name, nor one only the world outside the line
#' can have set when it cannot come to nothing), a find with a word that
#' may be an `-exec` the reader cannot follow (see ag_shell_find_words()
#' and ag_shell_find_execs()), and an `alias` with a name the shell builds
#' or zsh's `-g` or `-s`. For
#' the other cases found here it has a `why`: `shell_reads_pipe` (a shell with no script
#' and no `-c`, wherever it stands: under the tool its standard input is
#' never a terminal, so it runs what a pipe, a process substitution or the
#' command around it feeds it, as in `sh -c 'sh'`, `eval sh`, a function
#' body or a find `-exec`; not when a file given by name is its input and
#' no pipe feeds it, `sh < run.sh`, and not with `--version` or `--help`;
#' `source <(...)`; a shell or `source` that reads `/dev/stdin`, in any
#' spelling, with no here-document; `BASH_ENV` or `ENV` set to the standard
#' input or to a value the shell builds, `ENV` only on a line that names a
#' shell; `BASH_ENV` mentioned in any way but `BASH_ENV=file`, `$BASH_ENV`
#' and `unset BASH_ENV`; and `xargs sh -c` with no script),
#' `unclosed_substitution` (a `$(`, `${` or backtick with no close, after
#' which the words cannot be told apart), `brace_expansion` (a name the shell builds from
#' braces, `{}` filled in by `find` or `xargs`, a shell script or awk
#' program that xargs pastes what it reads into, or a word built by braces
#' outside quotes where it may be an option or a command: among a wrapper's
#' options and values, in a shell's options, `-c` string or script name, in
#' the words of `eval` and `trap`, and in a find where it may give `-exec`)
#' and `awk_command` (an awk
#' program that runs a command it builds). A wrapper that xargs runs with
#' no command of its own (`xargs env`) takes the command from what xargs
#' reads and comes back with no `why`, and so do an awk with no program
#' and a find under xargs (`xargs awk`, `xargs find`).
#' @param cmd A command line.
#' @param depth Nesting depth, to stop at 4.
#' @param work The work the readings may still use (see ag_shell_work());
#'   callers leave it alone. A reading with none left comes back as one
#'   command that is nested too deep.
#' @param shift Whether a `<<` inside arithmetic is read as a shift; the
#'   second reading is made here, so callers leave it alone.
#' @param docs How a here-document inside a substitution is read (see
#'   ag_shell_close_paren()); the other readings are made here too.
#' @param vars Variables set by the command this one is nested in (see
#'   ag_shell_assigned()).
#' @return A list of commands, each a list of `verb` (the command's name
#'   without its folder), `args` (its words after the name), `dyn` (whether
#'   the name itself is left to the shell), `here` (here-document text fed
#'   to it) and, when its standard input is a file given by name, `file_in`.
#' @noRd
ag_shell_commands <- function(cmd, depth = 0L, shift = TRUE, docs = "close", work = NULL,
                              vars = list()) {
  top <- is.null(work)
  work <- ag_shell_work(work, cmd)
  aliases_in <- work$aliases
  # Deeper than this is not read, and neither is a line whose readings
  # have used up the work allowed; it comes back as one command whose name
  # is unknown, so the risk check cannot pass it by having seen nothing.
  if (depth > 3L || work$left < 0) {
    return(list(list(verb = "", args = character(0), dyn = TRUE, here = NULL, too_deep = TRUE)))
  }
  p <- ag_shell_parse(cmd, shift, docs, work)
  if (top) ag_shell_note_arith(p$cmds, work)
  alias_last <- new.env(parent = emptyenv())
  alt_docs <- p$alt_docs
  assigned <- ag_shell_assigned(p$cmds, vars)
  keywords <- c("!", "{", "}", "if", "then", "else", "elif", "fi", "do", "done", "while",
                "until", "for", "in", "case", "esac", "select", "function")
  shells <- c("sh", "bash", "zsh", "dash", "ksh", "ash", "mksh", "rbash")
  awks <- c("awk", "gawk", "mawk", "nawk")
  unclosed <- isTRUE(p$unclosed)
  substitutions <- function(x) {
    r <- ag_shell_substitutions(x, docs)
    if (r$unclosed) unclosed <<- TRUE
    if (length(r$alt)) alt_docs <<- union(alt_docs, r$alt)
    r$inner
  }
  unread <- function(verb, args, why) {
    one <- list(verb = verb, args = args, dyn = TRUE, here = character(0))
    one$why <- why
    list(one)
  }
  # The commands of one simple command, given as words. `b` says which
  # words hold braces outside quotes, `piped` whether an earlier command of
  # the same pipeline feeds it, and `file_in` whether its standard input is
  # a file given by name.
  # `execs` says whether the commands of a find's `-exec` are read: they are
  # not when the words are themselves one, since the loop that gave them
  # reads every `-exec` of the line. `k` is the command's place on the line.
  emit <- function(w, d, b, q, here, piped, file_in = FALSE, execs = TRUE, k = NA_integer_) {
    out <- list()
    token <- NULL        # what an xargs before the command replaces, if set
    pastes <- FALSE      # xargs puts every word it reads in one place (`-J`)
    by_xargs <- FALSE    # an xargs runs the command, with words it reads
    last <- ""           # the wrapper read last
    env_script <- "none" # what an assignment of BASH_ENV or ENV names
    built <- FALSE       # a wrapper's option or value came from braces
    describes <- FALSE   # `command -v`: the words after it are not run
    ran <- FALSE         # an option gave the wrapper its command
    cut <- function(k) {
      drop <- seq_len(min(k, length(w)))
      if (any(b[drop])) built <<- TRUE
      w <<- w[-drop]; d <<- d[-drop]; b <<- b[-drop]; q <<- q[-drop]
    }
    # The words as ag_shell_wrapper_order() gives them, with the shell that
    # takes the last ones put before them.
    reorder <- function(o) {
      put <- function(x, sh) {
        x <- x[o$at]
        if (is.na(o$sh)) x else append(x, sh, after = o$sh)
      }
      if (any(b[!seq_along(b) %in% o$at])) built <<- TRUE
      w <<- put(w, "sh"); d <<- put(d, FALSE); b <<- put(b, FALSE); q <<- put(q, FALSE)
    }
    note_env <- function(x, dyn) {
      env_script <<- ag_shell_env_worse(env_script,
                                        ag_shell_env_script(x, dyn, !isFALSE(work$shell),
                                                            isTRUE(work$moved)))
    }
    repeat {
      if (!length(w)) break
      if (w[1] == "function" && !d[1]) {
        # `function name { ...; }`: the name is defined here, not run.
        cut(2L)
      } else if (w[1] == "coproc" && !d[1]) {
        cut(ag_shell_coproc(w))
      } else if (w[1] %in% keywords && !d[1]) {
        cut(1L)
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1])) {
        note_env(w[1], d[1])
        cut(1L)
      } else if (!d[1] && ag_shell_base(w[1]) %in% ag_shell_wrappers) {
        verb <- ag_shell_base(w[1])
        # `./script` is a file of the workspace, which starts no shell.
        if (grepl("^[^/]+/", w[1])) ran <- TRUE
        out[[length(out) + 1L]] <- list(verb = verb, args = w[-1], dyn = FALSE,
                                         here = character(0))
        cut(1L)
        reorder(ag_shell_wrapper_order(verb, w))
        last <- verb
        if (verb == "xargs") by_xargs <- TRUE
        takes <- ag_shell_opts_with_arg[[verb]]
        # A wrapper's options, and for env its assignments and a lone `-`.
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && (w[1] == "-" ||
                                                grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1]))))) {
          # `env -S 'cmd args'` and `script -c 'cmd'` run the string as a
          # command.
          sp <- ag_shell_run_option(verb, w)
          if (!is.na(sp$text)) ran <- TRUE
          if (!is.na(sp$text)) out <- c(out, ag_shell_commands(sp$text, depth + 1L, work = work))
          if (verb == "xargs" && !is.na(tk <- ag_shell_xargs_token(w))) {
            token <- c(token, tk)
            if (isTRUE(attr(tk, "all"))) pastes <- TRUE
          }
          if (verb == "env") note_env(w[1], d[1])
          if (verb == "command" && grepl("^-[A-Za-z]*[vV]", w[1])) describes <- TRUE
          cut(if (ag_shell_opt_takes(w[1], takes) || sp$separate) 2L else 1L)
        }
        if (length(w) && verb %in% names(ag_shell_wrapper_operands)) {
          cut(ag_shell_wrapper_operands[[verb]])
        }
        # `flock file -c 'cmd'` gives the string to a shell.
        if (verb == "flock" && length(w) && w[1] %in% c("-c", "--command")) {
          w <- c("sh", "-c", w[-1])
          d <- c(FALSE, d)
          b <- c(FALSE, b)
          q <- c(FALSE, q)
        }
        # `watch 'cmd args'` gives the string to a shell.
        if (verb == "watch" && length(w) == 1L) {
          w <- c("sh", "-c", w)
          d <- c(FALSE, FALSE, d)
          b <- c(FALSE, FALSE, b)
          q <- c(FALSE, FALSE, q)
        }
        # `command -v name` says what the name is and runs nothing.
        if (describes) return(out)
      } else {
        break
      }
    }
    # An option or a value of a wrapper that the shell builds from braces
    # may be any words: `env {-S,'cmd'}`, `timeout {5,sh} -c 'cmd'`.
    if (built) out <- c(out, unread(last, character(0), "brace_expansion"))
    # `BASH_ENV=file` and `ENV=file` name a script a shell runs first. One
    # that is the standard input is the here-document, or is not read.
    if (env_script %in% c("stdin", "unread")) {
      text <- paste(here, collapse = "\n")
      if (env_script == "stdin" && nzchar(text)) {
        out <- c(out, ag_shell_commands(text, depth + 1L, work = work))
      } else {
        out <- c(out, unread("", character(0), "shell_reads_pipe"))
      }
    }
    if (!length(w)) {
      # A wrapper that xargs runs with no command of its own takes the
      # command from what xargs reads: `... | xargs env`.
      if (by_xargs && last != "xargs") out <- c(out, unread(last, character(0), NULL))
      # With no command these start a shell, which reads the standard input.
      if (last %in% ag_shell_wrapper_shells && !ran) {
        out <- c(out, unread(last, character(0), "shell_reads_pipe"))
      }
      return(out)
    }
    verb <- ag_shell_base(w[1])
    args <- w[-1]
    adyn <- d[-1]
    ab <- b[-1]
    aq <- q[-1]
    # Where the first word is an alias set earlier on the line, the text
    # it stands for is read too, with the rest of the words after it.
    al <- ag_shell_alias_texts(w, d, work)
    if (length(al$texts)) {
      off <- work$alias_off
      work$alias_off <- c(off, al$off)
      for (text in al$texts) {
        out <- c(out, ag_shell_read_again(alias_last, text, work, ag_shell_commands(
          text, depth + 1L, work = work, vars = assigned)))
      }
      work$alias_off <- off
    }
    # A name the shell builds from braces, `{curl,http://x}`, or one that
    # find or xargs fills in, `{}`, is not known here.
    braces <- !d[1] && (grepl("\\{[^}]*(,|\\.\\.)[^}]*\\}", w[1]) || grepl("{}", w[1], fixed = TRUE))
    # A name with a pattern in it runs whatever file matches: `/bin/r?`.
    globbed <- !d[1] && ag_shell_glob_name(w[1]) &&
      !(!is.na(k) && isTRUE(p$cmds[[k]]$array))
    one <- list(verb = verb, args = args, dyn = d[1] || braces || globbed, here = here)
    if (braces) one$why <- "brace_expansion"
    if (file_in && !piped) one$file_in <- TRUE
    if (any(ab)) one$brace <- ab
    out[[length(out) + 1L]] <- one
    if (d[1] || braces || globbed) return(out)
    # The standard input is a file given by name, which a shell with no
    # script reads as it would a script operand. zsh gives the command the
    # pipe as well when both are there.
    from_file <- file_in && !piped
    # The file of `.` or `source`: a `--` before it ends the options.
    src <- if (length(args) && args[1] == "--" && !adyn[1]) 2L else 1L
    if (verb %in% shells) {
      sc <- ag_shell_script(args, here, isTRUE(work$moved))
      # Braces the shell expands in the options, the `-c` string or the
      # script name give words that are not read here: `sh {-c,'cmd'}`.
      if (any(ab[seq_len(min(sc$at, length(ab)))])) {
        out <- c(out, unread(verb, args, "brace_expansion"))
      }
      # An expansion among the options, or as the script, that may be
      # `-c`, the standard input or nothing at all: `x=-c; sh $x 'cmd'`,
      # `sh $x` with a pipe.
      if (ag_shell_script_unknown(sc, args, aq, assigned, work, k)) {
        out <- c(out, unread(verb, args, NULL))
      }
      # Under xargs, a `-c` with no script takes it from what xargs reads,
      # and a script that holds the replaced text has it pasted in.
      if (by_xargs && !sc$stdin && any(grepl("^-[A-Za-z]*c", args)) && !nzchar(sc$inner)) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      } else if (length(token) && nzchar(sc$inner) &&
                 any(vapply(token[nzchar(token)], grepl, NA, x = sc$inner, fixed = TRUE))) {
        out <- c(out, unread(verb, args, "brace_expansion"))
      }
      if (nzchar(sc$inner)) out <- c(out, ag_shell_commands(sc$inner, depth + 1L, work = work))
      # A shell with no script runs whatever its standard input sends, and
      # under the tool that is never a terminal: a pipe (`echo 'git push' |
      # bash -s`), or the input of the command around it (`sh -c 'sh'`,
      # `eval sh`, a function body, a find `-exec`, after `exec <<E`).
      # So does one whose script is a process substitution, `sh <(...)`.
      else if ((sc$stdin && !from_file) || any(args == "<" & adyn)) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      }
    } else if (verb == "eval") {
      if (any(ab)) out <- c(out, unread(verb, args, "brace_expansion"))
      inner <- paste(ag_shell_after_dashes(args), collapse = " ")
      if (nzchar(inner)) {
        out <- c(out, ag_shell_commands(inner, depth + 1L, work = work, vars = assigned))
      }
    } else if (verb == "parallel") {
      # With no command of its own, the items it reads are the commands.
      pl <- ag_shell_parallel(args)
      out <- c(out, if (nzchar(pl$text)) ag_shell_commands(pl$text, depth + 1L, work = work)
                    else unread(verb, args, NULL))
    } else if (verb == "trap") {
      if (any(ab)) out <- c(out, unread(verb, args, "brace_expansion"))
      inner <- ag_shell_trap(args)
      if (nzchar(inner)) {
        out <- c(out, ag_shell_commands(inner, depth + 1L, work = work, vars = assigned))
      }
    } else if (verb == "alias") {
      # `alias name='cmd'`: sh, dash and zsh put the text in place of the
      # name where a later command starts with it. zsh's `-g` and `-s`
      # forms are not followed.
      if (ag_shell_alias_note(args, adyn, work)) out <- c(out, unread(verb, args, NULL))
      for (a in grep("^[^=]+=.", args, value = TRUE)) {
        out <- c(out, ag_shell_commands(sub("^[^=]*=", "", a), depth + 1L, work = work,
                                        vars = assigned))
      }
    } else if (verb %in% c("export", "declare", "typeset", "readonly", "local")) {
      # A later shell runs the script an exported BASH_ENV names.
      if (ag_shell_env_script(args, adyn, !isFALSE(work$shell), isTRUE(work$moved)) %in% c("stdin", "unread")) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      }
    } else if (verb %in% c("source", ".") && any(args == "<" & adyn)) {
      # `source <(...)` runs what the command inside prints.
      out <- c(out, unread(verb, args, "shell_reads_pipe"))
    } else if (verb %in% c("source", ".") && length(args) >= src && ab[src]) {
      out <- c(out, unread(verb, args, "brace_expansion"))
    } else if (verb %in% c("source", ".") && length(args) >= src &&
               ag_shell_source_stdin(args[src], adyn[src], aq[src], assigned, work)) {
      # `. /dev/stdin` runs a here-document given to it, or what its
      # standard input sends: a pipe, or the input of the command around it.
      text <- paste(here, collapse = "\n")
      if (nzchar(text)) {
        out <- c(out, ag_shell_commands(text, depth + 1L, work = work, vars = assigned))
      }
      if (piped || (!nzchar(text) && !from_file)) {
        out <- c(out, unread(verb, args, "shell_reads_pipe"))
      }
    } else if (verb == "find") {
      # Braces may build `-exec` and its command: `find . {-exec,sh,-c,'cmd',';'}`.
      if (any(ag_shell_brace_option(args, ab))) out <- c(out, unread(verb, args, "brace_expansion"))
      # Under xargs the words it reads may be an `-exec` and its command.
      if (by_xargs && (!length(token) || pastes)) out <- c(out, unread(verb, args, NULL))
      fw <- ag_shell_find_words(args, adyn, ab, aq, assigned, if (!pastes) token, work)
      exec_at <- if (execs) ag_shell_find_execs(fw$args, fw$adyn)
      # A word that may give `-exec` and its command and cannot be
      # followed, or more such words than are followed.
      if (execs && (fw$loose || isTRUE(attr(exec_at, "many")))) {
        out <- c(out, unread(verb, args, NULL))
      }
      for (e in exec_at) {
        at <- seq_along(fw$args) > e
        end <- which(at & fw$args %in% c(";", "+", "\\;"))[1]
        if (!is.na(end)) at <- at & seq_along(fw$args) < end
        if (any(at)) {
          out <- c(out, emit(fw$args[at], fw$adyn[at], fw$ab[at], fw$aq[at], character(0), FALSE,
                             execs = FALSE, k = k))
        }
      }
    } else if (verb %in% awks) {
      aw <- ag_shell_awk(args, adyn)
      for (s in aw$cmds) out <- c(out, ag_shell_commands(s, depth + 1L, work = work))
      if (aw$opaque) out <- c(out, unread(verb, args, "awk_command"))
      # Under xargs, an awk with no program takes it from what xargs reads,
      # and a program that holds the replaced text has it pasted in.
      fed_awk <- if (by_xargs) ag_shell_awk_fed(args, token) else "none"
      if (fed_awk == "read") out <- c(out, unread(verb, args, NULL))
      if (fed_awk == "pasted") out <- c(out, unread(verb, args, "brace_expansion"))
    } else if (verb %in% c("sed", "git", "sort", "rg", "make")) {
      told <- ag_shell_told(verb, args, adyn, assigned)
      for (s in unique(told$cmds)) out <- c(out, ag_shell_commands(s, depth + 1L, work = work))
      if (told$opaque) out <- c(out, unread(verb, args, "sed_command"))
      at <- told$words
      if (length(at)) {
        out <- c(out, emit(args[at], adyn[at], ab[at], aq[at], character(0), FALSE, execs = execs, k = k))
      }
    }
    out
  }
  out <- list()
  # `BASH_ENV`, or `ENV` on a line that names a shell, set in a way that is
  # not read: a shell may run a script the line names nowhere else.
  if (top && isTRUE(work$env_unread)) out <- unread("", character(0), "shell_reads_pipe")
  # `PS4` set in a way that is not read: a shell that traces its commands
  # runs the substitutions in it.
  if (top && isTRUE(work$ps4_unread)) out <- c(out, unread("", character(0), NULL))
  # Preserve evaluation order while collecting the results. Repeatedly
  # concatenating the growing list copies every earlier command each time.
  parts <- list(out)
  # Where the finds of each pipeline start, for what an xargs behind them runs.
  found <- list()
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
    # So can a word that is evaluated later: as arithmetic, or as PS4.
    live <- c(w[d], targets[cm$redir_dyn %ag||% logical(0)],
              cm$here[cm$here_dyn %ag||% logical(0)], ag_shell_late_texts(w, d, work))
    for (s in substitutions(live)) {
      parts[[length(parts) + 1L]] <- ag_shell_commands(s, depth + 1L, work = work, vars = assigned)
    }
    # A case pattern is matched, not run.
    if (isTRUE(cm$pattern)) next
    # The list of a `for`, `select` or `case` is words, not a command, also
    # after `do`, `then` and the like.
    head <- which(d | cm$quoted %ag||% FALSE |
                    !w %in% c("do", "then", "else", "elif", "{", "!", "time"))[1]
    if (!is.na(head) && !d[head] && w[head] %in% c("for", "select", "case")) next
    # Fed by a pipe: the command after `|`, and any command in a group the
    # pipe feeds (`... | (sh)`, `... | while read l; do sh; done`).
    # A process substitution as standard input (`sh < <(...)`) feeds it too.
    piped <- isTRUE(cm$after_pipe) || (k > 1L && identical(p$cmds[[k - 1L]]$pipe, cm$pipe)) ||
      ag_shell_reads_process(cm)
    ran <- emit(
      w, d, cm$brace, cm$quoted %ag||% rep(FALSE, length(w)), cm$here, piped,
      ag_shell_reads_file(cm, isTRUE(work$moved)), k = k)
    ran_verbs <- vapply(ran, `[[`, "", "verb")
    feed <- as.character(cm$feed)
    by <- which(ran_verbs %in% c("xargs", "parallel"))[1]
    if (!is.na(by) && !is.null(found[[feed]])) {
      for (j in which(ran_verbs %in% ag_shell_removers & seq_along(ran) > by)) ran[[j]]$found <- found[[feed]]
    }
    for (one in ran[ran_verbs == "find"]) {
      from <- if (is.null(one$brace)) one$args else ag_shell_unbrace(one$args, one$brace)$w
      found[[feed]] <- c(found[[feed]], list(ag_shell_find_from(from)))
    }
    parts[[length(parts) + 1L]] <- ran
  }
  out <- do.call(c, parts)
  # The words after a substitution with no close were not told apart: say
  # so, so that a risk check cannot pass the line by having seen nothing.
  if (unclosed) out <- c(out, unread("", character(0), "unclosed_substitution"))
  # A `<<` read as a shift opens a here-document in a shell without that
  # arithmetic form: the commands of that reading count too.
  if (isTRUE(p$ambiguous) && shift) {
    work$aliases <- aliases_in
    out <- c(out, ag_shell_commands(cmd, depth, shift = FALSE, docs = docs, work = work,
                                    vars = vars))
  }
  # So do the commands of each other reading of a here-document inside a
  # substitution, where it closes the substitution somewhere else.
  if (docs == "close") {
    for (m in alt_docs) {
      work$aliases <- aliases_in
      out <- c(out, ag_shell_commands(cmd, depth, shift = shift, docs = m, work = work,
                                      vars = vars))
    }
  }
  # And the commands of the line as a shell without `$'...'` reads it.
  if (shift && docs == "close") {
    plain <- ag_shell_plain_quote(cmd)
    if (!is.na(plain)) {
      work$aliases <- aliases_in
      out <- c(out, ag_shell_commands(plain, depth, work = work, vars = vars))
    }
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
  # `/dev/stdin` as the script is the here-document.
  files <- a[!startsWith(a, "-") & !(seq_along(a) %in% (e_at + 1L)) & !ag_shell_is_stdin(a)]
  if (!length(code) && !length(files)) code <- c$here
  code
}

#' Whether a word names the root, the home folder or a folder above the
#' workspace, however spelled (`//`, `/.`, `../..`); with `deep`, for a command
#' that takes all beneath, also a system folder down to two steps (`/etc`,
#' `/usr/local`) or a folder directly in the home folder.
#' @noRd
ag_shell_far <- function(x, deep = FALSE) {
  x <- sub("^(\\$HOME|\\$\\{HOME\\})(?=/|$)", "~", x, perl = TRUE)
  system_dirs <- c("applications", "bin", "boot", "dev", "etc", "home", "lib", "lib64", "library",
                   "opt", "private", "proc", "root", "sbin", "sys", "system", "users", "usr",
                   "var", "volumes")
  # Only the few words that may be one are taken apart. What another variable
  # holds is not known.
  full <- grepl(paste0("^(~|/+(\\*|$|(", paste(system_dirs, collapse = "|"), ")(/|$)))"), x,
                ignore.case = TRUE) | (startsWith(x, "/") & grepl("/\\.\\.?(/|$)", x))
  up <- !grepl("^[/~$]", x) & grepl("(^|/)(\\.\\.?|\\*)/*$", x)
  x <- unique(x[full | up])
  any(vapply(x, function(p) {
    at <- if (startsWith(p, "/")) "/" else if (startsWith(p, "~")) "~" else "."
    s <- strsplit(p, "/", fixed = TRUE)[[1]]
    if (at == "~") s <- s[-1]
    out <- character(0)
    for (one in s[nzchar(s) & s != "."]) {
      if (one == ".." && length(out) && out[length(out)] != "..") out <- out[-length(out)]
      else if (one != ".." || at != "/") out <- c(out, one)
    }
    n <- length(out)
    if (n && out[n] == "*") n <- n - 1L
    out <- out[seq_len(n)]
    if (at == ".") return(n > 0L && all(out == ".."))
    if (!n) return(TRUE)
    if (at == "~") return(any(out == "..") || (deep && n == 1L))
    deep && n <= 2L && tolower(out[1]) %in% system_dirs
  }, NA))
}

# The words that make a package manager fetch, by its name: its subcommand, or
# two words where the first is a group (`uv pip install`). A `*` stands for any
# word (`npm init x`), and "" for no subcommand at all (`yarn`). Words that
# work with what is there already (`npm run`, `cargo build`) are not here.
ag_shell_fetching <- local({
  dnf <- c("install", "reinstall", "localinstall", "groupinstall", "update", "upgrade", "downgrade",
           "download", "makecache", "check-update", "distro-sync", "builddep", "group install")
  conda <- c("install", "create", "update", "upgrade", "env create", "env update")
  apt <- c("install", "reinstall", "update", "upgrade", "dist-upgrade", "full-upgrade", "build-dep",
           "source", "download")
  image <- c("pull", "image pull", "compose pull")
  list(npm = c("install", "i", "in", "add", "ci", "clean-install", "install-test", "it",
               "install-ci-test", "cit", "update", "up", "upgrade", "exec", "x", "create *", "init *"),
       yarn = c("", "add", "install", "up", "upgrade", "dlx", "global add", "create *"),
       pnpm = c("add", "install", "i", "update", "up", "upgrade", "fetch", "dlx", "create *"),
       bun = c("add", "install", "i", "update", "x", "create *"),
       npx = "*", bunx = "*", pnpx = "*", uvx = "*",
       pip = c("install", "download", "wheel"),
       pipx = c("install", "upgrade", "upgrade-all", "reinstall", "reinstall-all", "inject", "run"),
       pipenv = c("install", "update", "upgrade", "sync", "lock"),
       poetry = c("install", "add", "update", "lock", "sync", "self add", "self update"),
       pdm = c("install", "add", "update", "lock", "sync"),
       uv = c("add", "sync", "lock", "pip install", "pip sync", "pip compile", "tool install",
              "tool upgrade", "tool run", "python install"),
       conda = conda, mamba = conda, micromamba = conda, dnf = dnf, yum = dnf, microdnf = dnf,
       zypper = c("install", "in", "update", "up", "refresh", "ref"),
       apk = c("add", "fetch", "update", "upgrade"), apt = apt, `apt-get` = apt, aptitude = apt,
       brew = c("install", "reinstall", "fetch", "tap", "update", "upgrade"),
       gem = c("install", "fetch", "update"),
       bundle = c("", "install", "update", "add", "lock"), bundler = c("", "install", "update", "add", "lock"),
       cargo = c("install", "add", "fetch", "update"),
       rustup = c("update", "install", "toolchain install", "target add", "component add"),
       go = c("get", "mod download"), composer = c("install", "update", "require", "create-project"),
       docker = image, podman = image)
})

# The options that take the word behind them, before a package manager's
# subcommand: long ones by any of them, short ones by the manager.
ag_shell_fetching_takes <- c(
  "--prefix", "--workspace", "--registry", "--cwd", "--dir", "--filter", "--directory", "--project",
  "--cache-dir", "--config", "--config-file", "--enablerepo", "--disablerepo", "--repo", "--releasever",
  "--installroot", "--option", "--target-release", "--repository", "--root", "--proxy", "--log",
  "--timeout", "--retries", "--loglevel", "--cache", "--userconfig", "--python", "--color", "--gemfile")
ag_shell_fetching_short <- list(
  npm = c("-w", "-C"), pnpm = c("-C", "-F"), yarn = character(0), poetry = c("-C", "-P"), pdm = c("-c", "-p"),
  dnf = "-c", yum = "-c", microdnf = "-c", apt = c("-o", "-c", "-t"), `apt-get` = c("-o", "-c", "-t"),
  aptitude = c("-o", "-t"), apk = c("-X", "-p"), cargo = c("-C", "-Z"), go = "-C", composer = "-d",
  npx = c("-p", "--package", "-w"), bunx = c("-p", "--package"), docker = c("-H", "-c", "-l"),
  uvx = c("-p", "--from", "--with"))

#' Whether a package manager's command line fetches from the network
#' @param v The command.
#' @param a Its words.
#' @noRd
ag_shell_fetches <- function(v, a) {
  if (grepl("^pip[0-9.]*$", v)) v <- "pip"
  words <- ag_shell_fetching[[v]]
  if (is.null(words)) return(FALSE)
  takes <- c(ag_shell_fetching_takes, ag_shell_fetching_short[[v]])
  bare <- character(0)
  opts <- character(0)
  while (length(a) && length(bare) < 2L) {
    if (startsWith(a[1], "-")) {
      if (!length(bare)) opts <- c(opts, a[1])
      a <- a[-seq_len(min(length(a), if (a[1] %in% takes) 2L else 1L))]
    } else if (v == "yarn" && !length(bare) && a[1] == "workspace") {
      # `yarn workspace web add x` runs `add` in a part of the repository.
      a <- a[-seq_len(min(2L, length(a)))]
    } else if (v %in% c("cargo", "rustup") && !length(bare) && startsWith(a[1], "+")) {
      # The toolchain: `cargo +nightly fetch`.
      a <- a[-1]
    } else {
      bare <- c(bare, a[1])
      a <- a[-1]
    }
  }
  if (!length(bare)) {
    return("" %in% words && !any(opts %in% c("-v", "-V", "--version", "-h", "--help")))
  }
  # A runner told to use only what is installed.
  if ("*" %in% words) return(!any(opts %in% c("--no-install", "--no", "--offline")))
  # `go install ./cmd` builds what is here, `go install x@latest` fetches it.
  if (v == "go" && bare[1] %in% c("install", "run")) {
    return(any(grepl("^[^-].*@", c(bare[-1], if (bare[1] == "install") a))))
  }
  any(c(bare[1], paste(bare, collapse = " "), if (length(bare) > 1L) paste(bare[1], "*")) %in% words)
}

#' Whether a python command line runs a package manager that fetches, as
#' `python -m pip install` and `python -m uv pip install` do
#' @param a The words after `python`.
#' @noRd
ag_shell_python_fetches <- function(a) {
  # pip in any place is enough: `python -m uv pip install`.
  if ("install" %in% a && ((any(grepl("^-[A-Za-z]*m$", a)) && any(a %in% c("pip", "pip3"))) ||
                           any(grepl("^-[A-Za-z]*mpip3?$", a)))) return(TRUE)
  # The module: the options before it are python's own.
  while (length(a) && startsWith(a[1], "-")) {
    if (grepl("^-[A-VY-Zabd-ln-z]*c", a[1])) return(FALSE)
    if (grepl("^-[A-VY-Zabd-ln-z]*m", a[1])) {
      a <- c(if (!grepl("m$", a[1])) sub("^-[A-Za-z]*?m", "", a[1], perl = TRUE), a[-1])
      return(length(a) > 0L && ag_shell_fetches(a[1], a[-1]))
    }
    a <- a[-seq_len(min(length(a), if (a[1] %in% c("-W", "-X")) 2L else 1L))]
  }
  FALSE
}

#' Words with each brace expansion written out
#' @param w Words.
#' @param b Whether each holds braces outside quotes.
#' @return A list: `w`, the words, and `lost`, whether one that comes out as
#'   too many words to write out may be the root or a folder outside: it starts
#'   as such a path does, or has a ".." step. It stays as it is.
#' @noRd
ag_shell_unbrace <- function(w, b) {
  made <- as.list(w)
  at <- which(b)
  read <- at[seq_len(min(length(at), 16L))]
  made[read] <- lapply(w[read], ag_shell_braces, max = 1024L)
  none <- vapply(made, is.null, NA)
  made[none] <- as.list(w[none])
  none[setdiff(at, read)] <- TRUE
  list(w = as.character(unlist(made)), lost = any(grepl("^[/~$.{]|[/{,][.][.]", w[none])))
}

ag_shell_removers <- c("rm", "rmdir", "unlink", "shred")

#' The folders a find starts from
#' @param a The words after `find`.
#' @noRd
ag_shell_find_from <- function(a) {
  a <- a[!a %in% c("-H", "-L", "-P")]
  a[cumsum(grepl("^[-(!]", a)) == 0L]
}

#' Whether a find gives what it finds (`{}`) to a command that removes it:
#' the command of an `-exec` or the like, also behind a wrapper or in a shell
#' it starts
#' @param a The words after `find`.
#' @noRd
ag_shell_find_removes <- function(a) {
  ends <- which(a %in% c(";", "+", "\\;"))
  for (e in which(a %in% c("-exec", "-execdir", "-ok", "-okdir"))) {
    end <- c(ends[ends > e], length(a) + 1L)[1]
    inner <- a[seq_along(a) > e & seq_along(a) < end]
    if (!any(grepl("{}", inner, fixed = TRUE))) next
    text <- paste(shQuote(inner, type = "sh"), collapse = " ")
    if (any(vapply(ag_shell_commands(text), function(c) c$verb %in% ag_shell_removers, NA))) return(TRUE)
  }
  FALSE
}

#' The first risk a command line carries, by rule: `irreversible` (it reaches
#' outside the workspace or cannot be undone) and `network` (it fetches or
#' installs from the network), each the name of what matched or `NA`; and
#' `opaque`, why a command could not be read (`dynamic_command`,
#' `nested_too_deep`, `shell_reads_pipe`, `unclosed_substitution`,
#' `brace_expansion`, `awk_command` or `sed_command`)
#' or `NA`. Only
#' commands the line runs are judged (see ag_shell_commands()), and R code
#' those commands run, for package installs and for system() calls of a
#' network tool.
#' @noRd
ag_shell_risks <- function(cmd) {
  irreversible <- NA_character_
  network <- NA_character_
  first <- function(cur, x) if (is.na(cur)) x else cur
  fetch <- c("curl", "wget", "ssh", "scp", "sftp", "nc", "ncat", "netcat", "ftp", "telnet")
  sub_of <- function(a) {
    # The first word that is neither an option of git's own nor its value.
    while (length(a) && startsWith(a[1], "-")) {
      a <- a[-seq_len(min(length(a), if (a[1] %in% ag_shell_opts_with_arg$git) 2L else 1L))]
    }
    if (length(a)) a[1] else ""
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
    # Braces outside quotes are written out as the shell does. Words too many
    # to write out may name a folder outside.
    lost <- FALSE
    if (any(c$brace) && v %in% c("rm", "find", "dd", "chmod", "chown", "chgrp")) {
      made <- ag_shell_unbrace(a, c$brace)
      a <- made$w
      lost <- made$lost
    }
    if (v %in% c("sudo", "doas")) irreversible <- first(irreversible, "sudo")
    if (v == "git") {
      s <- sub_of(a)
      if (s == "push") irreversible <- first(irreversible, "git_push")
      if (s == "remote") irreversible <- first(irreversible, "git_remote")
      if (s == "config" && any(a %in% c("--global", "--system")))
        irreversible <- first(irreversible, "git_config_global")
      if (s %in% c("clone", "fetch", "pull", "ls-remote") ||
          (s == "submodule" && any(a[!startsWith(a, "-")][-1] %in% c("add", "update")))) {
        network <- first(network, "git_fetch")
      }
    }
    if (v == "rm" && (lost || ag_shell_far(a, any(grepl("^(-[A-Za-z]*[rR]|--recursive)", a)))))
      irreversible <- first(irreversible, "rm_root")
    if (v == "find" && (lost || ag_shell_far(ag_shell_find_from(a), TRUE)) &&
        ("-delete" %in% a || ag_shell_find_removes(a))) {
      irreversible <- first(irreversible, "rm_root")
    }
    # `find ~ | xargs rm` removes what the find found.
    if (v %in% ag_shell_removers && any(vapply(c$found, ag_shell_far, NA, deep = TRUE)))
      irreversible <- first(irreversible, "rm_root")
    if (v %in% c("diskutil", "shutdown", "reboot", "halt", "poweroff") || startsWith(v, "mkfs"))
      irreversible <- first(irreversible, "disk")
    if (v == "dd" && (lost || any(startsWith(a, "if=") |
                         grepl("^of=/dev/(?!(null|stdout|stderr)$)", a, perl = TRUE))))
      irreversible <- first(irreversible, "disk")
    if (v %in% c("chmod", "chown", "chgrp") && any(grepl("^(-[A-Za-z]*R|--recursive)", a)) &&
        (lost || ag_shell_far(a, TRUE))) irreversible <- first(irreversible, "chmod_root")
    if (v %in% fetch) network <- first(network, "fetch")
    if (v == "rsync" && any(grepl("^(rsync://|[^/=-][^/]*:)", a))) network <- first(network, "fetch")
    if ((grepl("^pip[0-9.]*$", v) || v %in% c("npm", "brew", "apt", "apt-get", "gem", "cargo")) &&
        "install" %in% a) network <- first(network, "install")
    if (ag_shell_fetches(v, a) || (grepl("^python", v) && ag_shell_python_fetches(a)))
      network <- first(network, "install")
    code <- paste(ag_shell_r_code(c), collapse = "\n")
    if (nzchar(code)) {
      if (grepl(paste0("\\b(install\\.packages|update\\.packages|remotes::|devtools::install|pak::|",
                       "download\\.file|BiocManager::install|",
                       "renv::(install|restore|update|hydrate)|pacman::p_)"), code,
                perl = TRUE)) network <- first(network, "install")
      calls <- regmatches(code, gregexpr("\\b(system2?|processx::run)\\s*\\(\\s*[^\n]*", code,
                                         perl = TRUE))[[1]]
      if (any(grepl(paste0("[\"'(\\s](", paste(fetch, collapse = "|"), ")\\b"), calls, perl = TRUE)))
        network <- first(network, "fetch")
    }
  }
  list(irreversible = irreversible, network = network, opaque = opaque)
}
