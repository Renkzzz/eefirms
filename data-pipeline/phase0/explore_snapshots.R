# Phase 0: compare old and new snapshots (survivorship, deletion rate, revisions) and describe EMTA.
# Usage: Rscript explore_snapshots.R <out log>
# Paths below are Renee's local backfill folders (see data-pipeline/SOURCES.md).
suppressMessages(library(data.table))
log <- commandArgs(TRUE)[1]
sink(log, split = TRUE); options(width = 200)
H <- "C:/Users/renee.pesor"
P0 <- file.path(H, "eefirms/_work/phase0")
tmp <- file.path(tempdir(), "snap"); dir.create(tmp, showWarnings = FALSE)

read_csv_any <- function(path, pattern = NULL, ...) {   # csv, zip, or folder with one csv
  if (dir.exists(path)) path <- list.files(path, "\\.csv$", full.names = TRUE)[1]
  if (grepl("\\.zip$", path)) { i <- unzip(path, list = TRUE); path <- unzip(path, i$Name[1], exdir = tmp) }
  fread(path, encoding = "UTF-8", na.strings = c("", "NA"), ...)
}

# ---------- A. annual reports: are old reports still present in the new file?
cat("\n===== A. general report data, 31.08.2025 vs 31.10.2026\n")
old <- read_csv_any(file.path(H, "Documents/Äriregistri andmed/data/raw/1.aruannete_yldandmed_kuni_31082025_1.zip"), sep = ";", colClasses = "character")
new <- read_csv_any(file.path(P0, "rik/1.aruannete_yldandmed_kuni_31102026_0.zip"), sep = ";", colClasses = "character")
fix_names <- function(x) {   # header drift between snapshots: "aruandeaast", "täidetud_aruuanne_report_id"
  setnames(x, grep("^aruandeaast", names(x)), "aruandeaasta")
  setnames(x, grep("aru+anne_report_id$", names(x)), "taidetud_aruanne_report_id")
  x
}
old <- fix_names(old); new <- fix_names(new)
cat("old rows", nrow(old), " new rows", nrow(new), "\n")
lost <- old[!report_id %in% new$report_id]
cat("reports in old but not in new:", nrow(lost), "\n")
print(lost[, .N, by = .(aruandeaasta, staatus)][order(aruandeaasta)])
lostfy <- fsetdiff(unique(old[, .(registrikood, aruandeaasta)]), unique(new[, .(registrikood, aruandeaasta)]))
cat("firm-years in old but not in new:", nrow(lostfy), "\n")
if (nrow(lost)) {
  ex <- head(lost$registrikood, 5); cat("example lost firms:", ex, "\n")
  print(new[registrikood %in% ex, .(registrikood, aruandeaasta, report_id, staatus)])
}
gone_firms <- setdiff(unique(old$registrikood), new$registrikood)
cat("firms in old reports but entirely absent in new reports:", length(gone_firms), "\n")
cat("old status of those:\n"); print(old[registrikood %in% gone_firms, .N, by = staatus])
cat("\nstatus change old->new for common firms (unique firm):\n")
s <- merge(unique(old[, .(registrikood, so = staatus)]), unique(new[, .(registrikood, sn = staatus)]), by = "registrikood")
print(dcast(s[, .N, by = .(so, sn)], so ~ sn, value.var = "N", fill = 0))
cat("\nreport_id changed for same firm-year:\n")
m <- merge(old[, .(registrikood, aruandeaasta, r_old = report_id, e_old = esitatud_kpv)],
           new[, .(registrikood, aruandeaasta, r_new = report_id, e_new = esitatud_kpv, t_new = taidetud_aruanne_report_id)],
           by = c("registrikood", "aruandeaasta"))
