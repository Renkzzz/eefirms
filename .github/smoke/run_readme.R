# Run every ```r code block of README.md exactly as written, in order, like a student would in
# RStudio. Only two things differ from RStudio, and both are set here, outside the README code:
# a CRAN mirror is chosen (RStudio sets one) and View() is a no-op (no screen on CI).
# Prints the time of each block and fails if any block fails.
options(repos = c(CRAN = "https://cloud.r-project.org"), width = 120)
View <- function(x, title) invisible(x)
readme <- normalizePath(commandArgs(TRUE)[1])
lines <- readLines(readme, encoding = "UTF-8")
starts <- grep("^```r\\s*$", lines)
ends <- grep("^```\\s*$", lines)
setwd(tempdir())
failed <- character()
for (i in seq_along(starts)) {
  s <- starts[i]; e <- min(ends[ends > s])
  code <- lines[(s + 1):(e - 1)]
  cat(sprintf("\n===== README block %d (lines %d-%d)\n", i, s + 1, e - 1)); cat(code, sep = "\n")
  t0 <- Sys.time()
  ok <- tryCatch({ eval(parse(text = code), envir = globalenv()); TRUE },
                 error = function(err) { cat("ERROR:", conditionMessage(err), "\n"); FALSE })
  cat(sprintf("----- block %d: %s, %.1f s\n", i, if (ok) "ok" else "FAILED", as.numeric(Sys.time() - t0, units = "secs")))
  if (!ok) failed <- c(failed, sprintf("block %d (README lines %d-%d)", i, s + 1, e - 1))
}
if (length(failed)) { cat("\nFailed:", paste(failed, collapse = ", "), "\n"); quit(status = 1, save = "no") }
cat("\nAll", length(starts), "README code blocks ran without errors.\n")
