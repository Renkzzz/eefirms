# 04. Merge one cleaned snapshot into the cumulative archive (append-only; never drop a record).
# Input:  master/<previous valid snapshot>/ and clean/<snapshot>/.
# Output: master/<snapshot>/ master_firms, master_reports, master_taxes, master_events (.parquet) and snapshots.csv.
# Safety valve: fails (and writes nothing usable) if too many firms vanish or a source shrinks by > 10 %.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

cl <- dir_clean(); if (!file.exists(file.path(cl, "meta.csv"))) fail("no cleaned data for %s", SNAP)
meta <- fread(file.path(cl, "meta.csv"), colClasses = list(character = "cutoff"))[, snapshot := SNAP]
prev <- latest_dir("master")
pm <- if (!is.na(prev)) dir_master(prev)
ld <- function(name) if (!is.null(pm) && file.exists(p <- file.path(pm, paste0(name, ".parquet")))) read_pq(p)
MF <- ld("master_firms"); MR <- ld("master_reports"); MT <- ld("master_taxes"); EV <- ld("master_events")
MA <- ld("master_activities"); MG <- ld("master_geo")
RGF <- ld("master_regfirms"); RGE <- ld("master_regevents"); RGO <- ld("master_owners"); RGP <- ld("master_pledges")
snaps <- if (!is.null(pm)) fread(file.path(pm, "snapshots.csv"), colClasses = list(character = c("snapshot", "cutoff")))
say("merging %s into %s", SNAP, if (is.na(prev)) "an empty archive" else prev)
today <- as.IDate(SNAP)
events <- list(EV)
ev <- function(codes, what) if (length(codes)) events[[length(events) + 1]] <<- data.table(date = today, reg_code = codes, event = what)
rd <- function(f) if (file.exists(p <- file.path(cl, f))) as.data.table(readRDS(p))

# ---- safety valve 1: no source may shrink by more than 10 % ------------------------
if (!is.null(snaps)) {
  last <- snaps[order(snapshot)][, .SD[.N], by = kind]
  cmp <- merge(meta[, .(kind, rows)], last[, .(kind, prev_rows = rows, prev_snap = snapshot)], by = "kind")
  bad <- cmp[rows < (1 - MAX_SHRINK) * prev_rows]
  if (nrow(bad)) fail("source shrank by more than %d %%: %s", 100 * MAX_SHRINK,
                      paste(sprintf("%s %d -> %d", bad$kind, bad$prev_rows, bad$rows), collapse = "; "))
}

# ---- firms (basic data) ----------------------------------------------------
B <- rd("firms.rds")
if (!is.null(B)) {
  attrs <- intersect(c("name", "form_full", "legal_form", "status_code", "founded", "county", "municipality", "ehak_code",
                      "vat_number", "register_url"), names(B))
  if (is.null(MF)) {
    MF <- B[, c("reg_code", attrs), with = FALSE][, `:=`(first_seen = today, last_seen = today, in_register = TRUE, deleted_date = as.IDate(NA))]
    ev(MF$reg_code, "first_seen_in_backfill")
  } else {
    gone <- MF[in_register == TRUE & !reg_code %in% B$reg_code, reg_code]
    back <- MF[in_register == FALSE & reg_code %in% B$reg_code, reg_code]
    prev_basic <- max(as.IDate(snaps[kind == "basic", snapshot]))
    limit <- max(DELETION_FLOOR, DELETION_FACTOR * DELETIONS_PER_DAY * as.numeric(today - prev_basic))
    say("firms: %d left the register, %d restored, %d new (limit %d)", length(gone), length(back), sum(!B$reg_code %in% MF$reg_code), limit)
    if (length(gone) > limit) fail("%d firms disappeared since %s (limit %d): broken source file?", length(gone), prev_basic, limit)
    MF[B, on = "reg_code", (attrs) := mget(paste0("i.", attrs))]
    MF[B, on = "reg_code", `:=`(last_seen = today, in_register = TRUE, deleted_date = as.IDate(NA))]
    MF[reg_code %in% gone, `:=`(in_register = FALSE, deleted_date = today, status_code = "D")]
    new <- B[!MF, on = "reg_code"][, `:=`(first_seen = today, last_seen = today, in_register = TRUE, deleted_date = as.IDate(NA))]
    MF <- rbind(MF, new[, names(MF), with = FALSE])
    ev(gone, "deleted"); ev(back, "restored")
  }
}

# ---- annual reports ----------------------------------------------------------
R <- rd("reports.rds")
if (!is.null(R)) {
  gcols <- setdiff(names(R), "report_id")
  if (is.null(MR)) {
    MR <- R[, `:=`(first_seen = today, last_seen = today)]
  } else {
    MR[R, on = "report_id", (gcols) := mget(paste0("i.", gcols))]
    MR[R, on = "report_id", last_seen := today]
    new <- R[!MR, on = "report_id"][, `:=`(first_seen = today, last_seen = today)]
    say("reports: %d new, %d updated, %d no longer published (kept)", nrow(new), nrow(R) - nrow(new), MR[last_seen < today, .N])
    MR <- rbind(MR, new, fill = TRUE)
  }
}
upd <- function(M, S, key, cols) {                 # update columns of existing reports only (no new rows)
  if (is.null(S) || is.null(M)) return(M)
  for (j in setdiff(cols, names(M))) M[, (j) := if (is.numeric(S[[j]])) NA_real_ else NA_character_]
  M[S, on = key, (cols) := mget(paste0("i.", cols))]
  M
}
MR <- upd(MR, rd("sectors.rds"), "join_id", c("emtak_code", "emtak_version"))
MR <- upd(MR, rd("exports.rds"), "report_id", "export_share")
for (f in list.files(cl, "^elements_\\d{4}\\.rds$")) { E <- rd(f); MR <- upd(MR, E, "join_id", setdiff(names(E), "join_id")) }

