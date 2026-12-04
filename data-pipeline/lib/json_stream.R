# Stream a large RIK open-data JSON file (one pretty-printed array of firm objects, several GB)
# without loading it whole: read lines, cut out each top-level object, parse a batch of objects with
# jsonlite and hand the parsed list to `fun`. Returns the list of fun() results.
# RIK writes every top-level object starting with "    {" and ending with "    }" or "    },".
json_stream <- function(path, fun, batch = 5000L, max_objects = Inf) {
  inner <- if (grepl("\\.zip$", path)) unzip(path, list = TRUE)$Name[1]
  con <- if (is.null(inner)) file(path) else unz(path, inner)
  open(con, "rb"); on.exit(close(con))
  out <- list(); buf <- character(); objs <- list(); n <- 0L
  flush <- function() {
    if (!length(objs)) return()
    x <- jsonlite::fromJSON(paste0("[", paste(unlist(objs), collapse = ","), "]"), simplifyVector = FALSE)
    out[[length(out) + 1L]] <<- fun(x); objs <<- list()
  }
  repeat {
    l <- readLines(con, n = 200000L, warn = FALSE)
    if (!length(l)) break
    Encoding(l) <- "UTF-8"
    starts <- which(l == "    {"); ends <- which(l == "    }" | l == "    },")
    pos <- 1L
    for (e in ends) {
      s <- if (!length(buf)) starts[starts >= pos & starts <= e][1] else pos
      piece <- c(buf, l[s:e]); buf <- character()
      piece[length(piece)] <- "    }"
      objs[[length(objs) + 1L]] <- paste(piece, collapse = "\n"); n <- n + 1L; pos <- e + 1L
      if (length(objs) >= batch) flush()
      if (n >= max_objects) { flush(); return(out) }
    }
    rest <- if (pos <= length(l)) l[pos:length(l)] else character()
    if (length(buf) || length(rest[rest == "    {"])) {
      k <- if (length(buf)) 1L else which(rest == "    {")[1]
      buf <- c(buf, rest[k:length(rest)])
    }
  }
  flush()
  out
}
