# One-off: build the archive from Renee's older raw downloads, oldest first, then validate and
# build the first release from the newest snapshot. Paths are local to Renee's laptop (see SOURCES.md).
# Usage: Rscript data-pipeline/backfill.R
here <- dirname(normalizePath(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])))
H <- "C:/Users/renee.pesor"
work <- Sys.getenv("EEFIRMS_WORK", file.path(dirname(here), "_work", "pipeline"))
rik <- "^[1-4]\\..*\\.zip$"
snapshots <- list(   # date = when the basic data were downloaded; files = folder + pattern (+ renames)
  "2025-04-10" = list(list(dir = file.path(H, "Downloads/ettevotja_rekvisiidid__lihtandmed.csv"), pat = "lihtandmed\\.csv$")),
  "2025-09-15" = list(list(dir = file.path(H, "Documents/Äriregistri andmed/data/raw"), pat = paste0(rik, "|lihtandmed\\.csv\\.zip$"))),
  "2026-09-05" = list(list(dir = file.path(H, "eesti-macro-forecast/logs/ar_probe"), pat = paste0(rik, "|^lihtandmed\\.csv\\.zip$|^emta_(current|prior)_eng\\.csv$"))),
  "2026-11-14" = list(list(dir = file.path(H, "Desktop/Cowork OS/0. New Estonian RUS export article - institutional theory/raw_open_data_2026"), pat = paste0(rik, "|lihtandmed\\.csv\\.zip$"))),
  "2026-11-24" = list(list(dir = file.path(H, "Downloads/roosiorg_konkurendid/roosiorg_konkurendid/raw"), pat = paste0(rik, "|lihtandmed\\.csv\\.zip$"))),
  "2026-12-03" = list(list(dir = file.path(dirname(here), "_work/phase0/rik"), pat = paste0(rik, "|lihtandmed\\.csv\\.zip$")),
                      list(dir = file.path(dirname(here), "_work/phase0/emta"), pat = "^tasutud_maksud_.*\\.csv$")))
rscript <- file.path(R.home("bin"), "Rscript")
run <- function(s, env = character()) {
  old <- Sys.getenv(names(env), unset = NA); do.call(Sys.setenv, as.list(env))
  on.exit(for (k in names(env)) if (is.na(old[[k]])) Sys.unsetenv(k) else do.call(Sys.setenv, setNames(list(old[[k]]), k)))
  if (system2(rscript, file.path(here, s)) != 0) stop("backfill stopped at ", s, call. = FALSE)
}
last <- tail(names(snapshots), 1)
for (d in names(snapshots)) {
  raw <- file.path(work, "raw", d); dir.create(raw, recursive = TRUE, showWarnings = FALSE)
  for (src in snapshots[[d]]) {
    f <- list.files(src$dir, src$pat, full.names = TRUE)
    if (!length(f)) stop("no files in ", src$dir)
    to <- file.path(raw, basename(f))
    copy <- !file.exists(to) | file.size(to) != file.size(f)
    file.copy(f[copy], to[copy], overwrite = TRUE)
  }
  cat("\n##########", d, ":", length(list.files(raw)), "raw files\n")
  env <- c(EEFIRMS_SNAPSHOT = d, EEFIRMS_WORK = work, EEFIRMS_PARTIAL = if (d == last) "false" else "true")
  if (!file.exists(file.path(work, "clean", d, "meta.csv"))) run("03_clean.R", env)   # delete clean/<d> to redo
  run("04_archive_merge.R", env)
  run("05_validate.R", c(env, EEFIRMS_ARCHIVE_ONLY = if (d == last) "false" else "true"))
}
run("06_build_and_publish.R", c(EEFIRMS_SNAPSHOT = last, EEFIRMS_WORK = work))
