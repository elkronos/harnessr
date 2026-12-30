# core-ui-report-timeline.R: the timeline of hr_trace_html(timeline = TRUE).
#
# One static inline SVG per trace: the steps of the run from left to right,
# a row of bars for the requests (taller for more tokens), a row of marks
# for each type of typed event the run recorded, and the cost so far as a
# line. No script, no link and no remote resource: every mark carries its
# step in a <title>, and the tables below the timeline hold the same facts.

#' The typed events the timeline gives a row, with the row's label, the
#' colour of its marks and the field of the event shown beside its type.
#' @noRd
.hr_timeline_rows <- list(
  tool = list(label = "Tool calls", fill = "#4d7c0f", field = "name"),
  compaction = list(label = "Compaction", fill = "#b45309", field = NULL),
  guard = list(label = "Guards", fill = "#7e22ce", field = "guard"),
  setup = list(label = "Run setup", fill = "#6b7280", field = "key"),
  repair = list(label = "Repair rounds", fill = "#0f766e", field = "outcome"))

#' The timeline section of a trace's report, or NULL for a trace with no
#' request and none of the events above.
#' @noRd
report_timeline <- function(rp) {
  tr <- rp$trace
  steps <- tr$steps %||% list()
  n <- length(steps)
  if (!n) return(NULL)
  label <- vapply(steps, function(s) {
    if (is.list(s) && identical(s[["kind", exact = TRUE]], "local")) {
      as_chr1(s[["label", exact = TRUE]], "")
    } else {
      ""
    }
  }, character(1))
  df <- as.data.frame(tr)
  types <- names(.hr_timeline_rows)
  at <- lapply(stats::setNames(types, types), function(t) which(label == paste0("event.", t)))
  types <- types[lengths(at[types]) > 0L]
  if (!nrow(df) && !length(types)) return(NULL)

  # sprintf(), not formatC(): a coordinate keeps its decimal point whatever
  # the session's OutDec.
  num <- function(v) sprintf("%.1f", v)
  left <- 130; plot <- 850; width <- 1000
  x <- function(i) left + (i - 0.5) / n * plot
  w <- max(1, min(12, plot / n - 1))
  text <- function(xx, yy, s, anchor = "start") {
    sprintf("<text x=\"%s\" y=\"%s\" font-size=\"11\" fill=\"#1a1a1a\" text-anchor=\"%s\">%s</text>",
            num(xx), num(yy), anchor, esc(s))
  }
  mark <- function(i, y, h, fill, title) {
    sprintf("<rect x=\"%s\" y=\"%s\" width=\"%s\" height=\"%s\" fill=\"%s\"><title>%s</title></rect>",
            num(x(i) - w / 2), num(y), num(w), num(h), fill, esc(mask_secrets(report_url_text(title))$text))
  }
  out <- character(0)
  y <- 8
  # Requests: one bar each, taller for more tokens; a failed one in red.
  # A request is drawn at its place in the trace, as the events are, not at
  # the step number a file gives it.
  req_at <- which(vapply(steps, function(s) {
    !(is.list(s) && identical(s[["kind", exact = TRUE]], "local"))
  }, logical(1)))
  if (length(req_at) != nrow(df)) req_at <- pmin(n, seq_len(nrow(df)))
  if (nrow(df)) {
    tin <- ifelse(is.na(df$tokens_in), 0L, df$tokens_in)
    tout <- ifelse(is.na(df$tokens_out), 0L, df$tokens_out)
    tok <- tin + tout
    top <- max(tok, 1)
    h <- pmax(2, 40 * tok / top)
    # An unknown count has no height, and the title says it is unknown.
    said <- function(v) ifelse(is.na(v), "unknown", sprintf("%d", v))
    in_said <- said(df$tokens_in)
    out_said <- said(df$tokens_out)
    out <- c(out, text(4, y + 28, "Requests (tokens)"),
             vapply(seq_len(nrow(df)), function(r) {
               mark(req_at[r], y + 44 - h[r], h[r],
                    if (isFALSE(df$ok[r])) "#9b1c1c" else "#3b6ea5",
                    sprintf("step %d: request%s, %s tokens in, %s out", req_at[r],
                            if (isFALSE(df$ok[r])) " (failed)" else "", in_said[r], out_said[r]))
             }, character(1)))
    y <- y + 52
  }
  for (t in types) {
    row <- .hr_timeline_rows[[t]]
    out <- c(out, text(4, y + 12, row$label),
             vapply(at[[t]], function(i) {
               d <- steps[[i]]$detail
               what <- if (!is.null(row$field)) as_chr1(d[[row$field]], "") else ""
               status <- if (identical(t, "tool")) as_chr1(d[["status", exact = TRUE]], "") else ""
               bad <- nzchar(status) && !identical(status, "ok")
               mark(i, y + 2, 12, if (bad) "#9b1c1c" else row$fill,
                    paste0(sprintf("step %d: %s", i, t), if (nzchar(what)) paste0(" ", what),
                           if (nzchar(status)) paste0(", ", status)))
             }, character(1)))
    y <- y + 20
  }
  # The cost so far, where any request has a price. A request with no price
  # adds nothing to the line, and the label says how many there are.
  unpriced <- if (nrow(df)) sum(is.na(df$usd)) else 0L
  usd <- if (nrow(df)) ifelse(is.na(df$usd), 0, df$usd) else numeric(0)
  if (length(usd) && sum(usd) > 0) {
    cum <- cumsum(usd)
    # From nothing at the left edge, so one priced request still draws a line.
    xs <- c(left, x(req_at))
    yy <- y + 44 - 40 * c(0, cum) / max(cum)
    pts <- paste(sprintf("%s,%s", num(xs), num(yy)), collapse = " ")
    total <- if (max(cum) < 0.0001) "under 0.0001" else sprintf("%.4f", max(cum))
    out <- c(out, text(4, y + 28, "Cost so far"),
             sprintf("<polyline points=\"%s\" fill=\"none\" stroke=\"#1a1a1a\" stroke-width=\"1.5\"/>", pts),
             text(width - 4, y + 10,
                  paste0(total, " US dollars",
                         if (unpriced) sprintf(", and %d request(s) with no price, not counted",
                                               unpriced)), "end"))
    y <- y + 52
  }
  # The step axis.
  ticks <- unique(pmin(n, pmax(1L, as.integer(pretty(c(1, n), n = 10)))))
  out <- c(out,
           sprintf("<line x1=\"%s\" y1=\"%s\" x2=\"%s\" y2=\"%s\" stroke=\"#8a8a8a\"/>",
                   num(left), num(y + 2), num(left + plot), num(y + 2)),
           text(4, y + 16, "Step"),
           vapply(ticks, function(i) text(x(i), y + 16, as.character(i), "middle"), character(1)))
  height <- y + 24
  id <- sprintf("timeline-%s", if (is.null(rp$k)) "1" else as.character(rp$k))
  counts <- c(sprintf("%d request(s)", nrow(df)),
              vapply(types, function(t) {
                sprintf("%d %s event(s)", length(at[[t]]), t)
              }, character(1)))
  c(report_h(rp, "Timeline"),
    paste0("<p>The run's steps from left to right. Each bar in the first row is a request, ",
           "taller for more tokens; each mark below is a recorded event. Red marks a failed ",
           "request or a tool call that did not end ok. Hover over a mark for its step. The ",
           "tables below hold the same facts.</p>"),
    "<div class=\"scroll\">",
    sprintf("<svg viewBox=\"0 0 %d %s\" width=\"%d\" height=\"%s\" role=\"img\" aria-labelledby=\"%s-t %s-d\">",
            width, num(height), width, num(height), id, id),
    sprintf("<title id=\"%s-t\">%sTimeline of the run</title>", id, esc(rp$cap)),
    sprintf("<desc id=\"%s-d\">%s over %d steps.</desc>", id, esc(paste(counts, collapse = ", ")), n),
    out, "</svg>", "</div>")
}
