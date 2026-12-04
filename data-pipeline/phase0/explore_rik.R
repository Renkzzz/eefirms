# Phase 0: describe the RIK open-data files (structure, sizes, oddities).
# Usage: Rscript explore_rik.R <dir with RIK zips> <out log>
# Maintainer-only exploration; findings go to data-pipeline/SOURCES.md.
suppressMessages(library(data.table))
args <- commandArgs(TRUE)
dir <- args[1]; log <- args[2]
sink(log, split = TRUE)
options(width = 200, datatable.print.nrows = 50)

unz1 <- function(z) {
  inner <- unzip(z, list = TRUE)
  cat(sprintf("\n######## %s  (zip %.1f MB)\n", basename(z), file.size(z) / 1e6))
  print(inner)
  f <- unzip(z, exdir = file.path(tempdir(), "p0"))
  f[1]
}
peek <- function(f) {
  raw <- readBin(f, "raw", 4)
  cat("first bytes:", paste(raw, collapse = " "), "\n")
  l <- readLines(f, n = 3, encoding = "UTF-8", warn = FALSE)
  cat("header/lines:\n"); writeLines(substr(l, 1, 600))
}
rd <- function(f, ...) fread(f, sep = ";", encoding = "UTF-8", na.strings = c("", "NA"), ...)

zs <- list.files(dir, "\\.zip$", full.names = TRUE)

# --- 1. general report data
f <- unz1(grep("^1\\.", basename(zs), value = FALSE) |> (\(i) zs[i])())
peek(f)
r <- rd(f, colClasses = "character")
cat("rows:", nrow(r), " cols:", ncol(r), "\n"); print(names(r))
print(r[1:3])
for (j in grep("vorm|staatus|valitud|minimaalne|auditeeritud|konsolideeritud|auditi|aruandeaast", names(r), value = TRUE))
  { cat("\n--", j, "\n"); print(head(sort(table(r[[j]], useNA = "ifany"), decreasing = TRUE), 25)) }
yc <- grep("^aruandeaast", names(r), value = TRUE)
kc <- grep("^registrikood$", names(r), value = TRUE)
dup <- r[, .N, by = c(kc, yc)][N > 1]
cat("\nfirm-years with >1 report:", nrow(dup), "of", uniqueN(r[, c(kc, yc), with = FALSE]), "\n")
if (nrow(dup)) { ex <- r[dup[1:3], on = c(kc, yc)]; print(ex) }
tc <- grep("taidetud", names(r), value = TRUE)
if (length(tc)) cat("non-empty", tc, ":", sum(!is.na(r[[tc]])), "\n")
saveRDS(r, file.path(tempdir(), "p0_r.rds"))
unlink(f)

# --- 2. EMTAK revenue
f <- unz1(zs[grepl("^2\\.", basename(zs))]); peek(f)
e <- rd(f); cat("rows:", nrow(e), "\n"); print(names(e)); print(e[1:5])
vc <- grep("vers", names(e), value = TRUE)
idc <- grep("report_id", names(e), value = TRUE)[1]
yr <- r[, .(report_id = as.integer(report_id), yr = get(yc))]
e2 <- merge(e, yr, by.x = idc, by.y = "report_id", all.x = TRUE)
cat("\nEMTAK version by report year:\n"); print(dcast(e2[, .N, by = c("yr", vc)], as.formula(paste("yr ~", vc)), value.var = "N"))
for (j in setdiff(names(e), c(idc, grep("emtak$|Jaotatud", names(e), value = TRUE))))
  { cat("\n--", j, "\n"); print(head(sort(table(e[[j]], useNA = "ifany"), decreasing = TRUE), 10)) }
unlink(f); rm(e, e2)

# --- 3. revenue by region
f <- unz1(zs[grepl("^3\\.", basename(zs))]); peek(f)
g <- rd(f); cat("rows:", nrow(g), " reports:", uniqueN(g[[1]]), "\n"); print(names(g)); print(g[1:5])
print(head(sort(table(g[[grep("Riigi", names(g))[1]]]), decreasing = TRUE), 15))
unlink(f); rm(g)

# --- 4. key indicators, per year
for (z in zs[grepl("^4\\.", basename(zs))]) {
  f <- unz1(z)
  if (z == zs[grepl("^4\\.", basename(zs))][1]) peek(f)
  x <- rd(f)
  cat("rows:", nrow(x), " reports:", uniqueN(x$report_id), " cols:", paste(names(x), collapse = " | "), "\n")
  if (z == zs[grepl("^4\\.", basename(zs))][1]) print(x[1:8])
  nm <- grep("nimetus", names(x), value = TRUE); tb <- grep("^tabel$", names(x), value = TRUE)
  cat("distinct elements:", uniqueN(x[[nm]]), "  NA element names:", sum(is.na(x[[nm]])), "\n")
  if (z == tail(zs[grepl("^4\\.", basename(zs))], 1)) {
    cat("\nTABLES:\n"); print(sort(table(x[[tb]]), decreasing = TRUE))
    cat("\nELEMENTS (reports using each, top 120):\n")
    lb <- grep("label", names(x), value = TRUE)
    print(x[, .(reports = uniqueN(report_id), label = first(get(lb))), by = c(nm)][order(-reports)], nrows = 200)
    cat("\nPDF table elements:\n"); print(x[get(tb) == "PDF", .N, by = c(nm, lb)])
    cat("\nsame report+element in >1 table:", nrow(x[!is.na(get(nm)), .N, by = c("report_id", nm)][N > 1]), "\n")
  }
  # period coverage: reports in this year's file vs report years in general data
  ry <- r[as.integer(report_id) %in% x$report_id, .N, by = yc]
  cat("report years of the reports in this file:\n"); print(ry[order(-N)][1:5])
  unlink(f); rm(x); invisible(gc())
}

# --- 5. basic data
f <- unz1(zs[grepl("lihtandmed", basename(zs))]); peek(f)
L <- rd(f, colClasses = "character"); cat("rows:", nrow(L), " unique codes:", uniqueN(L[[2]]), "\n"); print(names(L)); print(L[1:3])
for (j in grep("vorm|staatus|alaliik", names(L), value = TRUE))
  { cat("\n--", j, "\n"); print(sort(table(L[[j]], useNA = "ifany"), decreasing = TRUE)) }
kL <- grep("kood$", names(L), value = TRUE)[1]
cat("\nreport firms not in basic data:", length(setdiff(unique(r[[kc]]), L[[kL]])), "of", uniqueN(r[[kc]]), "\n")
gone <- setdiff(unique(r[[kc]]), L[[kL]])
print(r[get(kc) %in% gone, .N, by = yc][order(get(yc))])
cat("reg_code widths in reports:"); print(table(nchar(r[[kc]])))
cat("reg_code widths in basic:"); print(table(nchar(L[[kL]])))
sink()
