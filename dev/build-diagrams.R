# build-diagrams.R: write the SVG diagrams in man/figures from the code.
#
# Run from the repository root:
#
#   Rscript dev/build-diagrams.R             # writes man/figures
#   Rscript dev/build-diagrams.R <out_dir>   # writes them there
#
# It writes layers.svg, document-run.svg, composition.svg, registry.svg,
# request.svg and agent-loop.svg, and for the guide to how the coding agent
# works agent-run.svg, agent-prepare.svg, agent-tool-call.svg,
# agent-context.svg, agent-gate.svg, agent-finish.svg and agent-resume.svg.
# The markup is written as text with base R, never through a graphics
# device: cairo turns glyphs into paths, which a screen reader cannot read
# and which differ between machines. A rerun gives byte-identical files.
# tests/testthat/test-diagrams.R checks that, and checks the facts each
# diagram states against the package.
#
# Every fact a diagram states is read from the package as it stands: the
# package is loaded from this source tree with pkgload::load_all(), or, when
# pkgload is not installed, the installed copy is used. A fact the code cannot
# give is written here with a comment naming the file it came from, and the
# script checks it against the code where it can. Each function a diagram
# names must exist in the namespace, or the build stops.
#
# Rerun it after changing anything a diagram shows (a kind of module, a
# stage, a composition verb, a contract version) and commit the new files.

args <- commandArgs(trailingOnly = TRUE)
out_dir <- if (length(args)) args[[1]] else file.path("man", "figures")

if (!file.exists("DESCRIPTION") || !dir.exists("R") ||
    !identical(unname(read.dcf("DESCRIPTION", "Package")[1, 1]), "harnessr")) {
  stop("Run this from the harnessr repository root: Rscript dev/build-diagrams.R",
       call. = FALSE)
}
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

if (requireNamespace("pkgload", quietly = TRUE)) {
  suppressPackageStartupMessages(
    pkgload::load_all(".", quiet = TRUE, helpers = FALSE, attach_testthat = FALSE))
} else {
  suppressPackageStartupMessages(requireNamespace("harnessr", quietly = TRUE))
}
ns <- asNamespace("harnessr")
exports <- getNamespaceExports("harnessr")
old_opts <- ns$hr_options(verbose = FALSE)

# The file in R/ that defines each top-level object, as dev/record-layers.R
# reads them.
r_files <- sort(list.files("R", pattern = "[.][Rr]$", full.names = TRUE), method = "radix")
defined_in <- character(0)
for (f in r_files) {
  for (e in parse(f, keep.source = FALSE)) {
    if (is.call(e) && (identical(e[[1]], as.name("<-")) || identical(e[[1]], as.name("="))) &&
        is.name(e[[2]])) {
      defined_in[[as.character(e[[2]])]] <- basename(f)
    }
  }
}

# A function a diagram names. It must be in the namespace, exported unless
# `internal`, and when `layer` is given, defined in a file of that layer.
fn <- function(name, layer = NULL, internal = FALSE) {
  if (!exists(name, envir = ns, inherits = FALSE) || !is.function(get(name, envir = ns))) {
    stop(sprintf("A diagram names %s(), which harnessr does not define.", name), call. = FALSE)
  }
  if (!internal && !name %in% exports) {
    stop(sprintf("A diagram names %s() as exported, and it is not.", name), call. = FALSE)
  }
  if (!is.null(layer) && !startsWith(defined_in[[name]], paste0(layer, "-"))) {
    stop(sprintf("%s() is in %s, not in a %s-*.R file.", name, defined_in[[name]], layer),
         call. = FALSE)
  }
  name
}

# Whether the calls named in `calls` appear in this order in a function's
# body: each one after the one before it.
calls_in_order <- function(f, calls) {
  rest <- paste(deparse(body(f), width.cutoff = 500L), collapse = "\n")
  for (cl in calls) {
    at <- regexpr(cl, rest, fixed = TRUE)[[1]]
    if (at < 0) return(FALSE)
    rest <- substring(rest, at + nchar(cl))
  }
  TRUE
}

must <- function(ok, what) {
  if (!isTRUE(ok)) stop(sprintf("The code no longer matches the diagrams: %s.", what),
                        call. = FALSE)
  invisible(TRUE)
}

# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

width_px <- 900
font_stack <- paste("system-ui, -apple-system, 'Segoe UI', Roboto, 'Helvetica Neue',",
                    "Arial, 'Liberation Sans', sans-serif")

# One neutral, one color for each layer, one accent.
pal <- list(
  neutral = list(fill = "#f6f8fa", line = "#8c959f", ink = "#1f2328"),
  core    = list(fill = "#ddf4ff", line = "#0969da", ink = "#0550ae"),
  doc     = list(fill = "#dafbe1", line = "#1a7f37", ink = "#116329"),
  agent   = list(fill = "#fbefff", line = "#8250df", ink = "#6639ba"),
  accent  = list(fill = "#fff1e5", line = "#bc4c00", ink = "#953800"))
ink <- "#1f2328"
muted <- "#57606a"

fmt <- function(v) sub("[.]0$", "", sprintf("%.1f", v))

esc <- function(x) {
  x <- gsub("&", "&amp;", x, fixed = TRUE)
  x <- gsub("<", "&lt;", x, fixed = TRUE)
  x <- gsub(">", "&gt;", x, fixed = TRUE)
  gsub("\"", "&quot;", x, fixed = TRUE)
}

# A generous estimate of a line's width, so text that fits here fits in the
# wider fallback fonts too.
text_width <- function(s, size, bold = FALSE) nchar(s) * size * if (bold) 0.64 else 0.6

# A canvas keeps the elements of one diagram and the box of every text, so
# overlapping text or text off the canvas stops the build.
canvas <- function(stem, height) {
  env <- new.env()
  env$stem <- stem
  env$height <- height
  env$els <- character(0)
  env$boxes <- list()
  env
}

add <- function(cv, ...) cv$els <- c(cv$els, ...)

txt <- function(cv, x, y, s, size = 14, anchor = "start", bold = FALSE, color = ink,
                cls = NULL) {
  if (size < 13) stop("Text must be at least 13 px.", call. = FALSE)
  w <- text_width(s, size, bold)
  x0 <- switch(anchor, start = x, middle = x - w / 2, end = x - w)
  bb <- c(x0, y - size * 0.8, x0 + w, y + size * 0.25)
  if (bb[1] < 8 || bb[3] > width_px - 8 || bb[2] < 8 || bb[4] > cv$height - 8) {
    stop(sprintf("'%s' runs off the %s canvas.", s, cv$stem), call. = FALSE)
  }
  for (o in cv$boxes) {
    if (bb[1] < o$bb[3] && o$bb[1] < bb[3] && bb[2] < o$bb[4] && o$bb[2] < bb[4]) {
      stop(sprintf("In %s, '%s' overlaps '%s'.", cv$stem, s, o$s), call. = FALSE)
    }
  }
  cv$boxes[[length(cv$boxes) + 1L]] <- list(bb = bb, s = s)
  attrs <- paste0(
    sprintf(" x=\"%s\" y=\"%s\"", fmt(x), fmt(y)),
    if (size != 14) sprintf(" font-size=\"%s\"", fmt(size)),
    if (anchor != "start") sprintf(" text-anchor=\"%s\"", anchor),
    if (bold) " font-weight=\"bold\"",
    if (color != ink) sprintf(" fill=\"%s\"", color),
    if (!is.null(cls)) sprintf(" class=\"%s\"", cls))
  add(cv, sprintf("<text%s>%s</text>", attrs, esc(s)))
}

# One line of text inside a box.
ln <- function(s, size = 14, bold = FALSE, color = ink, cls = NULL) {
  list(s = s, size = size, bold = bold, color = color, cls = cls)
}

# A list of names as lines of a box `w` wide, joined by ", " and wrapped
# between names when a line would not fit. Every line has class `cls`, so a
# reader joins them with ", " to get the list back.
name_lines <- function(x, w, size = 13, cls = NULL) {
  out <- list()
  cur <- character(0)
  for (v in x) {
    more <- c(cur, v)
    if (length(cur) && text_width(paste(more, collapse = ", "), size) > w - 16) {
      out <- c(out, list(cur))
      cur <- v
    } else {
      cur <- more
    }
  }
  out <- c(out, list(cur))
  lapply(out, function(l) ln(paste(l, collapse = ", "), size, cls = cls))
}

# Split `s` into lines no wider than `w` at `size`, at spaces.
wrap <- function(s, w, size = 14, bold = FALSE) {
  words <- strsplit(s, " ", fixed = TRUE)[[1]]
  out <- character(0)
  cur <- ""
  for (wd in words) {
    try_line <- if (nzchar(cur)) paste(cur, wd) else wd
    if (text_width(try_line, size, bold) > w && nzchar(cur)) {
      out <- c(out, cur)
      cur <- wd
    } else {
      cur <- try_line
    }
  }
  c(out, cur)
}

rect <- function(cv, x, y, w, h, style = "neutral", rx = 8, dash = FALSE, fill = NULL,
                 cls = NULL) {
  p <- pal[[style]]
  add(cv, sprintf(
    "<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" rx=\"%s\" fill=\"%s\" stroke=\"%s\" stroke-width=\"1.5\"%s%s/>",
    fmt(x), fmt(y), fmt(w), fmt(h), fmt(rx), fill %||% p$fill, p$line,
    if (dash) " stroke-dasharray=\"6 4\"" else "",
    if (!is.null(cls)) sprintf(" class=\"%s\"", cls) else ""))
}

# A box with its lines centred in it. Text that does not fit stops the build.
box <- function(cv, x, y, w, h, lines, style = "neutral", align = "middle", dash = FALSE) {
  rect(cv, x, y, w, h, style, dash = dash)
  heights <- vapply(lines, function(l) l$size * 1.3, numeric(1))
  if (sum(heights) > h - 6) stop(sprintf("The lines of '%s' do not fit its box.", lines[[1]]$s),
                                 call. = FALSE)
  yy <- y + (h - sum(heights)) / 2
  for (i in seq_along(lines)) {
    l <- lines[[i]]
    if (text_width(l$s, l$size, l$bold) > w - 16) {
      stop(sprintf("'%s' does not fit its box in %s.", l$s, cv$stem), call. = FALSE)
    }
    yy <- yy + heights[[i]]
    base <- yy - l$size * 0.32
    xx <- if (align == "middle") x + w / 2 else x + 10
    txt(cv, xx, base, l$s, l$size, anchor = if (align == "middle") "middle" else "start",
        bold = l$bold, color = l$color, cls = l$cls)
  }
}

arrow <- function(cv, points, style = "neutral", dash = FALSE, head = TRUE, cls = NULL) {
  d <- paste0("M", fmt(points[1]), " ", fmt(points[2]))
  rest <- matrix(points[-(1:2)], nrow = 2)
  for (i in seq_len(ncol(rest))) d <- paste0(d, " L", fmt(rest[1, i]), " ", fmt(rest[2, i]))
  add(cv, sprintf("<path d=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"1.75\"%s%s%s/>",
                  d, pal[[style]]$line, if (dash) " stroke-dasharray=\"6 4\"" else "",
                  if (head) sprintf(" marker-end=\"url(#%s-arrow-%s)\"", cv$stem, style) else "",
                  if (!is.null(cls)) sprintf(" class=\"%s\"", cls) else ""))
}

`%||%` <- function(a, b) if (is.null(a)) b else a

