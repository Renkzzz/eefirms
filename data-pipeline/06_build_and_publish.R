# 06. Write manifest.csv for a validated release and, when EEFIRMS_PUBLISH=true (CI only), publish it:
#   - GitHub Release "data-<snapshot>" with the .rds files, variables.csv, manifest.csv and master_*.parquet
#   - GitHub Release "raw-<snapshot>" with the raw source files (kept monthly for 12 months, then quarterly)
#   - manifest.csv and versions.csv committed to branch `data`
# Refuses to run unless 05_validate.R marked the release VALID.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

rel <- dir_release(); md <- dir_master()
if (!file.exists(file.path(rel, "VALID"))) fail("release %s is not validated; nothing is published", SNAP)
snaps <- fread(file.path(md, "snapshots.csv"), colClasses = list(character = "snapshot"))
archive_start <- min(snaps[kind == "basic", snapshot])
tag <- paste0("data-", SNAP)
url_of <- function(f) sprintf("https://github.com/%s/releases/download/%s/%s", GITHUB_REPO, tag, f)

files <- list.files(rel, "\\.(rds|csv)$")
files <- setdiff(files, c("manifest.csv", "stats.csv", "spotcheck.csv"))
rows <- vapply(files, function(f) if (grepl("\\.rds$", f)) nrow(readRDS(file.path(rel, f))) else nrow(fread(file.path(rel, f))), 0L)
man <- data.table(table = sub("(_\\d{4})?\\.(rds|csv)$", "", files),
                  year = suppressWarnings(as.integer(sub("^.*_(\\d{4})\\.rds$", "\\1", files))),
                  file = files, url = url_of(files), md5 = unname(tools::md5sum(file.path(rel, files))),
                  size = file.size(file.path(rel, files)), rows = unname(rows),
                  data_version = SNAP, archive_start = archive_start)
man[!grepl("_\\d{4}\\.rds$", file), year := NA_integer_]
fwrite(man, file.path(rel, "manifest.csv"))
say("manifest: %d files, %.0f MB, archive_start %s", nrow(man), sum(man$size) / 1e6, archive_start)

if (!identical(Sys.getenv("EEFIRMS_PUBLISH"), "true")) { say("EEFIRMS_PUBLISH is not true: built only, nothing published"); quit(save = "no") }

gh <- function(...) { a <- c(...); say("gh %s", paste(a[1:2], collapse = " ")); if (system2("gh", c(a, "-R", GITHUB_REPO)) != 0) fail("gh %s failed", paste(a[1:2], collapse = " ")) }
notes <- file.path(tempdir(), "notes.md")
writeLines(c(sprintf("Data version %s. Archive start %s.", SNAP, archive_start), "",
             "Sources: Estonian e-Business Register open data, Centre of Registers and Information Systems (RIK), licence CC BY 4.0;",
             "Estonian Tax and Customs Board (EMTA) open data. eefirms is not affiliated with RIK or EMTA."), notes)
# stats.csv and spotcheck.csv are not student files, but the next run (00_restore.R) compares with them
assets <- c(file.path(rel, c(files, "manifest.csv", "stats.csv", "spotcheck.csv")),
            list.files(md, "^master_.*\\.parquet$", full.names = TRUE), file.path(md, "snapshots.csv"))
gh("release", "create", tag, "--title", tag, "--notes-file", notes, "--latest=false", assets)
# raw source files, without sole proprietors (FIE): no person-level data is published
source(file.path(PIPE, "lib", "strip_fie.R"))
raw <- list.files(dir_raw(), "\\.(zip|csv)$", full.names = TRUE)
raw <- raw[!grepl("\\.json(\\.zip)?$", raw)]   # register JSON files list natural persons: never republished
if (length(raw)) {
  s <- strip_fie(raw, file.path(tempdir(), "raw-public"))
  rnotes <- file.path(tempdir(), "raw-notes.md")
  writeLines(c(sprintf("Raw source files downloaded on %s (RIK e-Business Register open data, CC BY 4.0; EMTA open data).", SNAP), "",
               "Rows of sole proprietors (FIE) were removed, so no person-level data is published. Changed files are re-saved as .csv.gz:", "",
               sprintf("- %s: %d FIE rows removed", s[fie_rows_removed > 0, file], s[fie_rows_removed > 0, fie_rows_removed]),
               "", "All other files are unchanged. The register JSON files (general data, register cards, pledges, shareholders,",
               "persons on and off the register card) are not included: they list natural persons. Download them from RIK."), rnotes)
  gh("release", "create", paste0("raw-", SNAP), "--title", paste0("raw-", SNAP), "--notes-file", rnotes, "--latest=false", s$upload)
}

# raw releases: keep every month for 12 months, then only January, April, July and October
old <- system2("gh", c("release", "list", "--limit", "500", "--json", "tagName", "--jq", ".[].tagName", "-R", GITHUB_REPO), stdout = TRUE)
old <- grep("^raw-\\d{4}-\\d{2}-\\d{2}$", old, value = TRUE)
d <- as.IDate(sub("^raw-", "", old))
drop <- old[d < as.IDate(SNAP) - 365 & !(month(d) %in% c(1, 4, 7, 10))]
for (t in drop) gh("release", "delete", t, "--yes", "--cleanup-tag")

# branch `data`: manifest.csv (latest) and versions.csv (all releases)
wt <- file.path(tempdir(), "data-branch")
git <- function(...) if (system2("git", c("-C", wt, ...)) != 0) fail("git %s failed", list(...)[[1]])
if (system2("git", c("-C", PIPE, "worktree", "add", "--detach", wt, "HEAD")) != 0) fail("cannot create a worktree for branch data")
if (system2("git", c("-C", wt, "fetch", "origin", "data")) == 0) git("checkout", "-B", "data", "FETCH_HEAD") else {
  git("checkout", "--orphan", "data"); git("rm", "-rf", "--quiet", ".")   # first release: new branch with only these files
}
file.copy(file.path(rel, "manifest.csv"), file.path(wt, "manifest.csv"), overwrite = TRUE)
vf <- file.path(wt, "versions.csv")
v <- if (file.exists(vf)) fread(vf, colClasses = "character") else data.table(data_version = character(), archive_start = character())
fwrite(unique(rbind(v, data.table(data_version = SNAP, archive_start = archive_start)))[order(data_version)], vf)
git("add", "manifest.csv", "versions.csv")
git("commit", "-m", paste0("\"Data release ", SNAP, "\""))
git("push", "origin", "HEAD:refs/heads/data")
system2("git", c("-C", PIPE, "worktree", "remove", "--force", wt))
say("published %s", tag)
