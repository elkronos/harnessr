# core-compose-flow-save.R: a flow's finished steps on disk, so that a run that
# stopped goes on from there.
#
# One run, known by the flow's name, the item and the draw, has a folder. A
# finished step is a file in it, named by a key of everything the step could
# see: its code and settings, the client, and the prints of what was given to
# it. What a step returned is printed (hashed) once, when it is saved, and the
# print is saved with it, so a key does not depend on writing the value the
# same way twice. What it got from ctx$once() is not known before it runs, so
# that is saved with the result, and only a run where it is the same takes it.
# Each time a step runs it has a small file that says what it
# spent, written as it is spent, for the limit that all attempts share. Arms of
# a benchmark may share the folder: each counts and asks for itself. Steps
# that run at the same time write to files of their own.

#' What a flow may still spend. A governor's limit cannot be 0.
#' @noRd
flow_left <- function(max_usd, saved) max(max_usd - (saved$spent %||% 0), 1e-9)

#' A value as bytes, to look for a credential in.
#' @noRd
flow_bytes <- function(x) serialize(x, NULL, version = 3L)

#' The hash of a value: items that are identical() have one. serialize() would
#' also write how R holds a value (whether a vector grew, how row names are
#' kept, the order attributes were set in, the encoding of text, R's version),
#' so the same item made another way had another folder, and its paid steps ran
#' again.
#' @noRd
flow_print <- function(x) {
  f <- tempfile("print-")
  on.exit(unlink(f, expand = FALSE))
  con <- file(f, "wb")
  tryCatch(flow_spell(x, con), finally = close(con))
  unname(tools::md5sum(f))
}

#' Write a value to a connection by what it holds. Each part opens with its
#' type and sizes, so no two values are written alike. The parts still to write
#' are a stack and not calls in calls, so a deep value does not run out of them.
#' @noRd
flow_spell <- function(x, con) {
  # Bytes in one order, so that every machine writes the same.
  say <- function(type, ...) {
    writeBin(type, con)
    writeBin(as.double(c(...)), con, endian = "little")
  }
  todo <- list(x)
  top <- 1L
  envs <- list()
  while (top > 0L) {
    x <- todo[[top]]
    todo[top] <- list(NULL)
    top <- top - 1L
    type <- typeof(x)
    at <- attributes(x)
    # Where code was read from is no part of it.
    if (length(at)) at <- at[setdiff(names(at), c("srcref", "srcfile", "wholeSrcref"))]
    kids <- list()
    if (type %in% c("logical", "integer", "double", "complex", "character", "raw")) {
      say(type, length(x), length(at))
      flow_spell_vector(x, type, con)
    } else if (type %in% c("list", "pairlist", "language", "expression")) {
      attributes(x) <- NULL
      kids <- as.vector(x, "list")
      if (type %in% c("pairlist", "language")) at$names <- names(kids)
      # The fourth part of a call to `function` is where it was read from.
      if (type == "language" && length(kids) == 4L && identical(kids[[1]], as.name("function"))) kids <- kids[1:3]
      none <- which(vapply(seq_along(kids), function(i) is.symbol(kids[[i]]) && !nzchar(as.character(kids[[i]])), NA))
      # The empty argument of x[1, ] cannot be held in a variable.
      kids[none] <- list(NULL)
      say(type, length(kids), length(at), length(none), none)
    } else if (type == "closure") {
      kids <- list(formals(x), body(x), environment(x))
      say(type, length(at))
    } else if (type == "environment") {
      seen <- which(vapply(envs, identical, NA, x))
      name <- if (!length(seen)) flow_env_name(x)
      if (length(seen)) {
        say("environment again", seen)
        at <- NULL
      } else if (is.null(name)) {
        envs[[length(envs) + 1L]] <- x
        kids <- flow_env_parts(x)
        say(type, length(kids), length(at))
      } else {
        say(paste("environment", name))
        at <- NULL
      }
    } else if (type == "symbol") {
      say(type, length(at))
      flow_spell_vector(as.character(x), "character", con)
    } else {
      # A function of R itself by its name. What is left (a pointer) has only a type.
      say(if (type %in% c("builtin", "special")) paste(type, deparse(x)[1]) else type, length(at))
    }
    if (length(at)) {
      at <- at[order(names(at), method = "radix")]
      kids <- c(list(names(at)), unname(at), kids)
    }
    n <- length(kids)
    if (n) todo[top + seq_len(n)] <- rev(kids)
    top <- top + n
  }
  invisible(NULL)
}

