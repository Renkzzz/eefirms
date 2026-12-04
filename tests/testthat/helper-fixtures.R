# Offline test setup: a fake "server" in a temp folder whose manifests point at the fixture files
# through file:// URLs, and an empty temp cache.

file_url <- function(p) paste0("file:///", sub("^/+", "", normalizePath(p, "/", mustWork = FALSE)))

reset_state <- function() rm(list = ls(.ee, all.names = TRUE), envir = .ee)

make_server <- function() {
  src <- test_path("fixtures")
  srv <- tempfile("eefirms_server")
  dir.create(srv)
  for (v in c("2026-01-05", "2025-12-05")) {
    m <- utils::read.csv(file.path(src, v, "manifest.csv"), colClasses = "character", na.strings = "")
    m$url <- paste0(file_url(file.path(src, v)), "/", m$file)
    dir.create(file.path(srv, v))
    utils::write.csv(m, file.path(srv, v, "manifest.csv"), row.names = FALSE, na = "")
  }
  file.copy(file.path(srv, "2026-01-05", "manifest.csv"), file.path(srv, "latest.csv"))
  srv
}

# Use the fixture server and a fresh cache until the calling test ends.
local_fixture <- function(quiet = TRUE, env = parent.frame()) {
  srv <- make_server()
  old <- options(eefirms.manifest_url = file_url(file.path(srv, "latest.csv")),
                 eefirms.release_url = paste0(file_url(srv), "/%s/manifest.csv"),
                 eefirms.cache_dir = file.path(srv, "cache"),
                 eefirms.quiet = quiet, eefirms.version = NULL)
  reset_state()
  cleanup <- function() {
    options(old)
    reset_state()
    unlink(srv, recursive = TRUE)
  }
  do.call(on.exit, list(as.call(list(cleanup)), add = TRUE), envir = env)
  invisible(srv)
}

# Simulate a new R session (the manifest is checked again, notes are shown again).
new_session <- function() reset_state()

go_offline <- function(srv) {
  options(eefirms.manifest_url = file_url(file.path(srv, "does-not-exist.csv")),
          eefirms.release_url = paste0(file_url(file.path(srv, "nowhere")), "/%s/manifest.csv"))
}

# Column names of a table as listed in the bundled data dictionary.
ee_variables_names <- function(table) {
  v <- read_dictionary()
  v$name[v$table == table]
}