# The whole file: title and desc first, a white rounded background, one font
# stack for every text.
svg_file <- function(cv, title, desc) {
  markers <- vapply(names(pal), function(st) sprintf(paste0(
    "<marker id=\"%s-arrow-%s\" viewBox=\"0 0 10 10\" refX=\"9\" refY=\"5\" ",
    "markerWidth=\"7\" markerHeight=\"7\" orient=\"auto\">",
    "<path d=\"M0 0 L10 5 L0 10 z\" fill=\"%s\"/></marker>"),
    cv$stem, st, pal[[st]]$line), character(1), USE.NAMES = FALSE)
  out <- c(
    sprintf(paste0("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"%d\" height=\"%s\" ",
                   "viewBox=\"0 0 %d %s\" role=\"img\" aria-labelledby=\"%s-title %s-desc\">"),
            width_px, fmt(cv$height), width_px, fmt(cv$height), cv$stem, cv$stem),
    sprintf("<title id=\"%s-title\">%s</title>", cv$stem, esc(title)),
    sprintf("<desc id=\"%s-desc\">%s</desc>", cv$stem, esc(desc)),
    "<defs>", markers, "</defs>",
    sprintf("<rect width=\"%d\" height=\"%s\" rx=\"14\" fill=\"#ffffff\"/>",
            width_px, fmt(cv$height)),
    sprintf("<g font-family=\"%s\" font-size=\"14\" fill=\"%s\">", font_stack, ink),
    cv$els,
    "</g>",
    "</svg>")
  # Any character outside printable ASCII (an em or en dash among them), or a
  # spaced double hyphen.
  bad <- grepl("[^ -~]", out) | grepl(paste0(" ", strrep("-", 2), " "), out, fixed = TRUE)
  if (any(bad)) stop(sprintf("%s has a character outside printable ASCII or a dash: %s",
                             cv$stem, out[bad][1]), call. = FALSE)
  out
}

write_svg <- function(lines, name) {
  path <- file.path(out_dir, name)
  con <- file(path, open = "wb")
  on.exit(close(con))
  writeLines(lines, con, sep = "\n", useBytes = TRUE)
  path
}

heading <- function(cv, title, caption) {
  txt(cv, 24, 36, title, 20, bold = TRUE)
  txt(cv, 24, 60, caption, 14, color = muted)
}

# ---------------------------------------------------------------------------
# 1. layers.svg
# ---------------------------------------------------------------------------

# The prefix most exported functions of each layer share. Core files are
# R/core-*.R, document layer files R/doc-*.R and agent layer files
# R/agent-*.R (dev/record-layers.R).
layer_prefix <- function(layer) {
  own <- names(defined_in)[startsWith(defined_in, paste0(layer, "-"))]
  own <- intersect(own, exports)
  own <- own[vapply(own, function(n) is.function(get(n, envir = ns)), logical(1))]
  tab <- table(sub("_.*$", "_", own))
  names(tab)[which.max(tab)]
}
core_prefix <- layer_prefix("core")
doc_prefix <- layer_prefix("doc")
agent_prefix <- layer_prefix("agent")
must(identical(core_prefix, "hr_") && identical(doc_prefix, "gr_") &&
       identical(agent_prefix, "ag_"),
     "the core exports hr_ functions, the document layer gr_ and the agent layer ag_")

# What each layer is for, and a few functions to start from. Each function
# is checked to be exported and defined in a file of its layer.
layer_info <- list(
  doc = list(title = sprintf("Document layer: %s functions", doc_prefix),
             what = "reads, screens and extracts from documents",
             fns = c(fn("gr_read", "doc"), fn("gr_extract", "doc"),
                     fn("gr_synthesise", "doc"))),
  agent = list(title = sprintf("Agent layer: %s functions", agent_prefix),
               what = "runs a model on a coding task in a sandbox",
               fns = c(fn("ag_run", "agent"), fn("ag_resume", "agent"),
                       fn("ag_calibrate", "agent"))),
  core = list(title = sprintf("Core: %s functions", core_prefix),
              what = "sends every model request, within limits, and records it",
              fns = c(fn("hr_call", "core"), fn("hr_trace", "core"), fn("hr_governor", "core"),
                      fn("hr_chain", "core"), fn("hr_benchmark", "core"),
                      fn("hr_register", "core"))))
clients <- c(fn("hr_client", "core"), fn("hr_ellmer_client", "core"),
             fn("hr_backend_client", "core"), fn("hr_mock_client", "core"),
             fn("hr_replay_client", "core"))

layer_lines <- function(layer) {
  li <- layer_info[[layer]]
  list(ln(li$title, 15, bold = TRUE, color = pal[[layer]]$ink, cls = "layer-title"),
       ln(li$what, 13, color = pal[[layer]]$ink),
       ln(paste0(li$fns, "()", collapse = ", "), 13, cls = "fn"))
}

draw_layers <- function() {
  cv <- canvas("layers", 470)
  heading(cv, "harnessr: a core and two layers on it",
          "Every model request goes through the core. Calls go down, never up.")
  box(cv, 24, 76, 852, 40, list(ln("Your R code", 15, bold = TRUE)))

  # The two layers, side by side; your code may also call the core directly.
  arrow(cv, c(230, 116, 230, 156), cls = "call")
  arrow(cv, c(650, 116, 650, 156), cls = "call")
  arrow(cv, c(862, 116, 862, 262), cls = "call")
  rect(cv, 24, 156, 410, 76, "doc", cls = "doc-layer")
  box(cv, 24, 156, 410, 76, layer_lines("doc"), "doc")
  rect(cv, 446, 156, 400, 76, "agent", cls = "agent-layer")
  box(cv, 446, 156, 400, 76, layer_lines("agent"), "agent")

  arrow(cv, c(230, 232, 230, 262), cls = "call")
  arrow(cv, c(650, 232, 650, 262), cls = "call")

  # The core.
  rect(cv, 24, 262, 852, 98, "core", cls = "core-layer")
  box(cv, 24, 262, 852, 98, c(layer_lines("core"), list(
    ln("The layers meet only here: a tool one registers, a run of the other may offer.", 13,
       color = pal$core$ink, cls = "meet"))), "core")

  arrow(cv, c(450, 360, 450, 398), cls = "call")
  box(cv, 24, 398, 852, 52, list(
    ln("A model provider over HTTP or through ellmer, your own function, a mock or a recording", 13),
    ln(paste0(clients, "()", collapse = ", "), 13, cls = "fn")))

  svg_file(cv, "harnessr: a core and two layers on it",
           paste0("Three layers. Your R code calls the document layer (", doc_prefix,
                  " functions, which read, screen and extract from documents), the ",
                  "coding-agent layer (", agent_prefix, " functions, which run a model on a ",
                  "coding task in a sandbox) or the core (", core_prefix, " functions). Both ",
                  "layers call the core, which sends every model request to a provider or a ",
                  "stand-in: ", paste0(clients, "()", collapse = ", "), ". The core never calls ",
                  "the layers above it, and the two layers meet only through the core's ",
                  "registry, where tools pass between them."))
}

# ---------------------------------------------------------------------------
# 2. document-run.svg
# ---------------------------------------------------------------------------

# The stages are the parts of a recipe, in order (R/doc-read-recipe.R,
# gr_recipe()), and answer_document() runs them in that order
# (R/doc-read-route.R).
stages <- setdiff(names(formals(ns$gr_recipe)), "name")
stage_fns <- vapply(stages, function(s) fn(paste0("gr_", s), "doc"), character(1))
must(calls_in_order(ns$answer_document, paste0(stage_fns, "(")),
     "answer_document() runs the stages in the order gr_recipe() lists them")

# The object each stage hands to the next, from one offline run of the
# bundled example.
mock <- ns$hr_mock_client(function(messages, params) "The answer is 42.")
run_doc <- ns$gr_ingest(ns$gr_example(), cache = FALSE)
run_chunks <- ns$gr_segment(run_doc)
run_answer <- ns$gr_read(run_chunks, "What is the answer?", mock)
handed <- c(class(run_doc)[1], class(run_chunks)[1], class(run_answer)[1])
answer_fields <- c("answer", "evidence", "trace")
must(all(answer_fields %in% names(run_answer)), "a gr_answer carries $answer, $evidence, $trace")

# The steps a run records in its trace, from a "fast" run of the example.
run_trace <- ns$hr_trace()
invisible(ns$answer_document(ns$gr_example(), "What is the answer?", "fast", client = mock,
                             trace = run_trace))
trace_labels <- vapply(run_trace$steps, function(s) s$label, character(1))
must(identical(trace_labels[1:2], stages[1:2]), "a run's trace starts with its ingest and segment steps")

# Which stages send model requests: the modules of the kinds each stage looks
# up declare their call stems (hr_modules()$calls). Ingestion uses extractors
# and cleaners (R/doc-ingest-run.R), segmentation a segmenter
# (R/doc-segment-run.R), reading a reader (R/doc-read-run.R).
mods <- ns$hr_modules()
calls_of <- function(kind) mods$name[mods$kind %in% kind & lengths(mods$calls) > 0]
ingest_calls <- calls_of(c("extractor", "cleaner"))
segment_calls <- sort(calls_of("segmenter"))
reader_all <- all(lengths(mods$calls[mods$kind == "reader"]) > 0)
must(length(ingest_calls) == 0, "no extractor or cleaner declares model calls")
must(reader_all, "every built-in reader declares model calls")

# The path of one request through hr_call(), in the order the code takes it:
# model_call() checks the governor, dispatches, then records the step
# (R/core-transport-call.R); the client's dispatch looks in the cache, asks
# the governor about the spend on a miss, sends, and stores the reply.
must(calls_in_order(ns$model_call, c("governor_check(trace, gate, \"call\")",
                                     "client_dispatch(client, req)", "trace_record(trace")),
     "model_call() checks the governor, dispatches and then records the step")
must(calls_in_order(get("client_dispatch.gr_client", envir = ns),
                    c("cache_get(", "req$admit()", "client_send(client, req)", "cache_put(")),
     "a client looks in its cache before the spend check and sends only on a miss")
# The limits governor_check() reads before the cache and after a miss, and
# the reserve each stage holds back for closing requests, read through
# governor_hold(gov, "name").
gov_body <- paste(deparse(body(ns$governor_check), width.cutoff = 500L), collapse = "\n")
# The time limit is read for governor_check() by governor_late(trace, gov),
# so its name is not in governor_check()'s own body: the limits
# governor_late() reads are counted where it is called.
late_call <- "governor_late(trace, gov)"
late_body <- paste(deparse(body(ns$governor_late), width.cutoff = 500L), collapse = "\n")
late_reads <- unique(regmatches(late_body, gregexpr("gov\\$[a-z_]+", late_body))[[1]])
must(identical(late_reads, "gov$max_wall_clock_s"),
     "governor_late() reads max_wall_clock_s and no other limit")
must(lengths(regmatches(gov_body, gregexpr(late_call, gov_body, fixed = TRUE))) == 1L,
     "governor_check() asks governor_late() once whether the run is past its time limit")
gov_body <- sub(late_call, paste(c(late_call, late_reads), collapse = " "), gov_body, fixed = TRUE)
gov_split <- strsplit(gov_body, "if (stage %in% c(\"both\", \"send\"))", fixed = TRUE)[[1]]
must(length(gov_split) == 2, "governor_check() has a call stage and a send stage")
# Checks before either branch apply at entry and again on a cache miss.
gov_prefix <- strsplit(gov_split[[1]], 'if (stage %in% c("both", "call"))', fixed = TRUE)[[1]]
must(length(gov_prefix) == 2 && grepl(late_call, gov_prefix[[1]], fixed = TRUE),
     "governor_check() checks elapsed time before choosing either stage")
gov_split[[2]] <- paste(gov_prefix[[1]], gov_split[[2]])
gov_limits <- lapply(gov_split, function(part) {
  hits <- regmatches(part, gregexpr("gov\\$[a-z_]+", part))[[1]]
  unique(sub("^gov\\$", "", hits))
})
gov_reserves <- lapply(gov_split, function(part) {
  hits <- regmatches(part, gregexpr("governor_hold\\(gov, \"[a-z_]+\"", part))[[1]]
  unique(gsub("^governor_hold\\(gov, \"|\"$", "", hits))
})
must(identical(gov_reserves, list("reserve_calls", "reserve_usd")),
     "governor_check() holds back reserve_calls in its call stage and reserve_usd in its send stage")
must(all(unlist(c(gov_limits, gov_reserves)) %in% names(formals(ns$hr_governor))),
     "each limit governor_check() reads is an argument of hr_governor()")
