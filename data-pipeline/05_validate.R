# 05. Build the student tables from master/<snapshot>/ and validate them. Nothing is released if a check fails.
# On success: release/<snapshot>/ holds the .rds files, variables.csv, stats.csv and spotcheck.csv,
# and both master/<snapshot>/ and release/<snapshot>/ get a VALID marker.
# EEFIRMS_ARCHIVE_ONLY=true (backfill steps): run only the archive checks and mark the master valid.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))
source(file.path(PIPE, "lib", "build.R"))

md <- dir_master(); if (!file.exists(file.path(md, "snapshots.csv"))) fail("no archive for %s", SNAP)
problems <- character()
check <- function(ok, ...) if (!isTRUE(ok)) problems <<- c(problems, sprintf(...))

opt <- function(n) if (file.exists(f <- file.path(md, paste0(n, ".parquet")))) read_pq(f)
MF <- opt("master_firms"); MR <- opt("master_reports")
check(!is.null(MF), "master_firms missing")
check(!anyDuplicated(MF$reg_code), "master_firms: duplicate reg_code")
check(!anyDuplicated(MR$report_id), "master_reports: duplicate report_id")
check(all(grepl("^\\d{8}$", MF$reg_code)), "master_firms: reg_code not 8 digits")
rm(MF, MR); invisible(gc())
if (identical(Sys.getenv("EEFIRMS_ARCHIVE_ONLY"), "true")) {
  if (length(problems)) fail("%s", paste(problems, collapse = "; "))
  invisible(file.create(file.path(md, "VALID"))); say("archive %s valid", SNAP); quit(save = "no")
}

say("building student tables")
tb <- build_tables(md)
P <- tb$panel; F <- tb$firms; Tq <- tb$taxes
vars <- fread(file.path(PIPE, "variables.csv"))

# ---- structure and keys ----
LONG <- c("exports", "activities", "owners", "events", "pledges")
for (t in c("panel", "firms", "taxes", LONG)) { x <- tb[[t]]; if (!is.null(x)) check(identical(names(x), vars[table == t, name]), "%s: columns differ from variables.csv", t) }
check(!anyDuplicated(P, by = c("reg_code", "year")), "panel: duplicate (reg_code, year)")
check(!anyDuplicated(F$reg_code), "firms: duplicate reg_code")
if (!is.null(Tq)) check(!anyDuplicated(Tq, by = c("reg_code", "year", "quarter")), "taxes: duplicate (reg_code, year, quarter)")
if (!is.null(tb$exports)) check(!anyDuplicated(tb$exports, by = c("reg_code", "year", "country")), "exports: duplicate (reg_code, year, country)")
if (!is.null(tb$activities)) check(!anyDuplicated(tb$activities, by = c("reg_code", "year", "emtak_code", "emtak_version")), "activities: duplicate keys")
if (!is.null(tb$pledges)) check(tb$pledges[pledgee_type %in% "natural person", all(is.na(pledgee_name) & is.na(pledgee_code))], "pledges: a natural person is named")
for (t in LONG) if (!is.null(tb[[t]])) check(all(grepl("^\\d{8}$", tb[[t]]$reg_code)), "%s: reg_code not 8 digits", t)
for (t in c("exports", "activities")) if (!is.null(tb[[t]])) check(all(tb[[t]][, paste(reg_code, year)] %chin% P[, paste(reg_code, year)]), "%s: rows without a panel row", t)
check(all(P$reg_code %in% F$reg_code), "panel: firms missing from firms table")

# ---- plausibility ----
yr <- as.integer(substr(SNAP, 1, 4))
check(all(P$assets >= 0, na.rm = TRUE), "panel: negative assets")
check(all(P$employees >= 0, na.rm = TRUE), "panel: negative employees")
check(all(P$year >= FIRST_YEAR & P$year <= yr + 1L), "panel: years outside %d-%d", FIRST_YEAR, yr + 1L)
check(all(P$sector %in% c(LETTERS[1:21], NA)), "panel: invalid sector letters: %s", paste(head(unique(setdiff(P$sector, c(LETTERS[1:21], NA)))), collapse = " "))
check(P[business == TRUE, mean(!is.na(sector))] > 0.9, "panel: sector missing for %.0f %% of business rows", 100 * P[business == TRUE, mean(is.na(sector))])
if (!is.null(Tq)) {
  check(all(Tq$quarter %in% 1:4), "taxes: invalid quarter")
  check(all(Tq$year >= 2017L & Tq$year <= yr), "taxes: years outside range")
  check(all(Tq$tax_employees >= 0, na.rm = TRUE), "taxes: negative employees")
}
for (j in c("export_eu_share", "export_non_eu_share")) check(all(P[[j]] >= 0 & P[[j]] <= 1, na.rm = TRUE), "panel: %s outside 0-1", j)
check(P[, all(export_eu_share + export_non_eu_share <= export_share + 1e-6, na.rm = TRUE)], "panel: EU + non-EU export shares exceed export_share")
for (j in c("owner_entity_share", "owner_foreign_share", "owner_public_share", "largest_owner_share"))
  check(all(F[[j]] >= 0 & F[[j]] <= 100, na.rm = TRUE), "firms: %s outside 0-100", j)