# ---- long annex tables: a report's rows are replaced when the report is published again --------------
replace_by <- function(M, S, id) if (is.null(S)) M else if (is.null(M)) S else rbind(M[!S, on = id], S, fill = TRUE)
MA <- replace_by(MA, rd("activities.rds"), "join_id")
MG <- replace_by(MG, rd("geo.rds"), "report_id")

# ---- register data (03b): keyed tables with first_seen / last_seen -----------------------------------
# A row that is no longer in the register keeps its last values (and last_seen shows when it went).
merge_keyed <- function(M, S, key, label) {
  if (is.null(S)) return(M)
  S <- unique(as.data.table(S), by = key)[, `:=`(first_seen = today, last_seen = today)]
  if (is.null(M)) { say("%s: %d rows (new archive)", label, nrow(S)); return(S) }
  vals <- setdiff(names(S), c(key, "first_seen", "last_seen"))
  for (j in setdiff(vals, names(M))) set(M, j = j, value = S[[j]][NA_integer_][seq_len(nrow(M))])
  if (length(vals)) M[S, on = key, (vals) := mget(paste0("i.", vals))]
  M[S, on = key, last_seen := today]
  new <- S[!M, on = key]
  say("%s: %d new, %d no longer in the register (kept)", label, nrow(new), M[last_seen < today, .N])
  rbind(M, new, fill = TRUE)
}
RGF <- merge_keyed(RGF, rd("reg_firms.rds"), "reg_code", "register firms")
RGE <- merge_keyed(RGE, rd("reg_events.rds"), c("reg_code", "date", "event", "detail", "kind", "entry_id"), "register events")
RGO <- merge_keyed(RGO, rd("reg_owners.rds"), c("reg_code", "owner_code", "owner_name", "role", "start_date"), "entity owners")
RGP <- merge_keyed(RGP, rd("reg_pledges.rds"), c("pledge_id", "pledgee_type", "pledgee_code", "pledgee_name"), "pledges")

# ---- taxes -------------------------------------------------------------------
Tx <- rd("taxes.rds")
if (!is.null(Tx)) {
  k <- c("reg_code", "year", "quarter"); v <- c("tax_total", "tax_labour", "tax_turnover", "tax_employees")
  a <- c("name", "taxpayer_type", "county", "activity_section", "data_date")
  if (is.null(MT)) {
    MT <- Tx[, c(k, a, v), with = FALSE][, `:=`(revised = FALSE, first_seen = today, last_seen = today)]
  } else {
    m <- merge(MT[, c(k, v), with = FALSE], Tx[, c(k, v), with = FALSE], by = k, suffixes = c(".o", ".n"))
    same <- Reduce(`&`, lapply(v, function(j) { o <- m[[paste0(j, ".o")]]; n <- m[[paste0(j, ".n")]]; (is.na(o) & is.na(n)) | (!is.na(o) & !is.na(n) & o == n) }))
    ch <- m[!same, ..k]
    MT[Tx, on = k, c(v, a) := mget(paste0("i.", c(v, a)))]
    MT[Tx, on = k, last_seen := today]
    MT[ch, on = k, revised := TRUE]
    new <- Tx[!MT, on = k][, `:=`(revised = FALSE, first_seen = today, last_seen = today)]
    say("taxes: %d new firm-quarters, %d revised, %d no longer published (kept)", nrow(new), nrow(ch), MT[last_seen < today, .N])
    MT <- rbind(MT, new[, names(MT), with = FALSE])
  }
}

# ---- write -------------------------------------------------------------------------
out <- dir_master(); dir.create(out, recursive = TRUE, showWarnings = FALSE); unlink(file.path(out, "VALID"))
EV <- rbindlist(events, fill = TRUE)
for (x in list(list(MF, "master_firms"), list(MR, "master_reports"), list(MT, "master_taxes"), list(EV, "master_events"),
               list(MA, "master_activities"), list(MG, "master_geo"), list(RGF, "master_regfirms"),
               list(RGE, "master_regevents"), list(RGO, "master_owners"), list(RGP, "master_pledges")))
  if (!is.null(x[[1]]) && nrow(x[[1]])) write_pq(x[[1]], file.path(out, paste0(x[[2]], ".parquet")))
fwrite(rbind(snaps, meta, fill = TRUE), file.path(out, "snapshots.csv"))
say("archive %s: %s firms, %s reports, %s tax rows", SNAP, format(nrow(MF)), format(nrow(MR)), format(if (is.null(MT)) 0 else nrow(MT)))