#' The elements of an atomic vector, for flow_spell(). identical() takes every
#' NaN for one value and 0 for -0, though their bits differ. In a 64-bit integer
#' column the bits are the value.
#' @noRd
flow_spell_vector <- function(x, type, con) {
  bits <- inherits(x, "integer64")
  attributes(x) <- NULL
  if (type == "complex") {
    x <- c(Re(x), Im(x))
    type <- "double"
  }
  if (type == "double" && !bits) {
    nan <- is.nan(x)
    x[is.na(x)] <- NA_real_
    x[nan] <- NaN
    x[x == 0] <- 0
  } else if (type == "character") {
    gone <- if (anyNA(x)) which(is.na(x))
    raw <- NULL
    if (any(grepl("[^\001-\177]", x, useBytes = TRUE))) {
      raw <- which(Encoding(x) == "bytes")
      x <- hash_text(x)
      rest <- which(Encoding(x) == "unknown" & !validUTF8(x))
      if (length(rest)) x[rest] <- enc2utf8(x[rest])
    }
    writeBin(as.double(c(length(gone), gone, length(raw), raw)), con, endian = "little")
    return(writeBin(x, con, useBytes = TRUE))
  }
  writeBin(x, con, endian = "little")
}

#' The name of an environment that every session has, or NULL.
#' @noRd
flow_env_name <- function(env) {
  if (identical(env, globalenv())) return("global")
  if (identical(env, baseenv())) return("base")
  if (identical(env, emptyenv())) return("empty")
  if (isNamespace(env)) return(paste("namespace", getNamespaceName(env)))
  name <- environmentName(env)
  if (startsWith(name, "package:") && name %in% search() && identical(env, as.environment(name))) name
}

#' What an environment holds, in the order of the names: the names, the values
#' and the environment around it. An argument not yet used is read, since its
#' use would else change the hash; one that was not given or fails is its code.
#' @noRd
flow_env_parts <- function(env) {
  nms <- sort(ls(env, all.names = TRUE, sorted = FALSE), method = "radix")
  held <- lapply(nms, function(nm) {
    if (nm == "...") return(tryCatch(eval(quote(list(...)), env), error = function(e) quote(...)))
    if (bindingIsActive(nm, env)) return(activeBindingFunction(nm, env))
    tryCatch(suppressWarnings(list(get(nm, envir = env, inherits = FALSE))),
             error = function(e) call("list", eval(call("substitute", as.name(nm), env), baseenv())))
  })
  c(list(nms), held, list(parent.env(env)))
}