# The line under a governor stage's limits that names its reserve.
reserve_line <- function(reserve) sprintf("%s, kept for closing = TRUE requests", reserve)
readers_budget <- basename(r_files[startsWith(basename(r_files), "doc-read-") &
  vapply(r_files, function(f) any(grepl("hr_budget(", readLines(f, warn = FALSE),
                                        fixed = TRUE)), logical(1))])
must(length(readers_budget) > 0, "readers size prompts with hr_budget()")
cache_documents <- isTRUE(ns$hr_options("cache_documents"))

draw_document_run <- function() {
  cv <- canvas("document-run", 785.8)
  heading(cv, "A document run",
          sprintf("%s() runs the stages of %s() in order: %s.", fn("answer_document", "doc"),
                  fn("gr_recipe", "doc"), paste(stages, collapse = ", ")))
  lx <- 24
  lw <- 400
  box(cv, lx, 84, lw, 40, list(ln("source: a file path, a URL or text")))
  sig <- function(f) sprintf("%s(%s)", f, paste(names(formals(get(f, envir = ns))),
                                                collapse = ", "))
  notes <- list(
    c("extractors and cleaners declare no model calls",
      sprintf("cache_documents = %s keeps a session cache", cache_documents)),
    c("segmenters that declare model calls:", paste(segment_calls, collapse = ", ")),
    "every reader declares model calls")
  y <- 124
  for (i in seq_along(stages)) {
    arrow(cv, c(lx + 120, y, lx + 120, y + 40))
    if (i > 1) txt(cv, lx + 132, y + 26, handed[[i - 1]], 14, bold = TRUE, cls = "object")
    y <- y + 40
    h <- 62 + 17 * length(notes[[i]])
    box(cv, lx, y, lw, h, c(
      list(ln(stages[[i]], 15, bold = TRUE, color = pal$doc$ink, cls = "stage"),
           ln(sig(stage_fns[[i]]), 13, cls = "fn")),
      lapply(notes[[i]], function(n) ln(n, 13, color = muted))), "doc")
    if (i == 1) ingest_y <- y
    if (i == 2) segment_mid <- y + h / 2
    if (i == 3) read_mid <- y + h / 2
    y <- y + h
  }
  arrow(cv, c(lx + 120, y, lx + 120, y + 40))
  txt(cv, lx + 132, y + 26, handed[[3]], 14, bold = TRUE, cls = "object")
  y <- y + 40
  box(cv, lx, y, lw, 44, list(ln(sprintf("the answer: %s",
                                         paste0("$", answer_fields, collapse = ", ")))))
  end_left <- y + 44

  # One request, through hr_call().
  rx <- 464
  rw <- 412
  box(cv, rx, 84, rw, 40, list(ln(sprintf("each model request: %s()", fn("hr_call", "core")),
                                  14, bold = TRUE, cls = "fn")), "core")
  arrow(cv, c(lx + lw, segment_mid, 444, segment_mid), head = FALSE)
  arrow(cv, c(lx + lw, read_mid, 444, read_mid, 444, 104, rx, 104))
  steps <- list(
    list(c(list(ln("1. governor, before the cache", 14, bold = TRUE)),
           name_lines(gov_limits[[1]], rw, cls = "limits-call"),
           list(ln(reserve_line(gov_reserves[[1]]), 13, color = muted, cls = "reserve-call"))),
         "core"),
    list(list(ln(sprintf("2. cache: %s()", fn("hr_cache_client", "core")), 14, bold = TRUE),
              ln("a hit is returned; nothing is sent", 13)), "core"),
    list(c(list(ln("3. governor, on a cache miss", 14, bold = TRUE)),
           name_lines(gov_limits[[2]], rw, cls = "limits-send"),
           list(ln(reserve_line(gov_reserves[[2]]), 13, color = muted, cls = "reserve-send"))),
         "core"),
    list(list(ln("4. the client answers it", 14, bold = TRUE),
              ln("a provider over HTTP, a mock or a replay", 13)), "neutral"),
    list(list(ln(sprintf("5. %s()", fn("trace_record", "core", internal = TRUE)), 14,
                 bold = TRUE, cls = "fn"),
              ln("adds the call as a step of the trace", 13)), "core"))
  y <- 124
  for (s in steps) {
    arrow(cv, c(rx + rw / 2, y, rx + rw / 2, y + 20))
    y <- y + 20
    h <- max(56, 12 + sum(vapply(s[[1]], function(l) l$size * 1.3, numeric(1))))
    box(cv, rx, y, rw, h, s[[1]], s[[2]])
    y <- y + h
  }
  txt(cv, rx, y + 26, sprintf("A refused request is not sent; %s()", fn("hr_governor", "core")),
      13, color = muted)
  txt(cv, rx, y + 44, "sets the limits for the run.", 13, color = muted)
  y <- y + 64
  box(cv, rx, y, rw, 62, list(
    ln(sprintf("budget: %s()", fn("hr_budget", "core")), 14, bold = TRUE, cls = "fn"),
    ln("readers fit each prompt to the model's", 13),
    ln("context window", 13)), "core")

  # The trace, through every stage.
  ty <- max(end_left, y + 62) + 24
  box(cv, 24, ty, 852, 62, list(
    ln(sprintf("trace: one gr_trace from %s() goes to every stage", fn("hr_trace", "core")), 14,
       bold = TRUE, cls = "fn"),
    ln(sprintf("A \"fast\" run of %s() records: %s", fn("gr_example", "doc"),
               paste(trace_labels, collapse = ", ")), 13)), "core")
  if (ty + 62 + 20 != cv$height) stop(sprintf("Set the document-run height to %s.",
                                              fmt(ty + 62 + 20)), call. = FALSE)

  svg_file(cv, "A document run",
           paste0("answer_document() runs ", length(stages), " stages in order: ",
                  paste(sprintf("%s with %s(), which hands on a %s", stages, stage_fns, handed),
                        collapse = "; "),
                  ". Segmenters and readers that declare model calls send each request ",
                  "through hr_call(): the governor checks ", paste(gov_limits[[1]], collapse = ", "),
                  " and ", gov_reserves[[1]], "; the cache answers a repeat; on a miss the ",
                  "governor checks ", paste(gov_limits[[2]], collapse = ", "), " and ",
                  gov_reserves[[2]], "; the client answers it; trace_record() adds a step. Readers size prompts with ",
                  "hr_budget(). One trace from hr_trace() goes to every stage."))
}

# ---------------------------------------------------------------------------
# 3. composition.svg
# ---------------------------------------------------------------------------

# The composition verbs: the exported functions of the files that build and
# sweep steps.
compose_files <- c("core-compose-step.R", "core-verify-command.R", "doc-steps.R",
                   "core-bench-sweep.R")
verbs <- sort(intersect(names(defined_in)[defined_in %in% compose_files], exports))

# The document steps, and what each takes and returns.
doc_steps <- list(ingest = ns$gr_step("ingest"), segment = ns$gr_step("segment"),
                  retrieve = ns$gr_step_retrieve(), read = ns$gr_step("read"))
must(identical(eval(formals(ns$gr_step)$kind), c("ingest", "segment", "read")),
     "gr_step() builds ingest, segment and read steps")
io <- lapply(doc_steps, function(s) c(attr(s, "input"), attr(s, "output")))
checked <- do.call(ns$hr_chain, c(doc_steps, list(name = "checked")))
settings <- ns$hr_settings(checked)
top_k <- settings$value[settings$step == "retrieve" & settings$param == "top_k"]
must(length(top_k) == 1, "a chain lists retrieve.top_k among its settings")
swept <- names(ns$hr_sweep(checked, data.frame(retrieve.top_k = c(2, 8))))

# A step reads its resolved settings as ctx$step_params (chain_run() in
# R/core-compose-step.R).
probe <- ns$hr_chain(p = ns$hr_step("p", function(input, ctx) ctx$step_params$k,
                                    params = list(k = 7L)), name = "probe")
must(identical(probe$run("x", list()), 7L), "a step in a chain reads ctx$step_params")

# The draft, check and revise chain: no step that is not held may follow a held command step.
rscript <- file.path(R.home("bin"), "Rscript")
cmd_visible <- ns$hr_step_command("check", c(rscript, "-e", "1"))
cmd_held <- ns$hr_step_command("held", c(rscript, "-e", "1"), held = TRUE)
must(!ns$step_held(cmd_visible) && ns$step_held(cmd_held),
     "hr_step_command() is held only with held = TRUE")
draft <- ns$hr_step("draft", function(input, ctx) input)
revise <- ns$hr_step("revise", function(input, ctx) input)
coding <- ns$hr_chain(draft = draft, check = cmd_visible, revise = revise, held = cmd_held,
                      name = "coding")
must(identical(names(attr(coding, "hr_steps")), c("draft", "check", "revise", "held")),
     "a chain takes draft, visible check, revise, held check")
held_error <- tryCatch({
  ns$hr_chain(draft = draft, held = cmd_held, revise = revise, name = "bad")
  character(0)
}, error = function(e) class(e))
must("hr_held_not_last" %in% held_error, "hr_chain() refuses a step after a held one")

