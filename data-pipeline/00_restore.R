# 00. CI only: restore the archive of the latest published release into the empty work folder,
# so 04 can merge the new snapshot into it and 05 can compare with it.
# Reads the latest manifest from branch `data`, then downloads from release "data-<version>":
#   master_*.parquet and snapshots.csv -> master/<version>/   (marked VALID)
#   stats.csv and spotcheck.csv        -> release/<version>/  (marked VALID)
# Does nothing when the work folder already holds that version (local runs).
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

man_url <- sprintf("https://raw.githubusercontent.com/%s/data/manifest.csv", GITHUB_REPO)
man <- tryCatch(fread(man_url, colClasses = "character"), error = function(e) fail("cannot read %s: %s", man_url, conditionMessage(e)))
v <- man$data_version[1]
if (!grepl("^\\d{4}-\\d{2}-\\d{2}$", v)) fail("manifest has no valid data_version")
if (v >= SNAP) fail("latest release %s is not older than this snapshot %s", v, SNAP)
md <- dir_master(v); rel <- dir_release(v)
if (file.exists(file.path(md, "VALID")) && file.exists(file.path(rel, "VALID"))) { say("archive %s already here", v); quit(save = "no") }

get_asset <- function(f, dir, optional = FALSE) {
  url <- sprintf("https://github.com/%s/releases/download/data-%s/%s", GITHUB_REPO, v, f)
  dest <- file.path(dir, f)
  for (k in 1:3) {
    ok <- tryCatch(download.file(url, dest, mode = "wb", quiet = TRUE) == 0, error = function(e) FALSE)
    if (ok && file.size(dest) > 0) return(invisible(dest))
    if (optional) { unlink(dest); say("not in this release (first run with this table): %s", f); return(invisible(NULL)) }
    say("retry %d: %s", k, f); Sys.sleep(10 * k)
  }
  fail("cannot download %s", url)
}
dir.create(md, recursive = TRUE, showWarnings = FALSE); dir.create(rel, recursive = TRUE, showWarnings = FALSE)
for (f in c(paste0("master_", c("firms", "reports", "taxes", "events"), ".parquet"), "snapshots.csv")) get_asset(f, md)
# register and annex tables (added in eefirms 1.1.0): required once the previous archive has them
ext <- "reg_firms" %in% fread(file.path(md, "snapshots.csv"))$kind
for (f in paste0("master_", c("activities", "geo", "regfirms", "regevents", "owners", "pledges"), ".parquet")) get_asset(f, md, optional = !ext)
for (f in c("stats.csv", "spotcheck.csv")) get_asset(f, rel)
invisible(file.create(file.path(c(md, rel), "VALID")))
say("restored archive %s (archive_start %s)", v, man$archive_start[1])