#' The saved run of one item. `spent` is what earlier attempts spent. `file()`
#' is where a step's result belongs, `key()` names all it could see, `earlier()`
#' finds what an earlier version saved for it, `start()` opens a ledger for a step
#' about to run, `keep()` saves what it returned and gives its print, and
#' `close()` lets another process in.
#' @noRd
flow_saved <- function(save_dir, name, item, base) {
  known <- attr(save_dir, "hr_hash_was", exact = TRUE)
  for (h in names(known)) hash_recall(h, known[[h]])
  trace <- base[["trace"]]
  draw <- base[["draw_index"]] %||% trace[["draw_index"]] %||% 0L
  key <- hr_hash(list("flow-save-1", name, flow_print(item), as.integer(draw)))
  dir <- file.path(save_dir, paste0(gsub("[^A-Za-z0-9_-]", "-", substr(name, 1L, 20L)), "-",
                                    substr(key, 1L, 16L)))
  dir.create(dir, recursive = TRUE, showWarnings = FALSE, mode = "0700")
  if (!dir.exists(dir)) {
    gr_abort(sprintf("Flow '%s' could not make its folder in '%s'.", name, save_dir),
             class = "gr_bad_setting")
  }
  dir <- normalizePath(dir, "/")
  claim <- exp_claim(dir, "flow", "hr_flow_busy")
  arm <- ""
  if (!is.null(base[["arm"]])) {
    key <- flow_arm_key(base[["arm"]], base[["params"]])
    arm <- substr(hash_known(key, function(h) length(flow_ledgers(dir, substr(h, 1L, 8L))) > 0L), 1L, 8L)
  }
  # What a benchmark tells every step and no step's key holds.
  told <- base[c("arm", "params", "item_id")]
  told <- if (length(unlist(told))) hr_hash(unname(told)) else ""
  ledgers <- flow_ledgers(dir, arm)
  reads <- list()
  count <- max(0L, as.integer(sub("^.*-([0-9]+)[.]txt$", "\\1", basename(ledgers))))
  who <- base[["client"]]
  who <- if (is.list(who)) {
    c(list(who[["api"]], who[["base_url"]], who[["model"]]), client_extra_hash(who))
  }
  # Whether an earlier version ran a step for another arm in the folder.
  shared <- NULL
  mixed <- function() {
    if (is.null(shared)) {
      shared <<- !all(vapply(setdiff(flow_ledgers(dir, any = TRUE), ledgers), flow_ledger_new, NA))
    }
    shared
  }
  in_dir <- function(stem, start = "") file.path(dir, paste0(start, stem, ".rds"))
  # What a step's files are named by: `stem`, and `was`, the names an earlier
  # version gave them. That version left out of the name what a benchmark tells
  # the step. `unsure` says that nothing in the folder can tell whose they are.
  key_of <- function(n, node, given) {
    # Short, since Windows allows a whole path 260 characters.
    stems <- function(key) {
      paste0(gsub("[^A-Za-z0-9_-]", "-", substr(n, 1L, 20L)), "-", substr(c(key, hash_earlier(key)), 1L, 24L))
    }
    parts <- c(list(n, node$id, who, given$pass, given$from, given$back, as.list(given$seen),
                    given$answer), given$gets)
    now <- stems(hr_hash(parts))
    was <- character(0)
    if (nzchar(told) && is.null(reads[[n]])) reads[[n]] <<- flow_reads_told(node$fn)
    of <- reads[[n]]
    if (length(of)) {
      was <- now
      now <- stems(hr_hash(c(parts, list(told = base[as.vector(of)]))))
    }
    there <- if (length(now) > 1L) vapply(now, function(stem) {
      length(list_files(dir, paste0("^(ask-)?", stem, "(-[0-9a-f]{8})?[.]rds$"))) > 0L
    }, NA)
    named <- setdiff(of, attr(of, "guessed", exact = TRUE))
    list(stem = c(now[there], now)[1], was = was, all = c(now, was),
         unsure = if (nzchar(arm)) "item_id" %in% named else length(named) > 0L)
  }
  list(
    dir = dir,
    arm = told,
    spent = sum(vapply(ledgers, flow_spent, numeric(1))),
    close = function() exp_release(claim),
    key = key_of,
    file = function(node, key) if (node$save && !node$held) in_dir(key$stem),
    # What an earlier version saved for a step, when it is this arm's: a value of
    # ctx$once() it was made from says so, or no other arm ran a step then. It
    # gets the name it would have now, so that no other arm or item takes it.
    earlier = function(job, once) {
      if (is.null(job$file)) return(NULL)
      for (was in job$key$was) {
        got <- flow_find(in_dir(was), once, told, function(got) {
          any(vapply(got$reads, function(read) !read$shared, NA)) || (!job$key$unsure && !mixed())
        })
        if (is.null(got)) next
        flow_move(got$file, was, job$key$stem)
        return(got)
      }
      NULL
    },
    # The answer to one question, or NULL when there is none yet. The question
    # is known by all the step would be given, so no answer serves another.
    ask = function(n, node, given, x) {
      key <- key_of(n, node, given)
      question <- in_dir(key$stem, "ask-")
      # A question says which arm asked it.
      if (!file.exists(question) && !key$unsure) for (was in key$was) {
        old <- in_dir(was, "ask-")
        if (!identical(flow_question_read(old)$arm, arm)) next
        flow_move(flow_answer_file(old), was, key$stem)
        flow_move(old, was, key$stem)
        break
      }
      answer <- flow_answer_read(question)
      if (is.null(answer) && is.null(flow_question_read(question))) {
        if (flow_has_secret(flow_bytes(x))) {
          gr_abort(sprintf(paste("Flow '%s': step '%s' waits for a person, and what it would be given holds",
                                 "the value of a credential, so the question was not saved."), name, n),
                   class = c("hr_flow_unsaved", "gr_bad_setting"))
        }
        # What the step was asked about before is not what it would get now. An
        # approval stays, since an earlier pass of a loop may read it again.
        for (old in flow_questions(dir)) if (old$step == n && old$arm == arm && !isTRUE(old$answer$approve)) {
          unlink(c(old$file, flow_answer_file(old$file)), expand = FALSE)
        }
        if (!flow_put(list(flow = name, step = n, asked = Sys.time(), input = x, arm = arm), question)) {
          gr_abort(sprintf("Flow '%s': the question of step '%s' could not be saved.", name, n),
                   class = c("hr_flow_unsaved", "gr_bad_setting"))
        }
      }
      answer
    },
    start = function(node) {
      count <<- count + 1L
      ledger <- file.path(dir, sprintf("spending-%s%06d.txt", if (nzchar(arm)) paste0(arm, "-") else "", count))
      flow_note(ledger, "form", 2)
      flow_note(ledger, "start", min(node$most %||% 0, flow_room(trace)))
      ledger
    },
    keep = flow_keep)
}