draw_composition <- function() {
  cv <- canvas("composition", 742)
  heading(cv, "Composing steps",
          sprintf("%s() runs steps in order as one arm; each step takes what the one before returned.",
                  fn("hr_chain", "core")))
  section <- function(y, s) txt(cv, 24, y, s, 16, bold = TRUE)

  section(96, "A document chain")
  ctor <- c(ingest = "gr_step(\"ingest\")", segment = "gr_step(\"segment\")",
            retrieve = "gr_step_retrieve()", read = "gr_step(\"read\")")
  bw <- 184
  gap <- (852 - 4 * bw) / 3
  for (i in seq_along(doc_steps)) {
    x <- 24 + (i - 1) * (bw + gap)
    nm <- names(doc_steps)[[i]]
    box(cv, x, 108, bw, 70, list(
      ln(nm, 15, bold = TRUE, color = pal$doc$ink),
      ln(ctor[[nm]], 13, cls = "fn"),
      ln(sprintf("%s in, %s out", io[[nm]][1], io[[nm]][2]), 13, color = muted)), "doc")
    if (i < length(doc_steps)) arrow(cv, c(x + bw, 143, x + bw + gap, 143))
  }
  txt(cv, 24, 204, sprintf(paste0("hr_chain(..., name = \"checked\") returns one %s(); ",
                                  "%s() runs it like any arm."),
                           fn("hr_arm", "core"), fn("hr_benchmark", "core")), 13, color = muted)

  section(244, "Settings")
  bw <- 272
  gap <- (852 - 3 * bw) / 2
  row1 <- list(
    list(ln(sprintf("%s() in an %s()", fn("hr_param", "core"), fn("hr_schema", "core")), 14,
            bold = TRUE, cls = "fn"),
         ln("a type, a default and a range", 13)),
    list(ln(sprintf("%s(params, schema)", fn("hr_step", "core")), 14, bold = TRUE, cls = "fn"),
         ln(sprintf("%s() resolves them", fn("hr_validate", "core")), 13, cls = "fn")),
    list(ln("ctx$step_params", 14, bold = TRUE),
         ln("what the step reads when it runs", 13)))
  row2 <- list(
    list(ln(sprintf("%s(chain)", fn("hr_settings", "core")), 14, bold = TRUE, cls = "fn"),
         ln(sprintf("by path: retrieve.top_k = %s", top_k), 13)),
    list(ln(sprintf("%s(x, retrieve.top_k = 8)", fn("hr_set", "core")), 13, bold = TRUE,
            cls = "fn"),
         ln("builds the chain again", 13)),
    list(ln(sprintf("%s(chain, grid)", fn("hr_sweep", "core")), 14, bold = TRUE, cls = "fn"),
         ln("one arm per row, named as", 13), ln(swept[[1]], 13)))
  for (r in 1:2) {
    rows <- if (r == 1) row1 else row2
    y <- if (r == 1) 256 else 346
    for (i in 1:3) {
      x <- 24 + (i - 1) * (bw + gap)
      box(cv, x, y, bw, 62, rows[[i]], "core")
      if (i < 3) arrow(cv, c(x + bw, y + 31, x + bw + gap, y + 31))
    }
  }
  arrow(cv, c(24 + bw / 2, 318, 24 + bw / 2, 346))
  txt(cv, 24 + bw / 2 + 8, 337, "a chain lists them", 13, color = muted)
  txt(cv, 24, 432, sprintf("%s() records each swept setting as a param.* column.",
                           fn("hr_benchmark", "core")), 13, color = muted)
  txt(cv, 24, 450, sprintf("%s() finds arms that sent the same requests.",
                           fn("hr_sweep_check", "core")), 13, color = muted)

  section(478, "A draft, check and revise chain: held command steps come last")
  loop_boxes <- list(
    list(list(ln("draft", 15, bold = TRUE), ln("hr_step()", 13, cls = "fn"),
              ln("writes a draft", 13, color = muted)), "core"),
    list(list(ln("visible check", 15, bold = TRUE),
              ln(sprintf("%s()", fn("hr_step_command", "core")), 13, cls = "fn"),
              ln("held = FALSE", 13), ln("result in $check", 13, color = muted)),
         "core"),
    list(list(ln("revise", 15, bold = TRUE), ln("hr_step()", 13, cls = "fn"),
              ln("reads $check, rewrites", 13, color = muted)), "core"),
    list(list(ln("held check", 15, bold = TRUE, color = pal$accent$ink),
              ln("hr_step_command()", 13, cls = "fn"), ln("held = TRUE", 13),
              ln("kept from later steps", 13, color = muted)), "accent"))
  bw <- 192
  gap <- (852 - 4 * bw) / 3
  for (i in seq_along(loop_boxes)) {
    x <- 24 + (i - 1) * (bw + gap)
    box(cv, x, 492, bw, 96, loop_boxes[[i]][[1]], loop_boxes[[i]][[2]])
    if (i < length(loop_boxes)) arrow(cv, c(x + bw, 540, x + bw + gap, 540))
  }
  box(cv, 24, 612, 852, 70, list(
    ln("A held step returns its input unchanged and attaches its result as attr(output, \"hr_held\"),", 13),
    ln(sprintf("which a scorer from %s() reads. %s() refuses any other step after a held one,",
               fn("hr_scorer", "core"), fn("hr_chain", "core")), 13, cls = "fn"),
    ln("with class hr_held_not_last: draft, visible check, revise, held check is the order.", 13)),
    "accent", align = "start")
  verb_lines <- wrap(sprintf("The composition verbs: %s.", paste0(verbs, "()", collapse = ", ")),
                     852, 13)
  for (i in seq_along(verb_lines)) {
    txt(cv, 24, 708 + (i - 1) * 18, verb_lines[[i]], 13, color = muted, cls = "fn")
  }

  svg_file(cv, "Composing steps",
           paste0("A document chain built with hr_chain() from ",
                  paste(sprintf("%s (%s in, %s out)", names(doc_steps),
                                vapply(io, `[`, "", 1), vapply(io, `[`, "", 2)),
                        collapse = ", "),
                  ". Settings flow from hr_param() and hr_schema() through hr_step() and ",
                  "hr_validate() to ctx$step_params; hr_settings() lists them by path, hr_set() ",
                  "changes them and hr_sweep() makes one arm per row. A draft, check and revise ",
                  "chain runs draft, visible check, revise and held check. No step that is not held may follow a ",
                  "held command step."))
}

# ---------------------------------------------------------------------------
# 4. registry.svg
# ---------------------------------------------------------------------------

kinds <- ns$hr_kinds()
# Which layer registers each kind: the file whose hr_register_kind() call
# names it (register_doc_layer() in R/doc-modules.R, register_core_kinds() in
# R/core-registry-modules.R, register_agent_layer() in R/agent-kinds.R).
kind_owner <- character(0)
for (f in r_files) {
  src <- paste(readLines(f, warn = FALSE), collapse = "\n")
  hits <- regmatches(src, gregexpr("hr_register_kind\\(\"[a-z_]+\"", src))[[1]]
  for (h in hits) kind_owner[[sub("^hr_register_kind\\(\"([a-z_]+)\"$", "\\1", h)]] <- basename(f)
}
must(all(names(kinds) %in% names(kind_owner)), "every kind has an hr_register_kind() call")
# Where each kind's registry lives: what its `get` reads.
kind_store <- vapply(names(kinds), function(k) {
  g <- ns$hr_state$kind_access[[k]]$get
  paste(deparse(body(g)), collapse = "")
}, character(1))
must(all(grepl("^(gr|hr|ag)_state\\$[a-z_]+$", kind_store)), "each kind's get reads one registry")
# hr_register() goes through the kind's own function (R/doc-modules.R) and
# stamps the contract.
reader_set <- paste(deparse(ns$hr_state$kind_access$reader$set), collapse = "\n")
must(grepl("gr_register_reader(", reader_set, fixed = TRUE) &&
       grepl("stamp_contract(", reader_set, fixed = TRUE),
     "a reader registered by kind goes through gr_register_reader() and stamp_contract()")
must(calls_in_order(ns$hr_register, c("kind_access(kind, \"set\")", "hr_contract_version()")),
     "hr_register() finds the kind's set and passes the contract version")
must(calls_in_order(ns$gr_read, "registry_get(\"reader\", spec$reader)"),
     "gr_read() looks its reader up by name")
must(calls_in_order(ns$gr_read, "rd$fn(chunks, question, client, spec, trace)"),
     "gr_read() calls the entry's fn")
lookup_error <- tryCatch(ns$registry_get("reader", "no-such-reader"),
                         error = function(e) class(e)[1])
kind_error <- tryCatch(ns$registry_get("no-such-kind", "x"), error = function(e) class(e)[1])
must(identical(lookup_error, "gr_unknown_method") && identical(kind_error, "hr_unknown_kind"),
     "an unknown name and an unknown kind raise their own classes")
contract <- ns$hr_contract_version()
signal_contract <- ns$.hr_signal_contract
key_fields <- ns$.hr_calibration_key_fields

draw_registry <- function() {
  # The kinds take rows of three, wide enough for the longest registry
  # name, with one more cell for the legend; the panel grows by a row, and
  # everything under it moves down, for each row past two.
  ncols <- 3L
  kind_rows <- (length(kinds) + 1L + ncols - 1L) %/% ncols
  dy <- 70 * max(0L, kind_rows - 2L)
  cv <- canvas("registry", 750 + dy)
  heading(cv, "The registry and modules",
          sprintf("%s() stores a module of any kind, and %s() finds it by kind and name.",
                  fn("hr_register", "core"), fn("registry_get", "core", internal = TRUE)))
  txt(cv, 24, 96, "Registering", 16, bold = TRUE)
  reg <- list(
    list(ln(sprintf("%s(kind, name, fn,", fn("hr_register", "core")), 14, bold = TRUE,
            cls = "fn"),
         ln("..., version)", 14, bold = TRUE)),
    list(ln(sprintf("%s(kind, \"set\")", fn("kind_access", "core", internal = TRUE)), 14,
            bold = TRUE, cls = "fn"),
         ln("goes to the kind's own function,", 13),
         ln(sprintf("such as %s()", fn("gr_register_reader", "doc")), 13, cls = "fn")),
    list(ln("the entry keeps", 14, bold = TRUE),
         ln(sprintf("version, and contract = \"%s\"", contract), 13)))
  bw <- 272
  gap <- (852 - 3 * bw) / 2
  for (i in 1:3) {
    x <- 24 + (i - 1) * (bw + gap)
    box(cv, x, 108, bw, 64, reg[[i]], "neutral")
    if (i < 3) arrow(cv, c(x + bw, 140, x + bw + gap, 140))
  }
  arrow(cv, c(24 + 2 * (bw + gap) + bw / 2, 172, 24 + 2 * (bw + gap) + bw / 2, 196))

  # The kinds, from hr_kinds(), colored by the layer that registers them.
  rect(cv, 24, 196, 852, 180 + dy, "neutral", fill = "#ffffff")
  txt(cv, 40, 220, sprintf("The registry: %d kinds, listed by %s()", length(kinds),
                           fn("hr_modules", "core")), 15, bold = TRUE)
  cw <- (852 - 32 - 12 * (ncols - 1L)) / ncols
  for (i in seq_along(kinds)) {
    k <- names(kinds)[[i]]
    st <- if (startsWith(kind_owner[[k]], "core-")) "core"
          else if (startsWith(kind_owner[[k]], "agent-")) "agent" else "doc"
    col <- (i - 1) %% ncols
    row <- (i - 1) %/% ncols
    box(cv, 40 + col * (cw + 12), 234 + row * 70, cw, 58, list(
      ln(k, 15, bold = TRUE, color = pal[[st]]$ink, cls = "kind"),
      ln(kind_store[[k]], 13)), st)
  }
  # The legend sits in the empty cell after the last kind.
  lcol <- length(kinds) %% ncols
  lrow <- length(kinds) %/% ncols
  lx <- 40 + lcol * (cw + 12)
  ly <- 234 + lrow * 70
  # One legend entry per layer that registers a kind: in a row when the
  # legend has a row of its own, else stacked in its cell.
  owners <- unique(vapply(names(kinds), function(k) {
    if (startsWith(kind_owner[[k]], "core-")) "core"
    else if (startsWith(kind_owner[[k]], "agent-")) "agent" else "doc"
  }, ""))
  legend <- c(doc = "document layer kind", core = "core kind", agent = "agent layer kind")
  legend <- legend[intersect(names(legend), owners)]
  for (j in seq_along(legend)) {
    if (lcol == 0L) {
      ex <- lx + (j - 1) * 200
      ey <- ly + 21
    } else {
      ex <- lx
      ey <- ly + 8 + (j - 1) * 20
    }
    must(ex + 200 <= 876, "the legend fits the panel")
    rect(cv, ex, ey, 18, 14, names(legend)[j], rx = 3)
    txt(cv, ex + 26, ey + 12, legend[[j]], 13)
  }

  txt(cv, 24, 430 + dy, "Looking up", 16, bold = TRUE)
  # registry_get() reads the registry.
  arrow(cv, c(24 + bw + gap + bw / 2, 376 + dy, 24 + bw + gap + bw / 2, 442 + dy))
  look <- list(
    list(ln("a spec names a module", 14, bold = TRUE),
         ln("spec$reader = \"stuff\"", 13)),
    list(ln(sprintf("%s(\"reader\", name)", fn("registry_get", "core", internal = TRUE)), 14,
            bold = TRUE, cls = "fn"),
         ln(sprintf("via %s(kind, \"get\")", "kind_access"), 13, cls = "fn")),
    list(ln(sprintf("%s() calls the entry's fn", fn("gr_read", "doc")), 13, bold = TRUE,
            cls = "fn"),
         ln("rd$fn(chunks, question,", 13), ln("client, spec, trace)", 13)))
  for (i in 1:3) {
    x <- 24 + (i - 1) * (bw + gap)
    box(cv, x, 442 + dy, bw, 64, look[[i]], "neutral")
    if (i < 3) arrow(cv, c(x + bw, 474 + dy, x + bw + gap, 474 + dy))
  }
  txt(cv, 24, 524 + dy, sprintf("An unknown name is an error of class %s, which lists the registered names;",
                           lookup_error), 13, color = pal$accent$ink)
  txt(cv, 24, 542 + dy, sprintf("an unknown kind is an error of class %s.", kind_error), 13,
      color = pal$accent$ink)

  txt(cv, 24, 582 + dy, "Two contracts", 16, bold = TRUE)
  hw <- (852 - 16) / 2
  box(cv, 24, 594 + dy, hw, 132, list(
    ln(sprintf("Modules: contract %s", contract), 15, bold = TRUE, color = pal$core$ink),
    ln(sprintf("%s() returns \"%s\"", fn("hr_contract_version", "core", internal = TRUE),
               contract), 13, cls = "fn"),
    ln("hr_register() records it on each entry", 13, cls = "fn"),
    ln(sprintf("%s() reports which rules a", fn("hr_check_module", "core")), 13, cls = "fn"),
    ln("module breaks, and does not refuse it", 13)), "core")
  sig_lines <- wrap(sprintf("A record is keyed by %s.", paste(key_fields, collapse = ", ")),
                    hw - 24, 13)
  box(cv, 24 + hw + 16, 594 + dy, hw, 132, c(
    list(ln(sprintf("Signal calibrations: contract %s", signal_contract), 15, bold = TRUE,
            color = pal$core$ink),
         ln(sprintf(".hr_signal_contract stays \"%s\", apart from", signal_contract), 13),
         ln(sprintf("modules, for %s()", fn("hr_calibrate_signal", "core")), 13, cls = "fn")),
    lapply(sig_lines, function(s) ln(s, 13))), "core")

  svg_file(cv, "The registry and modules",
           paste0("hr_register(kind, name, fn, ..., version) finds the kind's own function ",
                  "through kind_access(kind, \"set\") and the entry keeps its version and ",
                  "contract ", contract, ". The registry has ", length(kinds), " kinds: ",
                  paste(sprintf("%s (%s)", names(kinds), kind_store), collapse = ", "),
                  ". A lookup such as gr_read() calls registry_get(\"reader\", name), which ",
                  "reads through kind_access(kind, \"get\"), and calls the entry's fn; an ",
                  "unknown name raises ", lookup_error, " and an unknown kind ", kind_error,
                  ". Modules follow contract ", contract, "; signal calibrations keep contract ",
                  signal_contract, " (.hr_signal_contract)."))
}

