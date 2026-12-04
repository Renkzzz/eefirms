# Demonstrates that a broken source publishes nothing and the last good release stays current.
# Runs two broken "next month" snapshots on top of the existing work folder, then removes them.
#   A. basic data cut to 60 %  -> 04_archive_merge.R must fail (safety valve)
#   B. the newest key-indicator file arrives with every value empty -> 05_validate.R must fail
#      (NA share jump and spot firms changed without a new report)
#   C. the newest key-indicator file is missing -> harmless: the archive keeps last month's values
#      and the release passes (it is then removed again)
# Usage: Rscript data-pipeline/tests/test_failsafe.R
here <- dirname(dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1]))))
Sys.setenv(EEFIRMS_SNAPSHOT = "2099-01-01")   # placeholder; each case sets its own
source(file.path(here, "lib", "common.R"))
rscript <- file.path(R.home("bin"), "Rscript")
good <- latest_dir("release", before = "9999-12-31")
if (is.na(good)) stop("run the backfill first")
cat("last good release:", good, "\n")
step <- function(s, snap) { Sys.setenv(EEFIRMS_SNAPSHOT = snap); system2(rscript, file.path(here, s)) }
results <- list()

prepare <- function(snap) {
  to <- dir_raw(snap); unlink(to, recursive = TRUE); dir.create(to, recursive = TRUE)
  f <- list.files(dir_raw(good), full.names = TRUE)
  file.copy(f[!grepl("^(links|files)\\.csv$", basename(f))], to)
  to
}
cleanup <- function(snap) for (k in c("raw", "clean", "master", "release")) unlink(file.path(WORK, k, c(snap, paste0(snap, ".tmp"))), recursive = TRUE)

# ---- A: basic data truncated ----
a <- "2099-02-01"; r <- prepare(a)
z <- list.files(r, "lihtandmed\\.csv\\.zip$", full.names = TRUE)
x <- read_src(z, sep = ";"); unlink(z)
fwrite(x[seq_len(round(0.6 * .N))], file.path(r, "lihtandmed.csv"), sep = ";")
ok3 <- step("03_clean.R", a) == 0; ok4 <- step("04_archive_merge.R", a) == 0
results$A <- c(clean_ran = ok3, archive_failed = !ok4)

# ---- B: newest key-indicator file with all values empty ----
b <- "2099-03-01"; r <- prepare(b)
z <- tail(sort(list.files(r, "^4\\.\\d{4}_aruannete_elemendid.*\\.zip$", full.names = TRUE)), 1)
x <- read_src(z, sep = ";"); unlink(z)
x[, vaartus := NA_character_]
fwrite(x, file.path(r, sub("\\.zip$", ".csv", basename(z))), sep = ";")
ok3 <- step("03_clean.R", b) == 0; ok4 <- step("04_archive_merge.R", b) == 0; ok5 <- step("05_validate.R", b) == 0
ok6 <- step("06_build_and_publish.R", b) == 0
results$B <- c(clean_ran = ok3, archive_ran = ok4, validate_failed = !ok5, publish_refused = !ok6)

# ---- nothing from the broken runs may be marked valid ----
Sys.setenv(EEFIRMS_SNAPSHOT = "9999-12-31")
results$after <- c(no_valid_master = !any(file.exists(file.path(WORK, "master", c(a, b), "VALID"))),
                   no_release = !any(dir.exists(file.path(WORK, "release", c(a, b)))),
                   good_release_still_latest = identical(latest_dir("release", before = "9999-12-31"), good))
cleanup(a); cleanup(b)

# ---- C: newest key-indicator file missing (the archive bridges the gap) ----
cc <- "2099-04-01"; r <- prepare(cc)
unlink(tail(sort(list.files(r, "^4\\.\\d{4}_aruannete_elemendid", full.names = TRUE)), 1))
Sys.setenv(EEFIRMS_PARTIAL = "false")
okc <- all(vapply(c("03_clean.R", "04_archive_merge.R", "05_validate.R"), function(s) step(s, cc) == 0, TRUE))
results$C <- c(release_passes_with_last_month_values = okc)
cleanup(cc)
print(results)
if (!all(unlist(results))) quit(status = 1, save = "no")
cat("\nOK: broken sources published nothing; students keep", good, "\n")
