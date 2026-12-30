# probe-window.R: measure how much of its window a model recalls from.
#
#   Rscript dev/probe-window.R --yes <model> <max_usd>
#
# Spends real money, at most <max_usd> US dollars (5 at most here). Runs
# hr_probe_window() at 8k, 16k, 32k, 64k and 128k tokens with the fact at
# 10%, 50% and 90% depth, and stops at the first length that falls short.
# The result is printed and saved to dev/experiments/runs/probe-<model>.rds
# (git-ignored); record the effective window in a models file to keep it.

args <- commandArgs(trailingOnly = TRUE)
if (length(args) < 3L || !identical(args[1], "--yes")) {
  stop("Run with --yes <model> <max_usd>.", call. = FALSE)
}
pkgload::load_all(".", quiet = TRUE)
model <- args[2]
max_usd <- as.numeric(args[3])
if (!is.finite(max_usd) || max_usd <= 0 || max_usd > 5) {
  stop("max_usd must be above 0 and at most 5.", call. = FALSE)
}
prices <- list("claude-sonnet-5-5" = list(context_window = 1e6, input_usd = 2, output_usd = 10,
                                          cached_input_usd = 0.10, cache_write_usd = 2.50))
p <- prices[[model]]
if (is.null(p)) stop("No price is recorded here for ", model, "; add it to `prices`.", call. = FALSE)
do.call(hr_register_model, c(list(id = model, max_output = 8192L), p))
hr_options(list(allow_unpriced = FALSE))
ws <- Sys.getenv("ANTHROPIC_WORKSPACE_ID")
# Every probe prompt is new, so a cache would only add the write premium.
client <- hr_client(model = model, api = "messages", api_key = Sys.getenv("ANTHROPIC_API_KEY"),
                    prompt_cache = "none",
                    headers = if (nzchar(ws)) c("anthropic-workspace-id" = ws))
# Made before the first request, so that a paid result has a place to go.
dir.create("dev/experiments/runs", recursive = TRUE, showWarnings = FALSE)
if (file.access("dev/experiments/runs", 2L) != 0L) {
  stop("The folder dev/experiments/runs cannot be made or written to.", call. = FALSE)
}
pr <- hr_probe_window(client, model, max_usd = max_usd)
print(pr)
print(pr$results)
saveRDS(pr, file.path("dev/experiments/runs", paste0("probe-", model, ".rds")))