# ---------------------------------------------------------------------------
# 5. request.svg
# ---------------------------------------------------------------------------

# The life of one request through hr_call(), in the order model_call() takes
# it (R/core-transport-call.R): the checks made before anything is counted
# (tools, the secret guard), the cap, the governor's call stage, the
# client's dispatch, the trace step, then a context overflow and its one
# retry. A prompt that leaves no room for a reply is recorded and not sent.
must(calls_in_order(ns$model_call, c(
  "call_cap(", "max_output <= 0L", "trace_record(trace", "governor_check(trace, gate, \"call\")",
  "client_dispatch(client, req)", "governor_refuse(trace", "is_context_overflow(res)",
  "trace_record(trace", "signalCondition(", "overflow_refit(", "model_call(client, smaller")),
  "model_call() caps the reply, checks the governor, dispatches, records, then retries an overflow")
must(calls_in_order(ns$model_call, c("request_has_tools(messages, tools)",
                                     "outbound_secret_check(messages, tools)", "call_cap(")),
     "model_call() refuses tools a client cannot send and a credential in the request before the cap")
must(calls_in_order(get("client_dispatch.gr_client", envir = ns),
                    c("cache_get(", "offline_refuse(client, req$model)", "req$admit()")),
     "a client refuses an offline_only request after the cache and before the spend check")
secret_class <- "hr_secret_outbound"
must(any(grepl(secret_class, deparse(body(ns$outbound_secret_check)), fixed = TRUE)),
     "a credential in a request is refused with class hr_secret_outbound")
must(grepl("hr_tools_unsupported", paste(deparse(body(ns$model_call), width.cutoff = 500L),
                                         collapse = "\n"), fixed = TRUE),
     "tools to a client that cannot send them are refused with class hr_tools_unsupported")
must(grepl("overflow_retry = TRUE", paste(deparse(body(ns$model_call), width.cutoff = 500L),
                                          collapse = "\n"), fixed = TRUE),
     "an overflow is retried once, marked overflow_retry = TRUE")
# A replay client checks the send stage and answers from its recording; it
# has no cache (R/core-transport-call.R).
must(calls_in_order(get("client_dispatch.gr_replay_client", envir = ns),
                    c("req$admit()", "replay_lookup(client, req)")),
     "a replay client checks the send stage and then looks the request up")
# What the cache does not keep.
dispatch_src <- paste(deparse(body(get("client_dispatch.gr_client", envir = ns)),
                              width.cutoff = 500L), collapse = "\n")
must(grepl("isTRUE(res$ok) && !identical(res$finish_reason, \"length\") && usable(res)",
           dispatch_src, fixed = TRUE),
     "the cache keeps only a usable reply that was not cut off")
# HTTP retries (R/core-transport-http.R).
http_src <- paste(deparse(body(ns$http_call), width.cutoff = 500L), collapse = "\n")
must(all(vapply(c("retryable_response(resp, status)", "again && attempt <= client$max_retries"),
                grepl, NA, x = http_src, fixed = TRUE)) &&
       grepl("status %in% .retryable_status", paste(deparse(body(ns$retryable_response)),
                                                    collapse = "\n"), fixed = TRUE) && grepl("out_of_quota(status, body_text)", http_src, fixed = TRUE),
     "http_call() retries the retryable statuses up to max_retries, and not an account out of quota")
retry_status <- ns$.retryable_status
max_retries <- ns$gr_defaults$max_retries
on_overflow_default <- ns$gr_defaults$on_overflow
must(identical(on_overflow_default, "error"), "on_overflow is \"error\" by default")
must(identical(ns$check_closing(TRUE), TRUE), "hr_call() takes closing = TRUE")
# deparse() breaks a line after `if (...)`, so whitespace is made one space.
gov_src <- gsub("\\s+", " ", paste(deparse(body(ns$governor_check), width.cutoff = 500L),
                                   collapse = " "))
must(grepl("hold <- if (closing) 0 else governor_hold(gov, \"reserve_calls\"", gov_src,
           fixed = TRUE) &&
       grepl("hold <- if (closing) 0 else governor_hold(gov, \"reserve_usd\"", gov_src,
             fixed = TRUE),
     "a closing request may spend reserve_calls and reserve_usd")
must(grepl("\"hr_budget_refused\"", gov_src, fixed = TRUE), "a refusal has class hr_budget_refused")
overflow_phrases <- ns$.hr_overflow_phrases
must("prompt is too long" %in% overflow_phrases, "\"prompt is too long\" names an overflow")

draw_request <- function() {
  # The height is checked at the end, as for document-run.svg.
  cv <- canvas("request", 1033)
  heading(cv, "The life of one request",
          sprintf("%s() takes each request down these steps; a refusal, a hit or no room ends it early.",
                  fn("hr_call", "core")))
  mx <- 24
  mw <- 500
  ox <- 564
  ow <- 312
  box(cv, mx, 84, mw, 40, list(ln(sprintf("%s(client, messages, ..., closing = FALSE)",
                                          fn("hr_call", "core")), 14, bold = TRUE, cls = "fn")),
      "core")
  step <- function(title, ...) c(list(ln(title, 14, bold = TRUE, cls = "step")), list(...))
  rows <- list(
    list(main = step("1. checks before anything is counted",
                     ln("tools or tool messages to a client that cannot", 13),
                     ln("send them: class hr_tools_unsupported", 13),
                     ln(sprintf("under %s(secret_guard = TRUE), a credential's",
                                fn("hr_options", "core")), 13, cls = "fn"),
                     ln(sprintf("value in the request: class %s", secret_class), 13)),
         out = list(ln("an error", 14, bold = TRUE, color = pal$accent$ink),
                    ln("nothing is sent, nothing is paid", 13),
                    ln("and nothing is recorded", 13)), out_style = "accent"),
    list(main = step(sprintf("2. count and cap: %s()", fn("hr_count_tokens", "core")),
                     ln("counts the prompt; max_output is held to the model's", 13),
                     ln("output limit and to the room its context window leaves", 13)),
         out = list(ln("no room for a reply", 14, bold = TRUE, color = pal$accent$ink),
                    ln("a failed result with status 0;", 13),
                    ln("a step of the trace, never sent", 13)), out_style = "accent"),
    list(main = do.call(step, c(list("3. governor, before the cache"),
                                name_lines(gov_limits[[1]], mw, cls = "limits-call"),
                                list(ln(reserve_line(gov_reserves[[1]]), 13, color = muted,
                                        cls = "reserve-call")))),
         out = list(ln("refused", 14, bold = TRUE, color = pal$accent$ink),
                    ln("ok = FALSE, refused = TRUE;", 13),
                    ln("class hr_budget_refused;", 13),
                    ln("not sent and not a step", 13)), out_style = "accent"),
    list(main = step(sprintf("4. cache: %s()", fn("hr_cache_client", "core")),
                     ln(sprintf("an %s() answers from its recording", fn("hr_replay_client", "core")),
                        13, cls = "fn"),
                     ln("instead, and has no cache", 13)),
         out = list(ln("a hit", 14, bold = TRUE),
                    ln("returned with cached = TRUE and", 13),
                    ln("attempts = 0; nothing is paid", 13)), out_style = "core"),
    list(main = do.call(step, c(list("5. governor, on a cache miss"),
                                list(ln(sprintf("first, under %s(offline_only = TRUE), a",
                                                fn("hr_options", "core")), 13, cls = "fn"),
                                     ln("client that is not a mock or replay: hr_offline_only", 13)),
                                name_lines(gov_limits[[2]], mw, cls = "limits-send"),
                                list(ln(reserve_line(gov_reserves[[2]]), 13, color = muted,
                                        cls = "reserve-send")))),
         out = list(ln("refused", 14, bold = TRUE, color = pal$accent$ink),
                    ln("as at step 3, or under offline_only", 13),
                    ln("an error; nothing is sent or paid", 13)), out_style = "accent"),
    list(main = step("6. the client sends it",
                     ln(sprintf("%s() retries a dropped connection and HTTP",
                                fn("hr_client", "core")), 13, cls = "fn"),
                     ln(paste(paste(retry_status[-length(retry_status)], collapse = ", "), "and",
                              retry_status[length(retry_status)]), 13, cls = "retry-status"),
                     ln(sprintf("up to max_retries = %d times, pausing between tries;",
                                max_retries), 13),
                     ln("an account out of quota is not retried", 13)),
         main_style = "neutral",
         out = list(ln("the reply is cached", 14, bold = TRUE),
                    ln("unless it failed, was cut off at", 13),
                    ln("its cap or fails the caller's check", 13)), out_style = "core"),
    list(main = step(sprintf("7. %s()", fn("trace_record", "core", internal = TRUE)),
                     ln("adds one step: tokens, cost, seconds, when it started", 13),
                     ln("and ended, and the overflow fields when there is one", 13))),
    list(main = step("8. context overflow",
                     ln("a 400, 413 or 422 whose body says the prompt is too long", 13),
                     ln("signals hr_context_overflow", 13)),
         out = list(ln(sprintf("%s(on_overflow = fn)", fn("hr_options", "core")), 14, bold = TRUE,
                       cls = "fn"),
                    ln("fn makes a smaller prompt, sent", 13),
                    ln("once, from step 2 again; the default", 13),
                    ln(sprintf("\"%s\" returns the failure", on_overflow_default), 13)),
         out_style = "core"))
  need <- function(lines) ceiling(12 + sum(vapply(lines, function(l) l$size * 1.3, numeric(1))))
  y <- 124
  for (r in rows) {
    arrow(cv, c(mx + mw / 2, y, mx + mw / 2, y + 20))
    y <- y + 20
    h <- max(56, need(r$main), if (!is.null(r$out)) need(r$out) else 0)
    box(cv, mx, y, mw, h, r$main, r$main_style %||% "core")
    if (!is.null(r$out)) {
      arrow(cv, c(mx + mw, y + h / 2, ox, y + h / 2), r$out_style)
      box(cv, ox, y, ow, h, r$out, r$out_style)
    }
    y <- y + h
  }
  arrow(cv, c(mx + mw / 2, y, mx + mw / 2, y + 20))
  y <- y + 20
  box(cv, mx, y, 852, 44, list(ln(
    "the result: a gr_result with $ok, $text, $usage, $cached, $attempts and more", 14)))
  if (y + 44 + 20 != cv$height) stop(sprintf("Set the request height to %s.", fmt(y + 44 + 20)),
                                     call. = FALSE)

  svg_file(cv, "The life of one request",
           paste0("hr_call() takes a request through eight steps. 1: it refuses, with an ",
                  "error and nothing sent, tools to a client that cannot send them ",
                  "(hr_tools_unsupported) and, under secret_guard, a credential's value in the ",
                  "request (", secret_class, "). 2: it counts the prompt and ",
                  "caps the reply; a prompt that leaves no room is a failed step, not sent. ",
                  "3: the governor checks ", paste(gov_limits[[1]], collapse = ", "), " and ",
                  gov_reserves[[1]], "; a refused request is not sent and not a step. 4: the cache of ",
                  "hr_cache_client() returns a hit with nothing paid; a replay client answers ",
                  "from its recording. 5: on a miss, under offline_only, a client that is not a ",
                  "mock or replay is refused (hr_offline_only); then the governor checks ",
                  paste(gov_limits[[2]], collapse = ", "), " and ", gov_reserves[[2]],
                  ". A closing request may spend the ",
                  "reserves. 6: the client sends it; hr_client() retries a dropped connection and ",
                  "HTTP ", paste(retry_status, collapse = ", "), " up to ", max_retries,
                  " times, and the cache keeps a usable reply. 7: trace_record() adds the step. ",
                  "8: a provider's refusal of a prompt that is too long signals ",
                  "hr_context_overflow, and an on_overflow function can retry it once with a ",
                  "smaller prompt. The call returns a gr_result."))
}

