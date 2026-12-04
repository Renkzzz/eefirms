#' What each column means
#'
#' Prints the data dictionary: every column of every table ([ee_panel()],
#' [ee_firms()], [ee_taxes()], [ee_exports()], [ee_activities()],
#' [ee_owners()], [ee_events()], [ee_pledges()]) with its unit and meaning.
#' Works without internet.
#'
#' @return The full dictionary as a table (tibble), invisibly. It also has the
#'   columns `type`, `source`, `source_field` and `notes`.
#' @export
#' @examples
#' ee_variables()
#' vars <- ee_variables()
#' vars[vars$name == "leverage", "notes"]
ee_variables <- function() {
  v <- read_dictionary()
  titles <- c(panel = "ee_panel(): one row per company per year",
              firms = "ee_firms(): one row per company",
              taxes = "ee_taxes(): one row per company per quarter",
              exports = "ee_exports(): one row per company, year and country",
              activities = "ee_activities(): one row per company, year and activity",
              owners = "ee_owners(): one row per company and owner (legal entities only)",
              events = "ee_events(): one row per register event",
              pledges = "ee_pledges(): one row per commercial pledge and pledgee")
  w <- max(nchar(v$name))
  for (t in names(titles)) {
    x <- v[v$table == t, ]
    cat("\n", titles[[t]], "\n", sep = "")
    unit <- ifelse(nzchar(x$unit), paste0(" (", x$unit, ")"), "")
    cat(sprintf("  %-*s  %s%s\n", w, x$name, x$label, unit), sep = "")
  }
  cat("\nMore detail: vars <- ee_variables(); View(vars)\n")
  invisible(tibble::as_tibble(v))
}

read_dictionary <- function() {
  f <- system.file("extdata", "variables.csv", package = "eefirms")
  v <- utils::read.csv(f, colClasses = "character", na.strings = "", encoding = "UTF-8")
  v[is.na(v)] <- ""
  v
}
