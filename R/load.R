# Reading data files and checking student input.

# Read the files of one table (optionally some years), keep rows where keep(x) is TRUE,
# and combine them into one tibble sorted by the key columns.
load_table <- function(table, keys, years = NULL, keep = NULL) {
  m <- get_manifest()
  rows <- m[m$table == table, , drop = FALSE]
  if (!is.null(years)) rows <- rows[rows$year %in% years, , drop = FALSE]
  rows <- rows[order(rows$year), , drop = FALSE]
  paths <- fetch_files(rows)
  parts <- lapply(paths, function(p) {
    x <- read_part(p)
    if (is.null(keep)) x else lapply(x, `[`, which(keep(x)))
  })
  bind_sorted(parts, keys)
}

# One file as a plain list of columns, with factors turned back into text.
read_part <- function(path) {
  x <- tryCatch(readRDS(path), error = function(e) {
    forget_file(path)
    abort("A saved data file could not be read (", basename(path), "). ",
          "It has been removed. Run the command again to download it.")
  })
  x <- unclass(as.data.frame(x))
  for (j in which(vapply(x, is.factor, TRUE))) x[[j]] <- levels(x[[j]])[x[[j]]]
  attributes(x) <- list(names = names(x))
  x
}

# Stack the parts column by column in key order. Each column is freed from the parts as soon
# as it is copied, so memory use stays close to one copy of the result.
bind_sorted <- function(parts, keys) {
  if (!length(parts)) abort("No data files were found for this request.")
  stack <- function(j) do.call(c, lapply(parts, `[[`, j))
  o <- do.call(order, c(unname(lapply(keys, stack)), method = "radix"))
  cols <- names(parts[[1]])
  out <- stats::setNames(vector("list", length(cols)), cols)
  for (j in cols) {
    out[[j]] <- stack(j)[o]
    for (i in seq_along(parts)) parts[[i]][[j]] <- NULL
  }
  tibble::new_tibble(out, nrow = length(o))
}

# Subset rows of a tibble without losing its class.
take_rows <- function(x, i) {
  tibble::new_tibble(lapply(x, `[`, i), nrow = length(i))
}

available_years <- function(table) sort(unique(get_manifest()$year[get_manifest()$table == table]))

# Tables added in eefirms 1.1.0 are missing from older (pinned) data versions.
check_table <- function(table, what) {
  m <- get_manifest()
  if (!any(m$table == table)) {
    abort("This data version (", m$data_version[1], ") has no ", what, ". ",
          "Remove options(eefirms.version) to use the latest data.")
  }
}

check_years <- function(years, table, what) {
  avail <- available_years(table)
  if (!length(avail)) abort("This data version (", get_manifest()$data_version[1], ") has no ", what, ".")
  if (is.null(years)) return(avail)
  years <- check_whole(years)
  bad <- setdiff(years, avail)
  if (length(bad)) {
    abort("There are no ", what, " for ", paste(bad, collapse = ", "),
          ". Available years: ", format_years(avail), ".")
  }
  years
}

check_whole <- function(years) {
  if (!is.numeric(years) || !length(years) || anyNA(years) || any(years != round(years))) {
    abort("`years` must be whole numbers, for example years = 2021:2024.")
  }
  sort(unique(as.integer(years)))
}

check_sector <- function(sector) {
  if (is.null(sector)) return(NULL)
  s <- toupper(trimws(as.character(sector)))
  bad <- setdiff(s, names(section_names))
  if (!length(s) || anyNA(s) || length(bad)) {
    shown <- if (length(bad) && !is.na(bad[1])) bad[1] else paste(sector, collapse = " ")
    abort("Unknown sector \"", shown, "\". ",
          "Use one of these letters, for example sector = \"C\":\n",
          paste(sprintf("  %s  %s", names(section_names), section_names), collapse = "\n"))
  }
  unique(s)
}

check_flag <- function(x, name) {
  if (!is.logical(x) || length(x) != 1 || is.na(x)) abort("`", name, "` must be TRUE or FALSE.")
}