# ---------------------------------------------------------------------------
# 6. agent-loop.svg
# ---------------------------------------------------------------------------

# The loop's steps are in this order in ag_loop_react_min(), and the gate
# runs the visible tests before the hidden ones.
must(calls_in_order(ns$ag_loop_react_min,
                    c("hr_governor_tick(", "hr_context_apply(", "hr_call", "ag_loop_finish(",
                      "ag_policy_check(")),
     "ag_loop_react_min() no longer ticks the governor, fits the context and calls the model in that order, then finishes or checks the policy")
must(calls_in_order(ns$ag_loop_finish, "ag_loop_gate("),
     "ag_loop_finish() no longer runs the gate")
must(calls_in_order(ns$ag_loop_gate_hidden, c("ag_gate_tests(ctx, state = state)", "ag_gate_tests(ctx, hidden = TRUE")),
     "ag_loop_gate_hidden() no longer runs the visible tests before the hidden ones")
loop_states <- names(ns$ag_terminal_states())
must(all(c("passed", "failed", "submitted", "budget", "guard", "denied", "stopped", "error") %in%
           loop_states), "a terminal state the loop diagram names is gone")
loop_repair_rounds <- ns$hr_config("laptop")$values[["repair.rounds"]]
loop_trigger <- ns$hr_config("laptop")$values[["context.trigger_fraction"]]

draw_agent_loop <- function() {
  # The height is checked at the end, as for request.svg.
  cv <- canvas("agent-loop", 881)
  heading(cv, "The coding-agent loop",
          sprintf("%s() repeats these steps until the run reaches one of its %d terminal states.",
                  fn("ag_run", "agent"), length(loop_states)))
  mx <- 24
  mw <- 500
  ox <- 564
  ow <- 312
  box(cv, mx, 84, mw, 40, list(ln(sprintf("%s(task, client, config)", fn("ag_run", "agent")), 14,
                                  bold = TRUE, cls = "fn")), "agent")
  step <- function(title, ...) c(list(ln(title, 14, bold = TRUE, cls = "step")), list(...))
  state <- function(s) ln(s, 14, bold = TRUE, color = pal$accent$ink, cls = "state")
  rows <- list(
    list(main = step("1. the STOP file and the caps",
                     ln("a STOP file in the run folder ends the run;", 13),
                     ln(sprintf("%s() checks every cap before the step",
                                fn("hr_governor_tick", "core")), 13, cls = "fn")),
         out = list(state("stopped, or budget"),
                    ln("a cap event names the limit", 13)), out_style = "accent"),
    list(main = step(sprintf("2. context: %s()", fn("hr_context_apply", "core")),
                     ln(sprintf("past %s of the context budget the strategy compacts", loop_trigger),
                        13, cls = "trigger"),
                     ln("the history and restates the constraints;", 13),
                     ln("a compaction event lists each message it changed", 13)),
         out = list(ln("close to a cap", 14, bold = TRUE),
                    ln("the model is told once to wrap", 13),
                    ln("up: a guard event, near_budget", 13)), out_style = "core"),
    list(main = step(sprintf("3. request: %s()", fn("hr_call", "core")),
                     ln("the messages and the tools offered go to the model;", 13),
                     ln("a reply cut off at the output cap is asked for again", 13)),
         out = list(state("error, or budget"),
                    ln("a failed model call ends the run;", 13),
                    ln("so does a cap the request meets", 13)), out_style = "accent"),
    list(main = step("4. the reply asks for tool calls",
                     ln(sprintf("%s() allows or denies each one;",
                                fn("ag_policy_check", "agent", internal = TRUE)), 13, cls = "fn"),
                     ln("an allowed call runs, a built-in tool in the sandbox;", 13),
                     ln("a change to a protected path is put back; a policy", 13),
                     ln("event and a tool event for each call, then step 1 again", 13)),
         out = list(state("guard, or denied"),
                    ln("repeated or bad calls, or too", 13),
                    ln("many denials, end the run", 13)), out_style = "accent"),
    list(main = step("5. the reply asks for none: the model is done",
                     ln("with no file changed it is asked once to make", 13),
                     ln(sprintf("the change; then the gate runs: %s()",
                                fn("ag_loop_gate", "agent", internal = TRUE)), 13, cls = "fn")),
         out = list(state("submitted"),
                    ln("the task has no tests to run, or", 13),
                    ln("the model was told to ask, and did", 13)), out_style = "accent"),
    list(main = step("6. the gate: the tests the model may see",
                     ln("they run in the sandbox; while repair rounds remain", 13),
                     ln(sprintf("(repair.rounds = %d) a failure goes back to the model,", loop_repair_rounds),
                        13, cls = "repair-rounds"),
                     ln("and the loop goes on from step 1;", 13),
                     ln("each round is a repair event", 13)),
         out = list(state("passed, or failed"),
                    ln("with no hidden tests these", 13),
                    ln("decide; when the rounds are", 13),
                    ln("spent the best attempt is kept;", 13),
                    ln("tests out of memory end it as error", 13)), out_style = "accent"),
    list(main = step("7. the gate: hidden tests, when the task has them",
                     ln("they run once, after the visible tests pass or the", 13),
                     ln("rounds are spent; their output never reaches the model", 13)),
         out = list(state("passed, or failed"),
                    ln("the hidden tests decide;", 13),
                    ln("out of memory ends it as error", 13)), out_style = "accent"))
  need <- function(lines) ceiling(12 + sum(vapply(lines, function(l) l$size * 1.3, numeric(1))))
  y <- 124
  for (r in rows) {
    arrow(cv, c(mx + mw / 2, y, mx + mw / 2, y + 20), "agent")
    y <- y + 20
    h <- max(56, need(r$main), need(r$out))
    box(cv, mx, y, mw, h, r$main, "agent")
    arrow(cv, c(mx + mw, y + h / 2, ox, y + h / 2), r$out_style)
    box(cv, ox, y, ow, h, r$out, r$out_style)
    y <- y + h
  }
  arrow(cv, c(mx + mw / 2, y, mx + mw / 2, y + 20), "agent")
  y <- y + 20
  box(cv, mx, y, 852, 44, list(ln(
    "the result: an ag_result with $status, $stop_reason, $failure_kind, $patch and $trace", 14)))
  if (y + 44 + 20 != cv$height) stop(sprintf("Set the agent-loop height to %s.", fmt(y + 44 + 20)),
                                     call. = FALSE)

  svg_file(cv, "The coding-agent loop",
           paste0("ag_run() repeats seven steps until the run reaches one of its ",
                  length(loop_states), " terminal states (", paste(loop_states, collapse = ", "),
                  "). 1: a STOP file ends the run as stopped, and hr_governor_tick() checks every ",
                  "cap, ending it as budget. 2: hr_context_apply() compacts the history past ",
                  loop_trigger, " of the context budget and restates the constraints; close to a ",
                  "cap the model is told once to wrap up. 3: hr_call() sends the messages and the ",
                  "tools; a failed model call ends the run as error, a cap the request meets as ",
                  "budget. 4: when the reply asks for ",
                  "tool calls, ag_policy_check() allows or denies each, allowed calls run, the ",
                  "built-in tools in the sandbox, changes to protected paths are put back, and the loop returns to step ",
                  "1; repeated or bad calls end the run as guard, too many denials as denied. 5: ",
                  "when the reply asks for none the model is done; a task with no tests ends as ",
                  "submitted, as does a model told to ask questions that asked; otherwise ag_loop_gate() runs. 6: the tests the model may see run; ",
                  "while repair rounds remain (repair.rounds = ", loop_repair_rounds, ") a failure ",
                  "goes back to the model and the loop goes on; with no hidden tests they decide ",
                  "passed or failed, and the best attempt is kept. 7: hidden tests, when the task ",
                  "has them, run once after the visible tests pass or the rounds are spent, their ",
                  "output never reaches the model, and they decide passed or failed. A test run out ",
                  "of memory ends the run as error. The run ",
                  "returns an ag_result."))
}

# ---------------------------------------------------------------------------
# 7 to 13. The stages of a coding-agent run
# ---------------------------------------------------------------------------

# The facts the seven diagrams below share, read from the package.
agent_cfg <- ns$hr_config("automated")$values
agent_num <- function(v) format(v, big.mark = ",", scientific = FALSE, trim = TRUE)
must(calls_in_order(ns$ag_run, c("ag_choose_profile(", "ag_preflight(", "ag_run_dir(", "ag_sandbox",
                                 "ag_run_prepare(", "hr_trace(", "ag_run_messages(", "ag_run_ctx(",
                                 "ag_run_baseline(", "ag_run_loop(", "ag_finish(")),
     "ag_run() no longer prepares, loops and finishes in the order drawn")
must(calls_in_order(ns$ag_loop_react_min, c("ag_policy_check(", "ctx$tool_runner(", "ag_loop_protect(",
                                            "\"tool\"", "ag_guard_count(", "max_denials")),
     "a tool call no longer passes the policy, the tool, the protected paths and the guards in that order")
must(calls_in_order(ns$ag_tool_run, c("ag_parse_args(", "entry$fn(", "ag_cap_observation(")),
     "ag_tool_run() no longer checks the arguments, runs the tool and caps its output in that order")
must(calls_in_order(ns$ag_finish, c("ag_checkpoint_save(", "ag_take_own_tests(", "sb$diff()",
                                    "hr_secrets_found(", "ag_extra_verdicts(", "\"patch.diff\"",
                                    "hr_trace_save(", "ag_trace_secrets(", "ag_apply_patch(",
                                    "ag_deliver_branch(", "\"result.json\"", "ag_report(")),
     "ag_finish() no longer writes the patch, the trace, the result and the report in the order drawn")
must(calls_in_order(ns$ag_resume_once, c("hr_config_hash(saved)", "\"checkpoint.rds\"", "\"stopped\"",
                                         "ag_run_base_ref(", "sb$reset(cp$patch)", "\"STOP\"",
                                         "ag_governor_left(", "ag_run_loop(", "ag_finish(")),
     "ag_resume() no longer checks, rebuilds and goes on in the order drawn")

