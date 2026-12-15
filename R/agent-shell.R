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

#' Read a shell command into simple commands
#'
#' @param cmd A command line, as given to the `bash` tool.
#' @return A list: `cmds`, one entry per simple command, each a list of
#'   `words`, `dyn` (whether each word holds an unresolved `$` or backtick),
#'   `redirs` (a list of `c(op, target)`), `here` (here-document and
#'   here-string text fed to the command) and `pipe` (commands joined by `|`
#'   share a number); `dynamic`, whether anything outside single quotes is
#'   left for the shell to expand; and `text`, the command without its
#'   here-document bodies.
#' @noRd
ag_shell_parse <- function(cmd) {
  cmd <- if (is.character(cmd) && length(cmd) == 1L && !is.na(cmd)) cmd else ""
  ch <- strsplit(cmd, "", fixed = TRUE)[[1]]
  n <- length(ch)
  cmds <- list()
  new_cmd <- function() list(words = character(0), dyn = logical(0), redirs = list(),
                             here = character(0), pipe = 0L)
  cur <- new_cmd()
  word <- character(0)
  in_word <- FALSE
  wdyn <- FALSE
  pending <- NULL        # an operator waiting for its target word
  heres <- list()        # here-documents waiting for the next new line
  pipe_id <- 1L
  dynamic <- FALSE
  skip <- logical(n)     # characters inside here-document bodies

  finish_word <- function() {
    if (!in_word) return(invisible())
    w <- paste(word, collapse = "")
    if (!is.null(pending)) {
      if (pending == "<<" || pending == "<<-") {
        heres[[length(heres) + 1L]] <<- list(delim = w, strip = pending == "<<-",
                                             cmd = length(cmds) + 1L)
      } else if (pending == "<<<") {
        cur$here <<- c(cur$here, w)
      } else {
        cur$redirs[[length(cur$redirs) + 1L]] <<- c(pending, w)
      }
      pending <<- NULL
    } else {
      cur$words <<- c(cur$words, w)
      cur$dyn <<- c(cur$dyn, wdyn)
    }
    word <<- character(0)
    in_word <<- FALSE
    wdyn <<- FALSE
  }
  finish_cmd <- function(next_pipe = TRUE) {
    finish_word()
    pending <<- NULL
    if (length(cur$words) || length(cur$redirs) || length(cur$here)) {
      cur$pipe <<- pipe_id
      cmds[[length(cmds) + 1L]] <<- cur
    }
    cur <<- new_cmd()
    if (next_pipe) pipe_id <<- pipe_id + 1L
  }
  add <- function(x) {
    word <<- c(word, x)
    in_word <<- TRUE
  }
  # From a `$(`, `${` or `$((` at i, the index of the matching close.
  balanced <- function(i, open, close) {
    depth <- 0L
    j <- i
    while (j <= n) {
      if (ch[j] == open) depth <- depth + 1L
      if (ch[j] == close) {
        depth <- depth - 1L
        if (depth == 0L) return(j)
      }
      j <- j + 1L
    }
    n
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
        i <- e + 1L
        cmp <- if (h$strip) sub("^\t+", "", line) else line
        if (identical(cmp, h$delim)) break
        body <- c(body, line)
      }
      k <- h$cmd
      if (k <= length(cmds)) cmds[[k]]$here <<- c(cmds[[k]]$here, paste(body, collapse = "\n"))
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
      add(c2)
      i <- i + 2L
    } else if (c1 == "'") {
      j <- i + 1L
      while (j <= n && ch[j] != "'") j <- j + 1L
      add(if (j > i + 1L) ch[(i + 1L):min(j - 1L, n)] else "")
      i <- j + 1L
    } else if (c1 == "\"") {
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
        }
        buf <- c(buf, ch[j])
        j <- j + 1L
      }
      add(if (length(buf)) buf else "")
      i <- j + 1L
    } else if (c1 == "$" || c1 == "`") {
      dynamic <- TRUE
      wdyn <- TRUE
      j <- if (c1 == "`") {
        k <- i + 1L
        while (k <= n && ch[k] != "`") k <- k + 1L
        k
      } else if (c2 == "(") balanced(i + 1L, "(", ")")
      else if (c2 == "{") balanced(i + 1L, "{", "}")
      else i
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
      finish_cmd()
      i <- i + (if (c1 == ";" && c2 == ";") 2L else 1L)
    } else if (c1 == "|") {
      if (c2 == "|") {
        finish_cmd()
        i <- i + 2L
      } else {
        finish_cmd(next_pipe = FALSE)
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
        i <- i + 2L
        next
      }
      pending <- op
      i <- i + nchar(op)
    } else {
      add(c1)
      i <- i + 1L
    }
  }
  finish_cmd()
  if (length(heres)) read_heres(n + 1L)
  list(cmds = cmds, dynamic = dynamic,
       text = paste(ch[!skip], collapse = ""))
}

