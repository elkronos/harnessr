# run-dialogue-check.R: run hr_dialogue_check() against a real model.
#
# For your own machine, with your own API key. It sends real requests and
# costs money. Nothing it writes belongs in the repository: give it a folder
# outside the checkout, and it refuses one inside it.
#
# Install the package from this tree first, then run from anywhere:
#
#   Rscript dev/run-dialogue-check.R --model=claude-haiku-5-5 --out=~/harnessr-runs/dialogue
#
# The key is read the way hr_client() reads it, from the provider's
# environment variable (ANTHROPIC_API_KEY, OPENAI_API_KEY and so on). Options,
# each as --name=value:
#
#   --model           the model the conversation runs on (required)
#   --out             the folder to write the report to (required); a new
#                     folder named by the date and time is made inside it
#   --api             the provider, when hr_client() cannot tell it from the
#                     model id
#   --summary-model   the model that writes the summaries; the conversation's
#                     own model when not given
#   --summary-tags    "refetchable" (the default) or "refetchable,verbatim"
#                     to fold replies too, as Claude Code compacts a chat
#   --modes           a comma-separated subset of none, mask, summary,
#                     mask_then_summary and restart; all five by default
#   --facts           facts per dialogue, 2 to 10; 6 by default
#   --lures           facts with a lure; 2 by default
#   --dialogues       dialogues, each with its own places and values; 2 by
#                     default
#   --runs            runs of each arm on each item; 2 by default, a first
#                     pass; the real check needs 5 or more
#   --max-calls       the most requests the whole run may send; 3000 by
#                     default
#   --max-usd         the most the whole run may spend, for priced models;
#                     10 by default
#
# Each item replays the whole dialogue, so a run of one arm on one item
# sends facts + 2 requests, more under the summary arms. With the defaults,
# 5 arms x 14 items x 2 runs x 8 requests is about 1,100 requests. The
# real check, --runs=5, sends about 2,800 plus the summariser's, so raise
# --max-calls to 6000 with it. Start with --dialogues=1 --runs=1 to see
# the cost of one pass.
#
# It writes into <out>/<date-time>/:
#   summary.csv  hr_dialogue_summary(): recall, lure intrusion, correction
#                uptake, the rule, tokens and dollars per arm, and the
#                summaries made and failed
#   bench.csv    one row per run, without the traces
#   bench.rds    the hr_benchmark() result, traces included
#   items.csv    the planted items
#   settings.txt the options and the session

suppressPackageStartupMessages(library(harnessr))

args <- commandArgs(trailingOnly = TRUE)
known <- c("model", "out", "api", "summary-model", "summary-tags", "modes", "facts", "lures",
           "dialogues", "runs", "max-calls", "max-usd")
opt <- list()
for (a in args) {
  if (!grepl("^--[a-z-]+=", a)) stop(sprintf("Options look like --name=value, not '%s'.", a),
                                     call. = FALSE)
  name <- sub("^--([a-z-]+)=.*$", "\\1", a)
  # A cap whose name is mistyped must not leave the default in its place.
  if (!name %in% known) {
    stop(sprintf("There is no option --%s. The options are: %s.", name,
                 paste0("--", known, collapse = ", ")), call. = FALSE)
  }
  opt[[name]] <- sub("^--[a-z-]+=", "", a)
}
get_opt <- function(name, default = NULL) if (is.null(opt[[name]])) default else opt[[name]]
as_whole <- function(name, default) {
  v <- suppressWarnings(as.numeric(get_opt(name, default)))
  if (is.na(v) || v != round(v) || v < 0) stop(sprintf("--%s must be a whole number.", name),
                                              call. = FALSE)
  as.integer(v)
}
split_list <- function(x) trimws(strsplit(x, ",", fixed = TRUE)[[1]])

model <- get_opt("model")
out <- get_opt("out")
if (is.null(model) || is.null(out)) {
  stop("Give --model and --out. See the top of dev/run-dialogue-check.R.", call. = FALSE)
}
out <- normalizePath(path.expand(out), mustWork = FALSE)
# A folder inside a git checkout would put the run's output in the
# repository; refuse it.
near <- out
while (!dir.exists(near) && !identical(dirname(near), near)) near <- dirname(near)
root <- suppressWarnings(tryCatch(
  system2("git", c("-C", shQuote(near), "rev-parse", "--show-toplevel"),
          stdout = TRUE, stderr = FALSE),
  error = function(e) character(0)))
if (length(root) && nzchar(root[1]) && is.null(attr(root, "status"))) {
  stop(sprintf("--out is inside the git checkout %s. Choose a folder outside it.", root[1]),
       call. = FALSE)
}

client <- hr_client(model = model, api = get_opt("api"))
dots <- list()
if (!is.null(get_opt("summary-model"))) dots$summary_model <- get_opt("summary-model")
if (!is.null(get_opt("summary-tags"))) dots$summary_tags <- split_list(get_opt("summary-tags"))
modes <- if (is.null(get_opt("modes"))) c("none", "mask", "summary", "mask_then_summary",
                                          "restart") else split_list(get_opt("modes"))

chk <- do.call(hr_dialogue_check, c(list(
  n_facts = as_whole("facts", 6), n_lures = as_whole("lures", 2),
  n_dialogues = as_whole("dialogues", 2), modes = modes), dots))
print(chk)

governor <- hr_governor(max_calls = as_whole("max-calls", 3000),
                        max_cost_usd = as.numeric(get_opt("max-usd", 10)))
# Made before the first request, so that a paid result has a place to go.
dir <- file.path(out, format(Sys.time(), "%Y%m%d-%H%M%S"))
dir.create(dir, recursive = TRUE, showWarnings = FALSE)
if (!dir.exists(dir)) {
  stop(sprintf("The folder %s cannot be made. Choose another --out.", dir), call. = FALSE)
}
started <- Sys.time()
bench <- hr_benchmark(chk$arms, chk$reference, runs = as_whole("runs", 2), client = client,
                      scorer = chk$scorer, governor = governor)
took <- difftime(Sys.time(), started, units = "mins")

summary <- hr_dialogue_summary(chk, bench)
print(summary)

utils::write.csv(summary, file.path(dir, "summary.csv"), row.names = FALSE)
flat <- as.data.frame(bench)
flat <- flat[, vapply(flat, is.atomic, logical(1)), drop = FALSE]
utils::write.csv(flat, file.path(dir, "bench.csv"), row.names = FALSE)
saveRDS(bench, file.path(dir, "bench.rds"))
utils::write.csv(chk$items, file.path(dir, "items.csv"), row.names = FALSE)
writeLines(c(sprintf("model: %s", model),
             sprintf("options: %s", paste(args, collapse = " ")),
             sprintf("minutes: %.1f", as.numeric(took)),
             sprintf("harnessr: %s", utils::packageVersion("harnessr")),
             "", utils::capture.output(utils::sessionInfo())),
           file.path(dir, "settings.txt"))
cat(sprintf("Wrote %s\n", dir))