# The main column of a stage: numbered boxes joined by arrows, each with what
# it can lead to beside it. `rows` is a list of `main` and `out` line lists
# and an `out_style`; an `out` of NULL leaves the side empty. Returns the y
# below the last box.
stage_rows <- function(cv, y, rows, style = "agent", mx = 24, mw = 500, ox = 564, ow = 312) {
  need <- function(lines) ceiling(12 + sum(vapply(lines, function(l) l$size * 1.3, numeric(1))))
  for (i in seq_along(rows)) {
    r <- rows[[i]]
    if (i > 1L) {
      arrow(cv, c(mx + mw / 2, y, mx + mw / 2, y + 20), style)
      y <- y + 20
    }
    h <- max(48, need(r$main), if (!is.null(r$out)) need(r$out))
    box(cv, mx, y, mw, h, r$main, style)
    if (!is.null(r$out)) {
      arrow(cv, c(mx + mw, y + h / 2, ox, y + h / 2), r$out_style)
      box(cv, ox, y, ow, h, r$out, r$out_style)
    }
    y <- y + h
  }
  y
}
stage <- function(title, ...) {
  c(list(ln(title, 14, bold = TRUE, cls = "step")), lapply(list(...), ln, size = 13))
}
ends_as <- function(title, ...) {
  c(list(ln(title, 14, bold = TRUE, color = pal$accent$ink, cls = "state")),
    lapply(list(...), ln, size = 13))
}
check_height <- function(cv, y) {
  if (y + 20 != cv$height) stop(sprintf("Set the %s height to %s.", cv$stem, fmt(y + 20)),
                                call. = FALSE)
}

# 7. agent-run.svg: the whole run on one page.
draw_agent_run <- function() {
  cv <- canvas("agent-run", 590)
  heading(cv, "A coding-agent run, start to end",
          sprintf("%s() works on a copy; your repository is only read.", fn("ag_run", "agent")))
  given <- list(c("your repository", "one commit of it"), c("the task", fn("ag_task", "agent")),
                c("the configuration", fn("hr_config", "core")), c("the model", fn("hr_client", "core")))
  w <- 198
  for (i in seq_along(given)) {
    x <- 24 + (i - 1) * (w + 20)
    box(cv, x, 84, w, 48, list(ln(given[[i]][1], 14, bold = TRUE),
                               ln(if (i == 1L) given[[i]][2] else paste0(given[[i]][2], "()"), 13)))
    arrow(cv, c(x + w / 2, 132, x + w / 2, 156))
  }
  box(cv, 24, 156, 852, 56, stage("1. Prepare",
      "check the settings, copy the commit into a sandbox, write the first messages"), "agent")
  arrow(cv, c(274, 212, 274, 236), "agent")
  box(cv, 24, 236, 500, 76, stage("2. The loop",
      "the model asks for a tool; the policy judges the call;",
      "the tool runs in the sandbox; the model reads the result"), "agent")
  box(cv, 584, 236, 292, 76, ends_as("a cap or a guard ends it",
      "dollars, steps, calls, time;", "repeated, bad or refused calls"), "accent")
  arrow(cv, c(524, 258, 584, 258), "accent")
  arrow(cv, c(274, 312, 274, 344), "agent")
  box(cv, 24, 344, 500, 76, stage("3. The gate",
      "the model says it is done, so the harness runs the tests;",
      "hidden tests, when there are any, run last and decide"), "agent")
  box(cv, 584, 344, 292, 76, stage("repair",
      "the tests fail and rounds are left:", "the failures go back to the model"), "core")
  arrow(cv, c(524, 398, 584, 398), "core")
  arrow(cv, c(584, 366, 554, 366, 554, 292, 524, 292), "core", cls = "repair")
  arrow(cv, c(274, 420, 274, 444), "agent")
  box(cv, 24, 444, 852, 56, stage("4. Finish",
      "take the change as a patch, look for leaked credentials, write the record"), "agent")
  out <- list(c("patch.diff", "the change"), c("result.json", "how it ended"),
              c("report.html", "a page to read"), c("trace.json", "every request, event"))
  for (i in seq_along(out)) {
    x <- 24 + (i - 1) * (w + 20)
    arrow(cv, c(x + w / 2, 500, x + w / 2, 522))
    box(cv, x, 522, w, 48, list(ln(out[[i]][1], 14, bold = TRUE), ln(out[[i]][2], 13)))
  }
  check_height(cv, 570)
  svg_file(cv, "A coding-agent run, start to end",
           paste("ag_run() takes your repository, a task, a configuration and a model. 1, Prepare:",
                 "it checks the settings, copies one commit into a sandbox and writes the first",
                 "messages. 2, The loop: the model asks for a tool, the policy judges the call, the",
                 "tool runs in the sandbox and the model reads the result; a cap or a guard can end",
                 "the run here. 3, The gate: when the model says it is done the harness runs the",
                 "tests; while repair rounds are left a failure goes back to the loop; hidden tests,",
                 "when there are any, run last and decide. 4, Finish: the change is taken as a patch,",
                 "checked for leaked credentials and written with the record: patch.diff,",
                 "result.json, report.html and trace.json. Your repository is only read."))
}

# 8. agent-prepare.svg
draw_agent_prepare <- function() {
  cv <- canvas("agent-prepare", 572)
  heading(cv, "Stage 1: prepare",
          "Nothing is sent to a model until every step here has passed.")
  y <- stage_rows(cv, 84, list(
    list(main = stage("1. check the settings",
                      "a real model needs a sandbox that isolates it, and a",
                      "dollar cap that can act: a model with a known price"),
         out = ends_as("refused", "an error, before anything is", "written or spent"),
         out_style = "accent"),
    list(main = stage("2. open the run folder",
                      "run.json: the task, the settings' hash, the versions;",
                      "config.rds: the configuration itself")),
    list(main = stage(sprintf("3. make the sandbox: %s()", fn("ag_sandbox", "agent")),
                      "one commit's files, with no git history, no untracked",
                      "files and none of your uncommitted work"),
         out = c(list(ln("container, or copy", 14, bold = TRUE)),
                 lapply(c("container: no network, real models;",
                          "copy: this machine, offline only"), ln, size = 13)),
         out_style = "core"),
    list(main = stage("4. take out what hidden tests replace",
                      "a test file the task holds back is not left for the",
                      "model to read")),
    list(main = stage("5. write the first two messages",
                      "system: how to work, then the repository's own",
                      sprintf("%s; user: the task",
                              paste(agent_cfg[["instructions.files"]], collapse = " and "))),
         out = c(list(ln(sprintf("at most %s tokens", agent_num(agent_cfg[["instructions.max_tokens"]])),
                         14, bold = TRUE)),
                 lapply(c("of instruction files; the tools are", "sent beside the messages"),
                        ln, size = 13)), out_style = "core"),
    list(main = stage("6. optional: run the deciding tests once",
                      "verifier.baseline, off by default"),
         out = ends_as("error: task_invalid", "hidden tests that pass already"),
         out_style = "accent")))
  check_height(cv, y)
  svg_file(cv, "Stage 1: prepare",
           paste("Six steps before the first request. 1: the settings are checked; a real model",
                 "needs an isolating sandbox and a dollar cap that can act, or the run is refused",
                 "before anything is written or spent. 2: the run folder is opened with run.json and",
                 "config.rds. 3: ag_sandbox() lays out one commit's files, without git history,",
                 "untracked files or uncommitted work, in a container for real models or a copy on",
                 "this machine for offline clients. 4: test files the hidden tests replace are taken",
                 "out. 5: the system message (how to work, then AGENTS.md and CLAUDE.md) and the",
                 "user message (the task) are written. 6: with verifier.baseline on, the deciding",
                 "tests run once, and hidden tests that already pass end the run as task_invalid."))
}

# 9. agent-tool-call.svg
draw_agent_tool_call <- function() {
  rules <- names(ns$ag_policy_denials(ns$ag_policy()))
  cv <- canvas("agent-tool-call", 573)
  heading(cv, "Stage 2: one tool call",
          "What happens between the model asking for a tool and reading the answer.")
  rows <- list(
    list(main = c(stage(sprintf("1. the policy: %s()", fn("ag_policy_check", "agent")),
                        "rules read the call before anything runs, in this order:"),
                  name_lines(rules, 500, cls = "rule")),
         out = ends_as("denied", "the call does not run; the model is", "told the rule and the reason;",
                       sprintf("%d denials end the run", agent_cfg[["safety.max_denials"]])),
         out_style = "accent"),
    list(main = stage("2. the arguments and the path",
                      "arguments must fit the tool's definition; a path may",
                      "not leave the workspace, by .. or through a link"),
         out = c(list(ln("an answer, not a crash", 14, bold = TRUE)),
                 lapply(c("the model reads what was wrong", "and can ask again"), ln, size = 13)),
         out_style = "core"),
    list(main = stage("3. the tool runs in the sandbox",
                      sprintf("for at most %d seconds, with credentials hidden",
                              agent_cfg[["tools.timeout_s"]]))),
    list(main = stage("4. long output is cut",
                      sprintf("to %s tokens, its head and its tail",
                              agent_num(agent_cfg[["tools.output_tokens"]]))),
         out = c(list(ln("the full text is kept", 14, bold = TRUE)),
                 lapply("in .harnessr/spill, to view in parts", ln, size = 13)), out_style = "core"),
    list(main = stage("5. protected paths are compared again",
                      "the policy cannot see what a script writes, so any",
                      "change to the tests or their rules is put back"),
         out = ends_as("counted as a denial", "unless a test run left it behind"),
         out_style = "accent"),
    list(main = stage("6. the result joins the conversation",
                      "a policy event and a tool event go on the trace; the",
                      "guards count repeated and malformed calls"),
         out = ends_as("guard", sprintf("the same call %d times: a warning;", agent_cfg[["guards.repeat_threshold"]]),
                       sprintf("%d more: the run ends", agent_cfg[["guards.repeat_threshold"]])),
         out_style = "accent"))
  y <- stage_rows(cv, 84, rows)
  check_height(cv, y)
  svg_file(cv, "Stage 2: one tool call",
           paste0("Six steps for each tool call. 1: ag_policy_check() hears its rules in order (",
                  paste(rules, collapse = ", "), "); a denied call does not run, the model is told ",
                  "why, and ", agent_cfg[["safety.max_denials"]], " denials end the run. 2: the ",
                  "arguments and the path are checked; a bad one comes back as an answer the model ",
                  "can act on. 3: the tool runs in the sandbox under a time limit, with credentials ",
                  "hidden. 4: long output is cut to its head and tail and the full text kept in ",
                  ".harnessr/spill. 5: the protected paths are compared again and any change put ",
                  "back, which counts as a denial unless a test run left it. 6: the result joins ",
                  "the conversation, events go on the trace, and the guards count repeated and ",
                  "malformed calls."))
}