# ---- statistics, compared with the previous release ----
stats <- rbind(
  P[, .(table = "panel", rows = .N), by = .(year)],
  data.table(table = "firms", year = NA_integer_, rows = nrow(F)),
  if (!is.null(Tq)) Tq[, .(table = "taxes", rows = .N), by = .(year)],
  rbindlist(lapply(c("exports", "activities"), function(t) if (!is.null(tb[[t]])) tb[[t]][, .(table = t, rows = .N), by = .(year)])),
  rbindlist(lapply(c("owners", "events", "pledges"), function(t) if (!is.null(tb[[t]])) data.table(table = t, year = NA_integer_, rows = nrow(tb[[t]])))),
  fill = TRUE)
nas <- data.table(table = "panel", column = names(P), na_share = vapply(P, function(v) mean(is.na(v)), 0))
prev <- latest_dir("release")
if (!is.na(prev)) {
  ps <- fread(file.path(dir_release(prev), "stats.csv"))
  cmp <- merge(stats, ps[!is.na(rows)], by = c("table", "year"), suffixes = c("", ".prev"))
  bad <- cmp[rows < (1 - MAX_SHRINK) * rows.prev]
  check(!nrow(bad), "rows shrank by more than %d %% vs %s: %s", 100 * MAX_SHRINK, prev,
        paste(sprintf("%s %s %d -> %d", bad$table, bad$year, bad$rows.prev, bad$rows), collapse = "; "))
  pn <- ps[!is.na(na_share)]
  cn <- merge(nas, pn[, .(table, column, na_prev = na_share)], by = c("table", "column"))
  bad <- cn[na_share > na_prev + MAX_NA_RISE]
  check(!nrow(bad), "NA share rose by more than %d points vs %s: %s", 100 * MAX_NA_RISE, prev,
        paste(sprintf("%s %.2f -> %.2f", bad$column, bad$na_prev, bad$na_share), collapse = "; "))
}

# ---- spot-check firms: unchanged unless a new report arrived ----
key <- c("revenue", "assets", "equity", "net_profit", "employees")
spot <- merge(tb$spot_ids, P[reg_code %in% SPOT_FIRMS, c("reg_code", "year", "name", key), with = FALSE], by = c("reg_code", "year"))
check(all(SPOT_FIRMS %in% spot$reg_code), "spot firms missing from panel: %s", paste(setdiff(SPOT_FIRMS, spot$reg_code), collapse = " "))
if (!is.na(prev) && file.exists(f <- file.path(dir_release(prev), "spotcheck.csv"))) {
  old <- fread(f, colClasses = list(character = c("reg_code", "report_id")), integer64 = "double")
  m <- merge(spot, old, by = c("reg_code", "year", "report_id"), suffixes = c("", ".old"))
  diff <- m[Reduce(`|`, lapply(key, function(k) !mapply(identical, round(get(k), 2), round(get(paste0(k, ".old")), 2))))]
  check(!nrow(diff), "spot firms changed without a new report: %s", paste(unique(diff$reg_code), collapse = " "))
  check(nrow(m) >= nrow(old[year < max(year)]) * 0.5, "spot firms: most earlier reports were replaced")
}

if (length(problems)) fail("validation of %s:\n  - %s", SNAP, paste(problems, collapse = "\n  - "))

# ---- write the release candidate (to a temp folder, renamed only when complete) ----
out <- dir_release(); tmp <- paste0(out, ".tmp")
unlink(c(out, tmp), recursive = TRUE); dir.create(tmp, recursive = TRUE)
# Plain data.frames (the package does not use data.table). Text columns with few distinct values are
# stored as factors and gzip is used: reading is 2-3x faster than xz on student laptops. The package
# turns factors back into character columns.
save_df <- function(x, f) {
  x <- as.data.frame(x)
  for (j in names(x)) if (is.character(x[[j]]) && !j %in% c("reg_code", "name", "report_id") &&
                          length(unique(x[[j]])) < 0.5 * nrow(x)) x[[j]] <- factor(x[[j]])
  saveRDS(x, f, compress = TRUE)
}
for (y in sort(unique(P$year))) save_df(P[year == y], file.path(tmp, sprintf("panel_%d.rds", y)))
save_df(F, file.path(tmp, "firms.rds"))
if (!is.null(Tq)) for (y in sort(unique(Tq$year))) save_df(Tq[year == y], file.path(tmp, sprintf("taxes_%d.rds", y)))
for (t in c("exports", "activities")) if (!is.null(tb[[t]])) for (y in sort(unique(tb[[t]]$year))) save_df(tb[[t]][year == y], file.path(tmp, sprintf("%s_%d.rds", t, y)))
for (t in c("owners", "events", "pledges")) if (!is.null(tb[[t]])) save_df(tb[[t]], file.path(tmp, paste0(t, ".rds")))
fwrite(vars, file.path(tmp, "variables.csv"))
fwrite(rbind(stats, nas, fill = TRUE), file.path(tmp, "stats.csv"))
fwrite(spot, file.path(tmp, "spotcheck.csv"))
file.rename(tmp, out)
invisible(file.create(file.path(c(out, md), "VALID")))
say("release %s valid: panel %d rows (%d-%d), firms %d, taxes %d", SNAP, nrow(P), min(P$year), max(P$year), nrow(F), if (is.null(Tq)) 0L else nrow(Tq))
