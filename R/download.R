# Downloading, verifying and unpacking data files.
#
# Release files are compressed .rds files. After download the md5 is checked against the manifest,
# and the file is saved uncompressed in the cache, because uncompressed files load about three
# times faster. A marker file "<file>.md5" records the manifest md5 and the unpacked size.

# Download url to dest. Returns TRUE, or the error text (never throws).
try_download <- function(url, dest) {
  old <- options(timeout = max(900, getOption("timeout", 60)))
  on.exit(options(old))
  part <- paste0(dest, ".part")
  res <- tryCatch({
    suppressWarnings(utils::download.file(url, part, mode = "wb", quiet = TRUE))
    TRUE
  }, error = function(e) conditionMessage(e))
  if (isTRUE(res) && file.exists(part) && file.size(part) > 0) {
    unlink(dest)
    if (file.rename(part, dest)) return(TRUE)
    res <- "could not move the downloaded file into place"
  }
  unlink(part)
  if (isTRUE(res)) "the server sent an empty file" else res
}

details <- function(res) if (is.character(res)) paste0("\n(Technical details: ", res, ")") else ""

md5_ok <- function(path, md5) file.exists(path) && unname(tools::md5sum(path)) == md5

# Make sure the files in these manifest rows are in the cache and intact; return their paths.
fetch_files <- function(rows) {
  if (!nrow(rows)) return(character())
  dir <- version_dir(rows$data_version[1])
  dir.create(dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file.path(dir, rows$file)
  todo <- !paths %in% .ee$verified
  todo[todo] <- !file_ok(paths[todo], rows$md5[todo])
  todo[todo] <- !reuse_cached(rows[todo, , drop = FALSE], paths[todo])
  if (any(todo)) {
    say("Downloading ", format_mb(rows$size[todo]), " of company data. This happens only once.")
    for (i in which(todo)) download_one(rows$url[i], paths[i], rows$md5[i])
  }
  .ee$verified <- union(.ee$verified, paths)
  paths
}

# TRUE where the cached file belongs to this manifest md5 and has its recorded size.
file_ok <- function(paths, md5) {
  vapply(seq_along(paths), function(i) {
    marker <- paste0(paths[i], ".md5")
    if (!file.exists(paths[i]) || !file.exists(marker)) return(FALSE)
    x <- readLines(marker, warn = FALSE)
    length(x) == 2 && identical(x[1], md5[i]) && identical(x[2], size_text(paths[i]))
  }, TRUE)
}

size_text <- function(path) format(file.size(path), scientific = FALSE)

# A file that did not change between data versions is copied from an older version folder.
reuse_cached <- function(rows, paths) {
  ok <- logical(nrow(rows))
  for (v in setdiff(cached_versions(), rows$data_version[1])) {
    old <- file.path(version_dir(v), rows$file)
    hit <- !ok & file_ok(old, rows$md5)
    if (any(hit)) {
      ok[hit] <- file.copy(old[hit], paths[hit], overwrite = TRUE) &
        file.copy(paste0(old[hit], ".md5"), paste0(paths[hit], ".md5"), overwrite = TRUE)
    }
  }
  ok
}

download_one <- function(url, path, md5) {
  tmp <- paste0(path, ".download")
  on.exit(unlink(tmp))
  for (attempt in 1:2) {
    res <- try_download(url, tmp)
    if (isTRUE(res) && md5_ok(tmp, md5)) return(invisible(unpack(tmp, path, md5)))
    unlink(tmp)
  }
  if (isTRUE(res)) {
    abort("A downloaded data file was damaged (", basename(path), "). Please run the command again. ",
          "If this keeps happening, your network may be blocking the download; try another network.")
  }
  abort("The download stopped before it finished (", basename(path), ").\n",
        "Check your internet connection and run the command again.", details(res))
}

unpack <- function(src, path, md5) {
  forget_file(path)
  if (grepl("\\.rds$", path)) saveRDS(readRDS(src), path, compress = FALSE) else file.copy(src, path)
  writeLines(c(md5, size_text(path)), paste0(path, ".md5"))
  path
}

forget_file <- function(path) {
  unlink(c(path, paste0(path, ".md5")))
  .ee$verified <- setdiff(.ee$verified, path)
}
