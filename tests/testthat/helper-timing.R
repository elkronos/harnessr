# A single call can be as short as one tick of the Windows elapsed clock.
# Time repeated calls together until the measurement spans several ticks.
# The median reduces the effect of a pause on a shared runner.
scaling_time <- function(fn, reps = 3L) {
  batch <- 1L
  measure <- function() {
    system.time(for (i in seq_len(batch)) fn())[["elapsed"]]
  }
  repeat {
    first <- measure()
    if (first >= 0.1 || batch >= 64L) break
    batch <- batch * 2L
  }
  samples <- c(first, vapply(seq_len(max(3L, reps) - 1L), function(i) measure(), numeric(1)))
  stats::median(samples) / batch
}