cat("matched firm-years", nrow(m), " with different report_id:", m[r_old != r_new, .N], "\n")
print(head(m[r_old != r_new], 8))
cat("taidetud_aruanne_report_id examples (new):\n")
print(head(new[!is.na(taidetud_aruanne_report_id), .(report_id, taidetud_aruanne_report_id, registrikood, aruandeaasta, esitatud_kpv, period_start, period_end, `auditi töövõtu liik`)], 8))
cat("does taidetud id appear as its own report row?", sum(new$taidetud_aruanne_report_id %in% new$report_id, na.rm = TRUE), "\n")
# period length and year definition
new[, `:=`(ps = as.IDate(period_start, "%d.%m.%Y"), pe = as.IDate(period_end, "%d.%m.%Y"))]
new[, months := round(as.numeric(pe - ps + 1) / 30.44)]
cat("\nmonths distribution:\n"); print(head(sort(table(new$months), decreasing = TRUE), 15))
cat("aruandeaasta == year(period_end):", new[, mean(as.integer(aruandeaasta) == year(pe), na.rm = TRUE)], "\n")
print(head(new[as.integer(aruandeaasta) != year(pe), .(registrikood, aruandeaasta, period_start, period_end)], 8))
cat("firms with a non-calendar FY (period_end not 31.12):", new[format(pe, "%m-%d") != "12-31", uniqueN(registrikood)], "\n")
cat("submission lag (days from period end), quantiles:\n"); print(quantile(as.numeric(as.IDate(new$esitatud_kpv, "%d.%m.%Y") - new$pe), c(.1, .5, .9, .99), na.rm = TRUE))
rm(old, m, s); invisible(gc())

# ---------- B. basic data snapshots -> monthly deletion rate
cat("\n===== B. basic data snapshots\n")
snaps <- list(
  "2025-04-10" = file.path(H, "Downloads/ettevotja_rekvisiidid__lihtandmed.csv"),
  "2025-09-15" = file.path(H, "Documents/Äriregistri andmed/data/raw/ettevotja_rekvisiidid__lihtandmed.csv.zip"),
  "2026-09-05" = file.path(H, "eesti-macro-forecast/logs/ar_probe/lihtandmed.csv.zip"),
  "2026-11-14" = file.path(H, "Desktop/Cowork OS/0. New Estonian RUS export article - institutional theory/raw_open_data_2026/ettevotja_rekvisiidid__lihtandmed.csv.zip"),
  "2026-11-24" = file.path(H, "Downloads/roosiorg_konkurendid/roosiorg_konkurendid/raw/ettevotja_rekvisiidid__lihtandmed.csv.zip"),
  "2026-12-03" = file.path(P0, "rik/ettevotja_rekvisiidid__lihtandmed.csv.zip"))
S <- lapply(names(snaps), function(d) {
  x <- read_csv_any(snaps[[d]], sep = ";", colClasses = "character", select = c("ariregistri_kood", "ettevotja_oiguslik_vorm", "ettevotja_staatus"))
  x[, snap := as.IDate(d)]; x
})
names(S) <- names(snaps)
print(rbindlist(lapply(S, function(x) data.table(snap = x$snap[1], rows = nrow(x), uniq = uniqueN(x$ariregistri_kood),
  FIE = sum(x$ettevotja_oiguslik_vorm == "Füüsilisest isikust ettevõtja"), L = sum(x$ettevotja_staatus == "L"), N = sum(x$ettevotja_staatus == "N")))))
cat("\nconsecutive snapshots: disappeared / new / reappeared-from-earlier, per 30 days\n")
seen <- S[[1]]$ariregistri_kood
for (i in 2:length(S)) {
  a <- S[[i - 1]]; b <- S[[i]]; days <- as.numeric(b$snap[1] - a$snap[1])
  gone <- setdiff(a$ariregistri_kood, b$ariregistri_kood); newc <- setdiff(b$ariregistri_kood, a$ariregistri_kood)
  back <- intersect(newc, seen)
  biz <- a[ariregistri_kood %in% gone & !ettevotja_oiguslik_vorm %in% "Füüsilisest isikust ettevõtja", .N]
  cat(sprintf("%s -> %s (%3.0f d): gone %6d (non-FIE %6d, %5.0f/30d) | new %6d | restored %4d | gone status: %s\n",
      a$snap[1], b$snap[1], days, length(gone), biz, biz / days * 30, length(newc), length(back),
      paste(capture.output(print(table(a[ariregistri_kood %in% gone, ettevotja_staatus]))), collapse = " ")))
  seen <- union(seen, b$ariregistri_kood)
}
cat("\nlegal forms (latest snapshot) incl. FIE:\n"); print(S[[length(S)]][, .N, by = ettevotja_oiguslik_vorm][order(-N)])
rm(S); invisible(gc())