#' Save what a step returned, when it is one to save, and give its print.
#' @noRd
flow_keep <- function(job, value) {
  print <- flow_print(value)
  if (!is.null(job$file)) flow_write(list(value = value, print = print), once_reads(job$once$log), job$file, job$name)
  print
}

#' flow_keep() from the process a step ran in, or NULL to leave it to the run's:
#' when the step was refused by its share of the limits, so it may run again,
#' or when this process does not have every credential a result is searched for.
#' @noRd
flow_keep_early <- function(job, value, trace) {
  if (is.null(job$marks) || share_refused(trace) || !all(job$marks %in% flow_secret_marks())) return(NULL)
  flow_keep(job, value)
}

#' The credentials flow_has_secret() looks for, each as a hash, so that two
#' processes can tell whether they look for the same ones.
#' @noRd
flow_secret_marks <- function() {
  vapply(unname(outbound_secret_values()), function(v) hr_hash(list("flow-secret", v)), "")
}

#' The ledgers of a run's steps, one file for each time a step ran for `arm`, or
#' for `any` arm.
#' @noRd
flow_ledgers <- function(dir, arm = "", any = FALSE) {
  of <- if (any) "([0-9a-f]{8}-)?" else if (nzchar(arm)) paste0(arm, "-")
  list_files(dir, paste0("^spending-", of, "[0-9]{6,}[.]txt$"), full.names = TRUE)
}

#' Whether a ledger is of a version that names a step's files by what a
#' benchmark tells the step (see `start()` of flow_saved()).
#' @noRd
flow_ledger_new <- function(ledger) "form 2" %in% readLines(ledger, warn = FALSE)

