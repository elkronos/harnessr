# core-ui-module-graph.R: a picture of the registered modules.
#
# One static SVG: a band for each kind of module, a box for each module in
# it. A module with a card says whether a configuration switches it on and
# which typed events it records; one without says so. The markup is text
# written here, with no script and no remote resource.

#' Draw the registered modules and which of them are on
#'
#' An SVG drawing of every registered module, kind by kind. Each module
#' with a card (see [hr_card()]) shows whether it is on and the typed events
#' it records: on under `config` when one is given, else on by its card's
#' default. A module whose card names no switch is marked "no switch", and
#' one with no card "no card". Modules that are on have a heavier outline
#' and say "on" in words, so the drawing reads without colour.
#'
#' A module is on when its card's switch is a setting of `config` that is
#' `TRUE`, names the module, or holds one of the card's `switch_values`.
#' `print()` of an [hr_config()] lists the same modules in its
#' "Modules on:" line.
#'
#' @param config `NULL` (the default) for each card's own default, or an
#'   [hr_config()].
#' @param path `NULL` (the default) to return the SVG, or a file to write
#'   it to.
#' @param kind `NULL` (the default) for every kind, or the kinds to draw,
#'   as [hr_modules()] names them.
#' @return The SVG as one string; with `path`, the path, invisibly.
#' @seealso [hr_modules()], [hr_module_card()], [hr_card()], [hr_config()],
#'   [hr_module_indicators()],
#'   `vignette("observe")`, section "What did each module change?"
#' @family modules
#' @export
#' @examples
#' svg <- hr_module_graph()
#' substr(svg, 1, 4)
#' # The modules a configuration switches on.
#' f <- hr_module_graph(hr_config("laptop", context.strategy = "none"),
#'                      path = tempfile(fileext = ".svg"), kind = "context_strategy")
#' any(grepl("none", readLines(f), fixed = TRUE))
#' unlink(f)
hr_module_graph <- function(config = NULL, path = NULL, kind = NULL) {
  if (!is.null(config)) config_check(config)
  if (!is.null(path) && (!is.character(path) || length(path) != 1L || is.na(path) || !nzchar(path))) {
    gr_abort("`path` must be a file name, or NULL.", class = "gr_bad_setting")
  }
  m <- hr_modules()
  if (!is.null(kind)) {
    if (!is.character(kind) || !length(kind) || anyNA(kind) || !all(kind %in% m$kind)) {
      gr_abort(sprintf("`kind` must be among the registered kinds: %s.",
                       paste(unique(m$kind), collapse = ", ")), class = "gr_bad_setting")
    }
    m <- m[m$kind %in% kind, , drop = FALSE]
  }
  state <- vapply(seq_len(nrow(m)), function(i) {
    card <- m$card[[i]]
    if (is.null(card)) return("no card")
    on <- if (is.null(config)) {
      if (is.na(card$switch)) NA else identical(card$default, "on")
    } else {
      card_is_on(card, m$name[i], config$values)
    }
    if (is.na(on)) "no switch" else if (on) "on" else "off"
  }, character(1))
  sub <- vapply(seq_len(nrow(m)), function(i) {
    card <- m$card[[i]]
    if (is.null(card)) return(state[i])
    paste0(state[i], if (length(card$events)) paste0(": ", paste(card$events, collapse = ", ")))
  }, character(1))

  num <- function(v) sub("[.]0$", "", sprintf("%.1f", v))
  left <- 170; width <- 1000; pad <- 8; box_h <- 36
  # Text a box can hold: no control characters, which XML forbids, and cut
  # to what fits the widest box.
  fit <- function(s, max_chars) {
    s <- gsub("[[:cntrl:]]", " ", s)
    ifelse(nchar(s) > max_chars, paste0(substr(s, 1, max_chars - 3L), "..."), s)
  }
  room <- width - pad - left - 18
  shown <- fit(m$name, floor(room / (6.8 * 1.08)))
  sub <- fit(sub, floor(room / 6.8))
  box_w <- pmax(60, 6.8 * pmax(nchar(shown) * 1.08, nchar(sub)) + 18)
  els <- character(0)
  y <- 62
  for (k in unique(m$kind)) {
    idx <- which(m$kind == k)
    top <- y
    x <- left
    rows <- character(0)
    for (i in idx) {
      if (x > left && x + box_w[i] > width - pad) {
        x <- left
        y <- y + box_h + pad
      }
      style <- switch(state[i],
        on = "fill=\"#e6f0fa\" stroke=\"#1f4e79\" stroke-width=\"2.5\"",
        off = "fill=\"#ffffff\" stroke=\"#6b6b6b\" stroke-width=\"1\" stroke-dasharray=\"4 3\"",
        `no switch` = "fill=\"#ffffff\" stroke=\"#6b6b6b\" stroke-width=\"1\"",
        "fill=\"#f2f2f2\" stroke=\"#c4c4c4\" stroke-width=\"1\"")
      rows <- c(rows,
        sprintf("<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%d\" rx=\"5\" %s/>",
                num(x), num(y), num(box_w[i]), box_h, style),
        sprintf("<text x=\"%s\" y=\"%s\" font-size=\"12\" font-weight=\"%s\" fill=\"#1a1a1a\">%s</text>",
                num(x + 8), num(y + 15), if (identical(state[i], "on")) "700" else "400",
                esc(shown[i])),
        sprintf("<text x=\"%s\" y=\"%s\" font-size=\"10.5\" fill=\"#4a4a4a\">%s</text>",
                num(x + 8), num(y + 29), esc(sub[i])))
      x <- x + box_w[i] + pad
    }
    els <- c(els,
      sprintf("<text x=\"8\" y=\"%s\" font-size=\"13\" font-weight=\"700\" fill=\"#1a1a1a\">%s</text>",
              num(top + 15), esc(fit(k, 22L))),
      sprintf("<text x=\"8\" y=\"%s\" font-size=\"10.5\" fill=\"#4a4a4a\">%d module(s), %d on</text>",
              num(top + 29), length(idx), sum(state[idx] == "on")),
      rows)
    y <- y + box_h + 18
  }
  height <- y
  what <- if (is.null(config)) {
    "each card's default"
  } else {
    sprintf("configuration %s (%s)", substr(hr_config_hash(config), 1, 12), config$profile)
  }
  n_on <- sum(state == "on")
  svg <- c(
    sprintf(paste0("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 %d %s\" width=\"%d\" ",
                   "height=\"%s\" role=\"img\" aria-labelledby=\"mg-t mg-d\" ",
                   "font-family=\"-apple-system,BlinkMacSystemFont,Segoe UI,Helvetica,Arial,sans-serif\">"),
            width, num(height), width, num(height)),
    "<title id=\"mg-t\">Registered modules and which are on</title>",
    sprintf("<desc id=\"mg-d\">%d modules of %d kinds; %d on under %s. On: %s.</desc>",
            nrow(m), length(unique(m$kind)), n_on, esc(what),
            esc(if (n_on) paste(sprintf("%s %s", m$kind[state == "on"], shown[state == "on"]),
                                collapse = ", ") else "none")),
    sprintf("<rect x=\"0\" y=\"0\" width=\"%d\" height=\"%s\" fill=\"#ffffff\"/>", width, num(height)),
    sprintf("<text x=\"8\" y=\"22\" font-size=\"15\" font-weight=\"700\" fill=\"#1a1a1a\">Modules, under %s</text>",
            esc(what)),
    paste0("<text x=\"8\" y=\"42\" font-size=\"11\" fill=\"#4a4a4a\">Heavy outline: on. Dashed: off. ",
           "Plain: carded, with no switch. Grey: no card. After the state, the typed events ",
           "the module records.</text>"),
    els, "</svg>")
  svg <- paste(svg, collapse = "\n")
  if (is.null(path)) return(svg)
  dir <- dirname(path)
  if (!dir.exists(dir)) dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  write_utf8_lines(svg, path)
  invisible(path)
}