#' Whether a shell command writes to a protected path
#'
#' Judges each write the command makes: an output redirection, or a writing
#' command (`rm`, `mv`, `cp`, `tee`, `sed -i`, `git checkout`, `find
#' -delete` and the like) and the paths it is given. Reading a protected
#' file, writing to `/dev/null`, and here-document text are not writes.
#' After `cd` into a protected path every relative write counts. A write
#' whose target or arguments hold an unresolved `$` or backtick is denied
#' when any protected name appears anywhere in the command.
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
#' @return A list: `deny` and `inside`.
#' @noRd
ag_shell_writes_protected <- function(cmd, protected, inside = FALSE,
                                      named_outer = FALSE, depth = 0L, roots = NULL,
                                      away = FALSE) {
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
  p <- ag_shell_parse(cmd)
  named_any <- named_outer || names_protected(p$text)
  # Nested deeper than this is not read: a write there cannot be ruled out.
  if (depth > 3L) return(list(deny = TRUE, inside = inside))

  # Variables this command sets, so `L=$(mktemp -d); cat > $L/t.R` is known
  # not to name a protected path. A variable set from a loop list counts too.
  assigned <- list()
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
  opts_with_arg <- list(
    env = c("-u", "-C", "-S"), timeout = c("-s", "-k", "--signal", "--kill-after"),
    nice = c("-n"), xargs = c("-I", "-i", "-n", "-P", "-L", "-l", "-s", "-d", "-E", "-a"),
    stdbuf = c("-i", "-o", "-e"), git = c("-C", "-c"), truncate = c("-s", "-r"),
    install = c("-m", "-o", "-g", "-t"), cp = c("-t"), mv = c("-t"), ln = c("-t"))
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
                "while", "until", "time")
  any_verbs <- c("rm", "rmdir", "unlink", "shred", "truncate", "touch", "tee", "mv",
                 "chmod", "chown")
  dest_verbs <- c("cp", "ln", "install", "rsync", "scp")
  shells <- c("sh", "bash", "zsh", "dash", "ksh")

  deny <- FALSE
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
    # Leading keywords, assignments and wrappers before the command itself.
    fed <- FALSE
    repeat {
      if (!length(w)) break
      if (w[1] %in% keywords && !d[1]) {
        w <- w[-1]; d <- d[-1]
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1]) && !(w[1] %in% keywords)) {
        w <- w[-1]; d <- d[-1]
      } else if (basename(w[1]) %in% c("env", "nohup", "nice", "timeout", "stdbuf", "command",
                                       "builtin", "exec", "xargs", "sudo", "doas")) {
        verb <- basename(w[1])
        if (verb == "xargs") fed <- TRUE
        w <- w[-1]; d <- d[-1]
        takes <- opts_with_arg[[verb]]
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1])))) {
          drop <- if (w[1] %in% takes) 2L else 1L
          w <- w[-seq_len(min(drop, length(w)))]; d <- d[-seq_len(min(drop, length(d)))]
        }
        if (verb == "timeout" && length(w)) { w <- w[-1]; d <- d[-1] }
      } else {
        break
      }
    }
    if (!length(w)) next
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
      if (("-delete" %in% args || exec_writes) &&
          (names_protected(c(paths, piped)) || inside || suspect(paths, pdyn))) deny <- TRUE
    } else if (verb %in% shells || verb == "eval") {
      inner <- if (verb == "eval") {
        paste(args, collapse = " ")
      } else {
        c_at <- which(grepl("^-[A-Za-z]*c$", args))
        if (length(c_at) && c_at[1] < length(args)) args[c_at[1] + 1L]
        else if (!length(operands(verb, args, adyn)$w)) paste(cm$here, collapse = "\n")
        else ""
      }
      if (nzchar(inner)) {
        sub_res <- ag_shell_writes_protected(inner, protected, inside = inside,
                                             named_outer = named_any, depth = depth + 1L,
                                             roots = roots, away = away)
        if (sub_res$deny) deny <- TRUE
        if (fed && (inside || names_protected(piped)) &&
            ag_shell_any_write(inner)) deny <- TRUE
      }
    }
  }
  list(deny = deny, inside = inside)
}

#' Whether a command writes anything at all, protected or not
#' @noRd
ag_shell_any_write <- function(cmd) {
  ag_shell_writes_protected(cmd, protected = character(0), inside = TRUE, named_outer = TRUE)$deny
}