#' Give a step's file the name it has now. One that cannot be moved stays.
#' @noRd
flow_move <- function(file, from, to) {
  new <- file.path(dirname(file), sub(from, to, basename(file), fixed = TRUE))
  if (file.exists(file)) suppressWarnings(file.rename(file, new))
  invisible(NULL)
}

#' Which of `params`, `arm` and `item_id`, the parts of `ctx` a benchmark fills,
#' a step's code may read. Those it names count: after `$`, as a string, or as a
#' variable where the code may look names up in `ctx` itself. The person's own
#' functions that the code uses are looked through too, those in a list included.
#'
#' Code of a person may also read them without naming them. So all three count
#' when it uses `ctx` in any other way than as `ctx$name`, `ctx[["name"]]` or an
#' argument of a function of the person's, which is then looked through for what
#' it does with it. A generic of the person's hands it to its methods, so there
#' all three count. Those that count for this reason alone are in the attribute
#' `guessed`. What this package's own steps return depends on none of the three,
#' only what a function they were given returns, which is looked through.
#' @noRd
flow_reads_told <- function(fn) {
  told <- c("arm", "item_id", "params")
  dots <- c("...", "..1", "..2", "...elt", "...get")
  home <- topenv()
  seen <- list()
  found <- character(0)
  guessed <- character(0)
  # The names after `$` and the strings in code.
  fields <- function(e) {
    if (is.character(e)) return(e)
    if (!is.call(e) && !is.pairlist(e) && !is.expression(e)) return(NULL)
    c(if (is.call(e) && length(e) == 3L && identical(e[[1]], as.name("$")) && is.name(e[[3]])) as.character(e[[3]]),
      unlist(lapply(as.list(e), fields), use.names = FALSE))
  }
  # `$` takes the start of a name for the whole. `item` is a part of its own.
  part <- function(name) if (name %in% c(told, "item")) intersect(told, name) else told[startsWith(told, name)]
  # Look through a function in which `vars` hold the context.
  look <- function(x, vars = NULL) {
    if (is.list(x)) return(for (one in unclass(x)) look(one))
    if (!is.function(x) || is.primitive(x)) return(NULL)
    vars <- union(vars, intersect(names(formals(x)), "ctx"))
    if (any(vapply(seen, identical, NA, list(x, vars)))) return(NULL)
    seen[[length(seen) + 1L]] <<- list(x, vars)
    ours <- identical(topenv(environment(x)), home)
    code <- list(formals(x), body(x))
    used <- unique(unlist(lapply(code, fp_names), use.names = FALSE))
    said <- c(unlist(lapply(code, fields), use.names = FALSE), if (fp_looks_past(used)) used)
    if (!ours) found <<- union(found, intersect(told, said))
    around <- c("parent.frame", "sys.frame", "sys.frames", "dynGet", "eval.parent",
                if (length(vars)) c("environment", "as.environment", "get", "get0", "mget", "eval", "evalq",
                                    "match.call", "sys.call"))
    # These hand the context on without naming it, to a method that is not looked
    # up here: one may be registered, or defined later.
    onward <- c("UseMethod", "NextMethod", "standardGeneric", "callNextMethod", "S7_dispatch")
    if (!ours && any(c(around, if (length(vars)) onward) %in% used)) guessed <<- told
    if (length(vars)) {
      own <- c(names(formals(x)), fp_locals(body(x)))
      for (e in code) flow_ctx_uses(e, vars, whole = function() if (!ours) guessed <<- told,
                                    field = function(name) if (!ours) found <<- union(found, part(name)),
                                    follow = function(op) {
                                      if (!op %in% own) fp_lookup(op, environment(x), "function")$value
                                    },
                                    into = look)
    }
    for (v in used[nzchar(used)]) for (mode in c("any", "function")) look(fp_lookup(v, environment(x), mode)$value)
  }
  if (!is.function(fn) || is.primitive(fn)) guessed <- told else {
    # The context is the second thing a step is given.
    given <- utils::head(names(formals(fn)), 2L)
    look(fn, if ("..." %in% given) dots else given[-1])
  }
  out <- sort(union(found, guessed), method = "radix")
  if (length(only <- setdiff(guessed, found))) attr(out, "guessed") <- only
  out
}