# 10. agent-context.svg: what trimming does to the conversation, to scale.
draw_agent_context <- function() {
  trigger <- agent_cfg[["context.trigger_fraction"]]
  keep <- agent_cfg[["context.keep_fraction"]]
  recent <- agent_cfg[["context.keep_recent"]]
  must(identical(agent_cfg[["context.strategy"]], "clear_tool_outputs"),
       "the default context strategy is clear_tool_outputs")
  cv <- canvas("agent-context", 424)
  heading(cv, "Stage 2: keeping the conversation in bounds",
          sprintf("Before every request, %s() measures the conversation against its budget.",
                  fn("hr_context_apply", "core")))
  x0 <- 24
  full <- 852
  at <- function(share) x0 + full * share
  # Shares of the budget: the first bar ends just past the trigger, the
  # second at the keep share. The two sides that are never cut stay as wide.
  bar <- function(y, parts, total, label) {
    txt(cv, x0, y - 10, label, 14, bold = TRUE)
    rect(cv, x0, y, full, 58, "neutral", rx = 4, dash = TRUE, fill = "#ffffff")
    from <- 0
    for (p in parts) {
      box(cv, at(from), y, full * p$share, 58, p$lines, p$style)
      from <- from + p$share
    }
    must(abs(from - total) < 1e-9, "the parts of a context bar add up")
  }
  fixed <- list(share = 0.17, style = "core", lines = list(ln("system and", 13), ln("the task", 13)))
  last <- list(share = 0.18, style = "core", lines = list(ln("the newest", 13),
                                                          ln(sprintf("%d messages", recent), 13)))
  long <- trigger + 0.02
  bar(124, list(fixed, list(share = long - 0.35, style = "agent",
                            lines = list(ln("older replies and tool results", 13, bold = TRUE),
                                         ln("the long part", 13))), last), long,
      "Before: the conversation has passed the trigger")
  bar(232, list(fixed, list(share = keep - 0.35, style = "agent",
                            lines = list(ln("old results", 13, bold = TRUE), ln("now stubs", 13))),
                last), keep, "After: cut down to the keep share")
  for (m in list(list(trigger, sprintf("trigger %s", trigger)), list(keep, sprintf("keep %s", keep)))) {
    add(cv, sprintf("<path d=\"M%s 106 L%s 302\" fill=\"none\" stroke=\"%s\" stroke-width=\"1.5\" stroke-dasharray=\"4 4\"/>",
                    fmt(at(m[[1]])), fmt(at(m[[1]])), pal$accent$line))
    txt(cv, at(m[[1]]), 318, m[[2]], 13, anchor = "middle", bold = TRUE, color = pal$accent$ink,
        cls = "mark")
  }
  txt(cv, at(1), 318, "the budget", 13, anchor = "end", bold = TRUE)
  box(cv, 24, 336, 852, 68, list(
    ln(sprintf("the budget: the model's window less its reply, and never above %s tokens",
               agent_num(agent_cfg[["context.max_tokens"]])), 13, cls = "budget"),
    ln("a stub names the call and what was left out, so the model can ask again", 13),
    ln("after a cut the task and the rule about tests are stated once more, last", 13)))
  check_height(cv, 404)
  svg_file(cv, "Stage 2: keeping the conversation in bounds",
           paste0("Two bars, drawn against the context budget. Before: the system message and task, ",
                  "the older replies and tool results, and the newest ", recent, " messages together ",
                  "pass the trigger, ", trigger, " of the budget. After: the oldest tool results are ",
                  "replaced by short stubs until the conversation is at the keep share, ", keep,
                  "; the system message and the newest ", recent, " messages are never cut. The ",
                  "budget is the model's window less its reply, at most ",
                  agent_num(agent_cfg[["context.max_tokens"]]), " tokens. A stub names the call, so ",
                  "the model can ask for the output again. After a cut the task and the rule about ",
                  "tests are restated last. hr_context_apply() does this before every request."))
}

# 11. agent-gate.svg
draw_agent_gate <- function() {
  cv <- canvas("agent-gate", 606)
  rounds <- agent_cfg[["repair.rounds"]]
  heading(cv, "Stage 3: the test gate",
          sprintf("%s() runs when the model replies with no tool call. A task with no tests ends submitted.",
                  fn("ag_loop_gate", "agent", internal = TRUE)))
  box(cv, 170, 84, 560, 76, stage("the harness runs the visible tests",
      "in the sandbox, whatever the model said about them; a test run",
      "that changes the tests themselves does not count"), "agent")
  w <- 270
  xs <- 24 + (0:2) * (w + 21)
  mid <- xs + w / 2
  # One branch line down from the shared box, then three arrows.
  arrow(cv, c(450, 160, 450, 176), "agent", head = FALSE)
  arrow(cv, c(mid[1], 176, mid[3], 176), "agent", head = FALSE)
  for (m in mid) arrow(cv, c(m, 176, m, 196), "agent")
  box(cv, xs[1], 196, w, 100, stage("they pass", "a verifier of yours named in", "verifier.kind can still turn",
                                    "the change down"), "doc")
  box(cv, xs[2], 196, w, 100, stage("they fail, no rounds left",
                                    sprintf("after %d repair rounds the best", rounds),
                                    "attempt is put back: the one", "with the most tests passed"), "agent")
  box(cv, xs[3], 196, w, 100, stage("they fail, rounds left",
                                    sprintf("the failures, about %d tokens", agent_cfg[["tools.feedback_tokens"]]),
                                    "of them, go to the model as", "its next message"), "core")
  arrow(cv, c(mid[3], 296, mid[3], 336), "core")
  box(cv, xs[3], 336, w, 76, stage("back to the loop", "the same caps still count;",
                                   "repair.strategy says from where"), "core")
  arrow(cv, c(mid[1], 296, mid[1], 336), "agent")
  arrow(cv, c(mid[2], 296, mid[2], 336), "agent")
  box(cv, 24, 336, 561, 44, list(ln("does the task have hidden tests?", 14, bold = TRUE, cls = "step")))
  arrow(cv, c(mid[1], 380, mid[1], 436), "agent")
  arrow(cv, c(mid[2], 380, mid[2], 436), "agent")
  txt(cv, mid[1] + 10, 412, "no", 13, bold = TRUE)
  txt(cv, mid[2] + 10, 412, "yes", 13, bold = TRUE)
  box(cv, xs[1], 436, w, 150, ends_as("passed, or failed", "the visible tests decide"), "accent")
  box(cv, xs[2], 436, 561, 150, c(
    list(ln("the hidden tests run once and decide", 14, bold = TRUE, cls = "step")),
    lapply(c("they are written into the sandbox, run, and taken out again;",
             "nothing about them is ever sent to the model, so there is",
             "no repair after them"), ln, size = 13),
    list(ln("passed, or failed", 14, bold = TRUE, color = pal$accent$ink, cls = "state"),
         ln("a failure here has the stop reason hidden_tests", 13))), "accent")
  check_height(cv, 586)
  svg_file(cv, "Stage 3: the test gate",
           paste0("When the model replies with no tool call the harness runs the visible tests in ",
                  "the sandbox; a task with no tests ends as submitted instead; a test run that changes the tests does not count. Three ways on. ",
                  "They fail with repair rounds left: the failures go to the model as its next ",
                  "message and the loop goes on under the same caps. They pass (a verifier named in ",
                  "verifier.kind can still turn the change down), or they fail with no rounds left, ",
                  "after ", rounds, " repair rounds, and the best attempt is put back. Then: a task ",
                  "with no hidden tests ends passed or failed by the visible ones. A task with hidden ",
                  "tests has them written in, run once and taken out; they decide passed or failed, ",
                  "and nothing about them is ever sent to the model."))
}

# 12. agent-finish.svg
draw_agent_finish <- function() {
  cv <- canvas("agent-finish", 540)
  heading(cv, "Stage 4: finish", "Every run ends here, whatever its status.")
  y <- stage_rows(cv, 84, list(
    list(main = stage("1. take the change as a patch",
                      "the workspace against the commit it started from;",
                      "new files a .gitignore covers are in it, or listed")),
    list(main = stage("2. look for credentials",
                      "in the patch, the last message, the model's notes",
                      "and, once it is saved, the whole trace"),
         out = ends_as("error: secret_in_output", "the patch, the last message and", "the report are withheld"),
         out_style = "accent"),
    list(main = stage("3. ask any verifiers in verifier.extra",
                      "their opinion is recorded and decides nothing")),
    list(main = stage("4. write patch.diff and the trace",
                      "trace.json holds every request, reply and event")),
    list(main = stage("5. hand it over, if you asked and it passed",
                      "nothing is pushed, and your branch is not moved"),
         out = c(list(ln("branch, or working tree", 14, bold = TRUE)),
                 lapply(c("deliver = \"branch\": a new branch;", "safety.apply_patch edits your files"),
                        ln, size = 13)), out_style = "core"),
    list(main = stage("6. write result.json and report.html",
                      sprintf("%s() reads the folder back", fn("ag_result", "agent"))))))
  check_height(cv, y)
  svg_file(cv, "Stage 4: finish",
           paste("Six steps end every run. 1: the change is taken as a patch against the commit the",
                 "run started from. 2: the patch, the last message, the model's notes and the saved",
                 "trace are searched for credentials; one found ends the run as an error with stop",
                 "reason secret_in_output, and the patch, the last message and the report are",
                 "withheld. 3: verifiers named in verifier.extra are asked; their opinion decides",
                 "nothing. 4: patch.diff and trace.json are written. 5: if you asked for it and the",
                 "run passed, deliver = \"branch\" makes a new branch in your repository, or",
                 "safety.apply_patch changes your working tree; nothing is pushed. 6: result.json",
                 "and report.html are written, and ag_result() reads the folder back."))
}

# 13. agent-resume.svg
draw_agent_resume <- function() {
  final <- setdiff(loop_states, c("stopped", "error"))
  cv <- canvas("agent-resume", 520)
  heading(cv, "Stopping and resuming",
          "The run saves itself after every step, so it can go on from the last one.")
  w <- 150
  xs <- 24 + (0:2) * (w + 24)
  for (i in 1:3) {
    box(cv, xs[i], 84, w, 44, list(ln(paste("step", i), 14, bold = TRUE)), "agent")
    if (i < 3L) arrow(cv, c(xs[i] + w, 106, xs[i + 1], 106), "agent")
    arrow(cv, c(xs[i] + w / 2, 128, xs[i] + w / 2, 156), "agent")
  }
  box(cv, 24, 156, 498, 58, stage("checkpoint.rds, replaced each time",
      "the conversation, the counters, the patch so far, the spend"), "neutral")
  arrow(cv, c(522, 106, 584, 106), "accent")
  box(cv, 584, 84, 292, 130, ends_as("the run stops", "you ask it to, with", sprintf("%s();", fn("hr_request_stop", "core")),
                                    "the provider or the sandbox fails;", "or the process is killed"), "accent")
  arrow(cv, c(730, 214, 730, 240), "core")
  box(cv, 24, 240, 852, 150, c(
    list(ln(sprintf("%s(run_dir, client)", fn("ag_resume", "agent")), 14, bold = TRUE, cls = "step")),
    lapply(c("1. check that the configuration is the one the run started with",
             "2. make a new sandbox from the commit the run recorded, wherever the branch is now",
             "3. put the saved patch, the model's notes and the long outputs back in it",
             "4. give the governor what is left of the caps, not a fresh set",
             "5. go on with the saved conversation, on a trace of its own (trace-resume-1.json)"),
           ln, size = 13)), "core", align = "start")
  box(cv, 24, 410, 416, 90, c(list(ln("can resume", 14, bold = TRUE, color = pal$doc$ink)),
      lapply(c("stopped, error, or killed while running"), ln, size = 13, cls = "resumable")), "doc")
  box(cv, 460, 410, 416, 90, c(list(ln("final", 14, bold = TRUE, color = pal$accent$ink)),
      name_lines(final, 416, cls = "final"),
      lapply(c("error with the reason", paste(ns$.ag_final_errors, collapse = " or ")), ln, size = 13)),
      "accent")
  check_height(cv, 500)
  svg_file(cv, "Stopping and resuming",
           paste0("After every step the run replaces checkpoint.rds: the conversation, the counters, ",
                  "the patch so far and the spend. When the run stops, because hr_request_stop() ",
                  "asked it to, the provider or the sandbox failed, or the process was killed, ",
                  "ag_resume() checks that the configuration is the same, makes a new sandbox from the ",
                  "recorded commit, puts the saved patch, notes and long outputs back, gives the ",
                  "governor what is left of the caps, and goes on with the saved conversation on a ",
                  "trace of its own. Runs that ended stopped or error, or were killed, can resume. ",
                  "Final: ", paste(final, collapse = ", "), ", and an error with the reason ",
                  paste(ns$.ag_final_errors, collapse = " or "), "."))
}

written <- c(
  write_svg(draw_layers(), "layers.svg"),
  write_svg(draw_document_run(), "document-run.svg"),
  write_svg(draw_composition(), "composition.svg"),
  write_svg(draw_registry(), "registry.svg"),
  write_svg(draw_request(), "request.svg"),
  write_svg(draw_agent_loop(), "agent-loop.svg"),
  write_svg(draw_agent_run(), "agent-run.svg"),
  write_svg(draw_agent_prepare(), "agent-prepare.svg"),
  write_svg(draw_agent_tool_call(), "agent-tool-call.svg"),
  write_svg(draw_agent_context(), "agent-context.svg"),
  write_svg(draw_agent_gate(), "agent-gate.svg"),
  write_svg(draw_agent_finish(), "agent-finish.svg"),
  write_svg(draw_agent_resume(), "agent-resume.svg"))
ns$hr_options(old_opts)
cat(paste0("Wrote ", written, "\n"), sep = "")