#' The commands a shell command line runs
#'
#' Each simple command, with leading keywords and assignments taken off and
#' each wrapper (`env`, `sudo`, `timeout`, `xargs` and the like) given as a
#' command of its own. A shell given `-c` text or a here-document, `eval`, and
#' every command substitution (`$(...)` or backticks, in any word, an
#' assignment's value included) are read inside. Text written to a file (a
#' here-document fed to `cat`, say) and words inside code are not commands.
#' @param cmd A command line.
#' @param depth Nesting depth, to stop at 4.
#' @return A list of commands, each a list of `verb` (the command's name
#'   without its folder), `args` (its words after the name), `dyn` (whether
#'   the name itself is left to the shell) and `here` (here-document text fed
#'   to it).
#' @noRd
ag_shell_commands <- function(cmd, depth = 0L) {
  # Deeper than this is not read; it comes back as one command whose name is
  # unknown, so the risk check cannot pass it by having seen nothing.
  if (depth > 3L) return(list(list(verb = "", args = character(0), dyn = TRUE, here = NULL,
                                   too_deep = TRUE)))
  p <- ag_shell_parse(cmd)
  wrappers <- c("env", "nohup", "nice", "timeout", "stdbuf", "command", "builtin", "exec",
                "xargs", "sudo", "doas", "time")
  keywords <- c("!", "{", "}", "if", "then", "else", "elif", "fi", "do", "done", "while",
                "until", "for", "in", "case", "esac", "select", "function")
  shells <- c("sh", "bash", "zsh", "dash", "ksh")
  out <- list()
  substitutions <- function(x) {
    x <- x[grepl("$(", x, fixed = TRUE) | grepl("`", x, fixed = TRUE)]
    inner <- character(0)
    for (s in x) {
      ch <- strsplit(s, "", fixed = TRUE)[[1]]
      i <- 1L
      while (i < length(ch)) {
        if (ch[i] == "$" && ch[i + 1L] == "(") {
          lvl <- 0L
          for (j in (i + 1L):length(ch)) {
            if (ch[j] == "(") lvl <- lvl + 1L
            if (ch[j] == ")") lvl <- lvl - 1L
            if (lvl == 0L) break
          }
          inner <- c(inner, paste(ch[(i + 2L):max(i + 2L, j - 1L)], collapse = ""))
          i <- j
        }
        i <- i + 1L
      }
      ticks <- regmatches(s, gregexpr("`[^`]*`", s))[[1]]
      inner <- c(inner, gsub("^`|`$", "", ticks))
    }
    inner[nzchar(inner)]
  }
  for (cm in p$cmds) {
    w <- cm$words
    d <- cm$dyn
    # Only a word with an expansion left for the shell can hold a command
    # substitution: backticks and $( inside single quotes, or in a quoted
    # here-document, are text the shell never runs (file edits with R code in
    # backticks were denied as opaque).
    for (s in substitutions(w[d])) out <- c(out, ag_shell_commands(s, depth + 1L))
    # The list of a `for`, `select` or `case` is words, not a command.
    if (length(w) && !d[1] && w[1] %in% c("for", "select", "case")) next
    repeat {
      if (!length(w)) break
      if (w[1] %in% keywords && !d[1]) {
        w <- w[-1]; d <- d[-1]
      } else if (grepl("^[A-Za-z_][A-Za-z0-9_]*\\+?=", w[1])) {
        w <- w[-1]; d <- d[-1]
      } else if (!d[1] && basename(w[1]) %in% wrappers) {
        verb <- basename(w[1])
        out[[length(out) + 1L]] <- list(verb = verb, args = w[-1], dyn = FALSE,
                                         here = character(0))
        w <- w[-1]; d <- d[-1]
        while (length(w) && ((startsWith(w[1], "-") && nchar(w[1]) > 1L) ||
                             (verb == "env" && grepl("^[A-Za-z_][A-Za-z0-9_]*=", w[1])))) {
          w <- w[-1]; d <- d[-1]
        }
        if (verb == "timeout" && length(w)) { w <- w[-1]; d <- d[-1] }
      } else {
        break
      }
    }
    if (!length(w)) next
    verb <- basename(w[1])
    args <- w[-1]
    out[[length(out) + 1L]] <- list(verb = verb, args = args, dyn = d[1], here = cm$here)
    if (!d[1] && (verb %in% shells || verb == "eval")) {
      inner <- if (verb == "eval") {
        paste(args, collapse = " ")
      } else {
        c_at <- which(grepl("^-[A-Za-z]*c$", args))
        if (length(c_at) && c_at[1] < length(args)) args[c_at[1] + 1L]
        else if (!any(!startsWith(args, "-"))) paste(cm$here, collapse = "\n")
        else ""
      }
      if (nzchar(inner)) out <- c(out, ag_shell_commands(inner, depth + 1L))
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
  files <- a[!startsWith(a, "-") & !(seq_along(a) %in% (e_at + 1L))]
  if (!length(code) && !length(files)) code <- c$here
  code
}

#' The first risk a command line carries, by rule: `irreversible` (it reaches
#' outside the workspace or cannot be undone) and `network` (it fetches or
#' installs from the network), each the name of what matched or `NA`. Only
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
      opaque <- first(opaque, if (isTRUE(c$too_deep)) "nested_too_deep" else "dynamic_command")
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