#' Go through code for what it does with the variables `vars`: `field(name)` for
#' each `ctx$name` and `ctx[["name"]]`, `into(f, args)` for a function that
#' `follow()` finds and that takes one as the arguments `args`, and `whole()` for
#' every other use.
#' @noRd
flow_ctx_uses <- function(e, vars, whole, field, follow, into) {
  is_var <- function(x) is.name(x) && as.character(x) %in% vars
  # A string with its name may be for get().
  on <- function(e) {
    if (is.name(e) || is.character(e)) {
      if (any(as.character(e) %in% vars)) whole()
      return(NULL)
    }
    if (!is.call(e) && !is.pairlist(e) && !is.expression(e)) return(NULL)
    op <- if (is.call(e) && is.name(e[[1]])) as.character(e[[1]]) else ""
    if (length(e) > 1L && nzchar(op)) {
      at <- if (length(e) == 3L && op %in% c("$", "[[")) e[[3]]
      if (is_var(e[[2]])) {
        if (length(e) == 2L && op %in% c("is.null", "is.list", "missing")) return(NULL)
        if (op == "$" && (is.name(at) || is.character(at))) return(field(as.character(at)))
        if (is.character(at) && length(at) == 1L) return(if (at %in% c("arm", "item_id", "params")) field(at))
      } else if (op == "$") {
        return(on(e[[2]]))
      }
      if (any(vapply(as.list(e)[-1], is_var, NA)) && is.function(f <- follow(op)) && !is.primitive(f)) {
        # `...` in the call has what cannot be told apart here.
        args <- if (!any(vapply(as.list(e)[-1], identical, NA, quote(...)))) {
          tryCatch(as.list(match.call(f, e, expand.dots = FALSE))[-1], error = function(e) NULL)
        }
        if (length(args)) {
          to <- names(args)[vapply(args, is_var, NA)]
          if (length(to)) into(f, to)
          rest <- unname(args[setdiff(names(args), to)])
          return(lapply(rest, function(arg) if (is.list(arg)) lapply(arg, on) else on(arg)))
        }
      }
    }
    lapply(as.list(e), on)
  }
  on(e)
  invisible(NULL)
}

#' Add a line to a step's ledger. The line is ended before it is written, so
#' one that a crash cut short stays apart from the next.
#' @noRd
flow_note <- function(ledger, event, usd) {
  cat(sprintf("\n%s %s", event, with_plain_numbers(format(usd, digits = 15, scientific = FALSE))), file = ledger,
      append = TRUE)
}

#' What a trace may still spend, or Inf.
#' @noRd
flow_room <- function(trace) {
  max((finite_limit(trace_governor(trace)$max_cost_usd) %||% Inf) - budget_spent(trace), 0)
}

#' What a step's ledger says it spent: what it said when it ended. For one that
#' did not end, the most it could have spent, when that was known, or what it
#' had said so far. A step that its share of the limit refused in a worker runs
#' again with the same ledger, so all its runs are added up.
#' @noRd
flow_spent <- function(ledger) {
  parts <- strsplit(readLines(ledger, warn = FALSE), " ", fixed = TRUE)
  parts <- Filter(function(p) length(p) == 2L && p[[1]] %in% c("start", "spent", "end"), parts)
  usd <- suppressWarnings(as.numeric(vapply(parts, `[[`, "", 2L)))
  event <- vapply(parts, `[[`, "", 1L)
  run <- cumsum(event == "start" | c("", event)[seq_along(event)] == "end")
  sum(vapply(split(seq_along(usd), run), function(i) {
    i <- i[is.finite(usd[i])]
    ended <- i[event[i] == "end"]
    if (length(ended)) usd[ended[1]] else max(0, usd[i])
  }, numeric(1)))
}

