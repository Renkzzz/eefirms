# The manifest lists every data file of a data version (URL, md5, size, rows).
# The latest one lives on branch `data`; each release also carries its own copy.

default_manifest_url <- "https://raw.githubusercontent.com/Renkzzz/eefirms/data/manifest.csv"
default_release_url <- "https://github.com/Renkzzz/eefirms/releases/download/data-%s/manifest.csv"

cache_root <- function() getOption("eefirms.cache_dir", tools::R_user_dir("eefirms", "cache"))

version_dir <- function(v) file.path(cache_root(), v)

pinned_version <- function() {
  v <- getOption("eefirms.version")
  if (is.null(v)) return(NULL)
  if (!is.character(v) || length(v) != 1 || !grepl("^\\d{4}-\\d{2}-\\d{2}$", v)) {
    abort("options(eefirms.version) must be a date in quotes, for example ",
          "options(eefirms.version = \"2026-12-03\"). Run ee_cite() to see your data version.")
  }
  v
}

# The manifest for this session: checked at most once, unless the pinned version changes.
get_manifest <- function() {
  pin <- pinned_version()
  key <- if (is.null(pin)) "latest" else pin
  if (!is.null(.ee$manifest) && identical(.ee$manifest_key, key)) return(.ee$manifest)
  m <- if (is.null(pin)) latest_manifest() else pinned_manifest(pin)
  .ee$manifest <- m
  .ee$manifest_key <- key
  m
}

latest_manifest <- function() {
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp))
  res <- try_download(getOption("eefirms.manifest_url", default_manifest_url), tmp)
  m <- if (isTRUE(res)) read_manifest(tmp)
  if (!is.null(m)) {
    dir <- version_dir(m$data_version[1])
    dir.create(dir, recursive = TRUE, showWarnings = FALSE)
    file.copy(tmp, file.path(dir, "manifest.csv"), overwrite = TRUE)
    prune_cache(keep = m$data_version[1])
    return(m)
  }
  v <- cached_versions()
  if (!length(v)) {
    abort("Could not reach the eefirms data server, and no data are saved on this computer yet.\n",
          "Check your internet connection and run the command again.", details(res))
  }
  say("No internet connection. Using your saved data (version ", v[1], ").")
  read_manifest(file.path(version_dir(v[1]), "manifest.csv"))
}

pinned_manifest <- function(v) {
  f <- file.path(version_dir(v), "manifest.csv")
  if (file.exists(f) && !is.null(m <- read_manifest(f))) return(m)
  dir.create(dirname(f), recursive = TRUE, showWarnings = FALSE)
  res <- try_download(sprintf(getOption("eefirms.release_url", default_release_url), v), f)
  m <- if (isTRUE(res)) read_manifest(f)
  if (is.null(m)) {
    unlink(dirname(f), recursive = TRUE)
    abort("Could not get data version ", v, ". Check the date in options(eefirms.version) and your ",
          "internet connection. To use the newest data instead, run options(eefirms.version = NULL).",
          details(res))
  }
  m
}

# Returns NULL if the file is not a valid manifest (for example a login page of a public Wi-Fi).
read_manifest <- function(f) {
  need <- c("table", "year", "file", "url", "md5", "size", "rows", "data_version", "archive_start")
  m <- tryCatch(suppressWarnings(utils::read.csv(f, colClasses = "character", na.strings = "")),
                error = function(e) NULL)
  if (is.null(m) || !all(need %in% names(m)) || !nrow(m)) return(NULL)
  for (j in c("year", "size", "rows")) m[[j]] <- suppressWarnings(as.numeric(m[[j]]))
  m$year <- as.integer(m$year)
  m
}

# Data versions saved on this computer, newest first.
cached_versions <- function() {
  d <- list.dirs(cache_root(), full.names = FALSE, recursive = FALSE)
  d <- d[grepl("^\\d{4}-\\d{2}-\\d{2}$", d) & file.exists(file.path(cache_root(), d, "manifest.csv"))]
  sort(d, decreasing = TRUE)
}

# Keep the newest two data versions on disk (plus a pinned one); others can be downloaded again.
prune_cache <- function(keep, n = 2) {
  v <- setdiff(cached_versions(), c(keep, getOption("eefirms.version")))
  old <- v[-seq_len(min(length(v), n - 1))]
  if (length(old)) unlink(file.path(cache_root(), old), recursive = TRUE)
}
