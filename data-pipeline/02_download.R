# 02. Download every file in raw/<snapshot>/links.csv (3 retries, size > 0, md5 recorded).
# Output: the files plus raw/<snapshot>/files.csv. Files already downloaded and intact are skipped.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

L <- fread(file.path(dir_raw(), "links.csv"))
done <- if (file.exists(f <- file.path(dir_raw(), "files.csv"))) fread(f, colClasses = list(character = "md5")) else NULL

get1 <- function(url, dest) {
  for (k in 1:3) {
    part <- paste0(dest, ".part")
    ok <- tryCatch(download.file(url, part, mode = "wb", quiet = TRUE, method = "libcurl") == 0, error = function(e) FALSE)
    if (ok && file.size(part) > 0) {
      if (grepl("\\.zip$", dest) && inherits(try(unzip(part, list = TRUE), silent = TRUE), "try-error")) ok <- FALSE
      if (ok) { file.rename(part, dest); return(TRUE) }
    }
    unlink(part); say("retry %d: %s", k, basename(dest)); Sys.sleep(10 * k)
  }
  FALSE
}

res <- rbindlist(lapply(seq_len(nrow(L)), function(i) {
  dest <- file.path(dir_raw(), L$file[i])
  prev <- if (!is.null(done)) done[file == L$file[i]]
  intact <- file.exists(dest) && length(prev$md5) && unname(tools::md5sum(dest)) == prev$md5
  if (!intact && !get1(L$url[i], dest)) fail("download failed after 3 tries: %s", L$url[i])
  data.table(L[i], size = file.size(dest), md5 = unname(tools::md5sum(dest)))
}))
fwrite(res, file.path(dir_raw(), "files.csv"))
say("%d files, %.0f MB", nrow(res), sum(res$size) / 1e6)