#' Whether a step was run before with this ledger.
#' @noRd
flow_ran <- function(ledger) {
  file.exists(ledger) && any(grepl("^(spent|end) ", readLines(ledger, warn = FALSE)))
}

#' What is saved in a file, or NULL when there is nothing that can be read.
#' `reads` holds the values of ctx$once() it was made from.
#' @noRd
flow_read <- function(file) {
  if (!file.exists(file)) return(NULL)
  got <- tryCatch(suppressWarnings(readRDS(file)), error = function(e) NULL)
  if (is.list(got) && identical(setdiff(names(got), "reads"), c("value", "print")) && is_nonblank(got$print)) got
}

#' What was saved for `file` and may be used in this run, or NULL. There is one
#' file for each set of values from ctx$once() that it was made from. A file of an
#' earlier version does not say what it was made from, so it is used only where no
#' step asked. `may(got)` can refuse one.
#' @noRd
flow_find <- function(file, once, arm, may = NULL) {
  like <- paste0("^", sub("[.]rds$", "", basename(file)), "(-[0-9a-f]{8})?[.]rds$")
  for (f in list_files(dirname(file), like, full.names = TRUE)) {
    got <- flow_read(f)
    if (is.null(got) || (is.null(got$reads) && flow_asked_before(dirname(file)))) next
    if (once_fits(got$reads, once, arm) && (is.null(may) || may(got))) return(c(got, list(file = f)))
  }
  NULL
}

#' Whether an earlier version kept a value of ctx$once() in this folder.
#' @noRd
flow_asked_before <- function(dir) {
  any(vapply(list_files(dir, "^once-[0-9a-f]{24}[.]rds$", full.names = TRUE), function(f) !is.null(once_read(f)), NA))
}

#' Save a result with the values from ctx$once() it was made from. `TRUE` when
#' it is there.
#' @noRd
flow_put_read <- function(got, reads, file) {
  got$reads <- reads
  if (length(reads)) {
    of <- sort(vapply(reads, function(read) hr_hash(read[c("key", "shared", "arm", "print")]), ""), method = "radix")
    file <- sub("[.]rds$", paste0("-", substr(hr_hash(of), 1L, 8L), ".rds"), file)
  }
  flow_put(got, file)
}

#' Save a step in one move. One that cannot be saved is a warning: its result
#' is paid for and the run goes on with it.
#' @noRd
flow_write <- function(got, reads, file, n) {
  returned <- flow_has_secret(flow_bytes(got$value))
  if (returned || (length(reads) && flow_has_secret(flow_bytes(reads)))) {
    gr_warn(sprintf("Step '%s' %s the value of a credential, so its result was not saved.", n,
                    if (returned) "returned" else "gave ctx$once() a key with"), class = "hr_flow_unsaved")
    return(invisible(NULL))
  }
  if (!flow_put_read(got, reads, file)) {
    gr_warn(sprintf("The result of step '%s' could not be saved, so a restart runs it again.", n),
            class = "hr_flow_unsaved")
  }
  invisible(NULL)
}

#' Whether bytes hold the value of a credential, as it is or inside JSON text.
#' @noRd
flow_has_secret <- function(bytes) {
  forms <- unlist(lapply(outbound_secret_values(), secret_forms), use.names = FALSE)
  any(vapply(forms, function(v) length(grepRaw(charToRaw(v), bytes, fixed = TRUE)) > 0L, NA))
}

#' Put a value in a file in one move, so that no reader finds half of it.
#' `TRUE` when it is there.
#' @noRd
flow_put <- function(got, file) {
  tmp <- paste0(file, ".tmp-", Sys.getpid())
  on.exit(if (file.exists(tmp)) unlink(tmp, expand = FALSE))
  isTRUE(tryCatch(suppressWarnings({
    saveRDS(got, tmp)
    file.rename(tmp, file)
  }), error = function(e) FALSE))
}
