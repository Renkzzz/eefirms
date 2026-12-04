# Prepare raw source files for the public raw-<snapshot> release without person-level data.
# Any CSV (plain or zipped) with a legal-form column (RIK `...oiguslik_vorm`, `oiguslik vorm`) or a
# taxpayer-type column (EMTA `Liik`) loses its sole-proprietor (FIE) rows and is written as <name>.csv.gz.
# Files without such a column (annual-report elements, revenue annexes: FIEs file no annual reports)
# are kept byte-identical. Returns a data.table: file, upload (path), fie_rows_removed.
FIE_VALUES <- c("Füüsilisest isikust ettevõtja", "FIE", "Self-employed person")

strip_fie <- function(raw_files, out_dir) {
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  rbindlist(lapply(raw_files, function(path) {
    csv <- path
    if (grepl("\\.zip$", path)) {
      inner <- unzip(path, list = TRUE)$Name
      if (length(inner) != 1 || !grepl("\\.csv$", inner, ignore.case = TRUE)) return(data.table(file = basename(path), upload = path, fie_rows_removed = 0L))
      csv <- unzip(path, inner, exdir = file.path(out_dir, "unz"))
    }
    if (!grepl("\\.csv$", csv, ignore.case = TRUE)) return(data.table(file = basename(path), upload = path, fie_rows_removed = 0L))
    h <- sub("^﻿", "", names(fread(csv, nrows = 0, encoding = "UTF-8")))
    k <- grep("oiguslik_vorm$|iguslik vorm$|^Liik$", h, ignore.case = TRUE)
    if (!length(k)) { if (csv != path) unlink(csv); return(data.table(file = basename(path), upload = path, fie_rows_removed = 0L)) }
    d <- fread(csv, colClasses = "character", encoding = "UTF-8", na.strings = NULL)
    sep <- if (grepl(";", readLines(csv, n = 1, encoding = "UTF-8"), fixed = TRUE)) ";" else ","
    drop <- Reduce(`|`, lapply(k, function(j) d[[j]] %in% FIE_VALUES))
    if (!any(drop)) { if (csv != path) unlink(csv); return(data.table(file = basename(path), upload = path, fie_rows_removed = 0L)) }
    out <- file.path(out_dir, paste0(basename(csv), ".gz"))
    fwrite(d[!drop], out, sep = sep, compress = "gzip", bom = FALSE)
    if (csv != path) unlink(csv)
    data.table(file = basename(path), upload = out, fie_rows_removed = sum(drop))
  }))
}
