# Run the whole monthly pipeline for one snapshot: 01 -> 06. Stops at the first failure.
# Usage: Rscript data-pipeline/run.R [YYYY-MM-DD]   (default: today)
# Env: EEFIRMS_WORK (work folder), EEFIRMS_PUBLISH=true (CI: publish to GitHub).
a <- commandArgs(TRUE)
if (length(a)) Sys.setenv(EEFIRMS_SNAPSHOT = a[1]) else if (!nzchar(Sys.getenv("EEFIRMS_SNAPSHOT"))) Sys.setenv(EEFIRMS_SNAPSHOT = format(Sys.Date()))
here <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
rscript <- file.path(R.home("bin"), "Rscript")
for (s in c("01_discover_links.R", "02_download.R", "03_clean.R", "03b_register.R", "04_archive_merge.R", "05_validate.R", "06_build_and_publish.R")) {
  cat("\n=====", s, Sys.getenv("EEFIRMS_SNAPSHOT"), "\n")
  if (system2(rscript, file.path(here, s)) != 0) { cat("Pipeline stopped at", s, "- nothing new was published.\n"); quit(status = 1, save = "no") }
}