# ---------- C. EMTA
cat("\n===== C. EMTA tax data\n")
cur <- fread(file.path(P0, "emta/tasutud_maksud_kaesolev_aasta.csv"), encoding = "UTF-8", colClasses = list(character = 1:7), na.strings = "")
prv <- fread(file.path(P0, "emta/tasutud_maksud_varasemad_aastad.csv"), encoding = "UTF-8", colClasses = list(character = 1:7), na.strings = "")
for (x in list(cur, prv)) {
  cat("\nrows", nrow(x), " Andmete seis:", unique(x$`Andmete seis`), " years:", paste(sort(unique(x$Aasta)), collapse = ","), "\n")
  print(x[, .N, by = Liik][order(-N)])
  cat("key (Registrikood, Aasta) unique:", !anyDuplicated(x[, .(Registrikood, Aasta)]), "\n")
  cat("code widths:"); print(table(nchar(x$Registrikood)))
  cat("codes starting with a letter:", sum(grepl("^[A-Za-z]", x$Registrikood)), " e.g.", head(x$Registrikood[grepl("^[A-Za-z]", x$Registrikood)], 3), "\n")
  num <- names(x)[8:23]
  cat("share blank per value column:\n"); print(round(sapply(x[, ..num], function(v) mean(is.na(v))), 3))
  cat("share zero:\n"); print(round(sapply(x[, ..num], function(v) mean(v == 0, na.rm = TRUE)), 3))
  cat("negative values anywhere:", sum(sapply(x[, ..num], function(v) sum(v < 0, na.rm = TRUE))), "\n")
}
cat("\nTegevusala values (top 25, current file):\n"); print(head(cur[, .N, by = Tegevusala][order(-N)], 25))
cat("Maakond examples:\n"); print(head(cur[, .N, by = Maakond][order(-N)], 8))
# FIE codes are personal ID codes (11 digits)?
cat("\nLiik x code width (current):\n"); print(dcast(cur[, .N, by = .(Liik, w = nchar(Registrikood))], Liik ~ w, value.var = "N", fill = 0))
# Revisions and disappearances vs the July 2026 English file
jul <- fread(file.path(H, "eesti-macro-forecast/logs/ar_probe/emta_current_eng.csv"), encoding = "UTF-8", colClasses = list(character = 1:7), na.strings = "")
setnames(jul, names(cur)); cat("\nJuly file Andmete seis:", unique(jul$`Andmete seis`), " rows", nrow(jul), "\n")
cat("English Type values:\n"); print(jul[, .N, by = Liik])
k <- c("Registrikood", "Aasta")
cat("July firm-years missing in October:", nrow(fsetdiff(jul[, ..k], cur[, ..k])), "\n")
cat("  of which codes missing in October entirely:", length(setdiff(jul$Registrikood, cur$Registrikood)), "\n")
lj <- melt(jul[Aasta == "2025"], id.vars = k, measure.vars = 8:23, value.name = "v_jul")
lo <- melt(cur[Aasta == "2025"], id.vars = k, measure.vars = 8:23, value.name = "v_oct")
mm <- merge(lj, lo, by = c(k, "variable"))
cat("2025 cells compared:", nrow(mm), " changed:", mm[!(v_jul %in% v_oct & is.na(v_jul) == is.na(v_oct)) & !(is.na(v_jul) & is.na(v_oct)), .N],
    "  firms with any change:", mm[xor(is.na(v_jul), is.na(v_oct)) | (v_jul != v_oct), uniqueN(Registrikood)], "\n")
print(mm[xor(is.na(v_jul), is.na(v_oct)) | (v_jul != v_oct), .N, by = variable])
sink()
