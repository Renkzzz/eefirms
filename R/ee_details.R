#' Get a detail table: several rows per company
#'
#' The tables here have several rows per company, so they do not fit into
#' [ee_panel()] (one row per company per year). [ee_panel()] and [ee_firms()]
#' already have summaries of them, for example `export_share`, `n_owners` or
#' `n_pledges`. See [ee_join] for how to add a detail table to your data.
#'
#' | `type` | One row per | Contents |
#' |---|---|---|
#' | `"taxes"` | company and quarter | taxes paid, VAT turnover and employees (Tax and Customs Board, from 2022) |
#' | `"exports"` | company, year and country | revenue by country, including Estonia (`"EE"`) |
#' | `"activities"` | company, year and activity | revenue by field of activity (EMTAK code) |
#' | `"owners"` | company and owner | owners that are companies, the state or other legal entities, with the percent owned |
#' | `"events"` | register event | founding, mergers, bankruptcy, name and address changes, ... (several million rows) |
#' | `"pledges"` | pledge and pledgee | commercial pledges: assets pledged as security for a loan |
#'
#' Owners and pledgees who are people are never named; [ee_firms()] counts
#' them. Shareholders of an AS are listed only if it has a single shareholder.
#' Tax turnover is from VAT returns and the employees are counted on the last
#' day of the quarter, so they differ from `revenue` and `employees` in the
#' annual reports. A blank value (`NA`) is not the same as zero.
#'
#' @param type Which table, in quotes, for example `"exports"`. Leave empty
#'   to see the list of tables.
#' @param years Which years you want, for example `2023:2024`. Leave empty for
#'   all years. For `"events"` this is the year of the event. `"owners"` and
#'   `"pledges"` show the register today and have no years.
#' @return A table (tibble) sorted by `reg_code` (and `year`). Run
#'   [ee_variables()] to see what each column means.
#' @export
#' @examples
#' ee_details()     # the list of tables (works without internet)
#' @examplesIf interactive()
#' e0 <- ee_details("exports", years = 2024)
#' e0[e0$country_code %in% "FI", ]
ee_details <- function(type = NULL, years = NULL) {
  if (is.null(type)) return(detail_menu())
  type <- check_detail(type)
  spec <- detail_tables[[type]]
  check_table(type, spec$what)
  if (type %in% c("owners", "pledges")) {
    if (!is.null(years)) abort("`years` does not apply to \"", type, "\": it shows the register today. ",
                               "Use ee_details(\"", type, "\").")
    out <- load_table(type, "reg_code")
  } else if (type == "events") {
    out <- load_table(type, "reg_code", keep = if (!is.null(years)) {
      years <- check_whole(years)
      function(x) as.integer(format(x$date, "%Y")) %in% years
    })
  } else {
    years <- check_years(years, type, spec$what)
    out <- load_table(type, spec$keys, years)
  }
  survivorship_note(get_manifest()$archive_start[1])
  out
}

detail_tables <- list(
  taxes = list(what = "tax data", keys = c("reg_code", "year", "quarter"),
               about = "taxes, VAT turnover, employees by quarter"),
  exports = list(what = "revenue-by-country data", keys = c("reg_code", "year"),
                 about = "revenue by country (exports)"),
  activities = list(what = "revenue-by-activity data", keys = c("reg_code", "year"),
                    about = "revenue by field of activity"),
  owners = list(what = "owner data", about = "owners that are companies or other legal entities"),
  events = list(what = "register history", about = "register history: mergers, bankruptcy, changes, ..."),
  pledges = list(what = "pledge data", about = "commercial pledges (security for loans)")
)

detail_menu <- function() {
  w <- max(nchar(names(detail_tables))) + 2
  cat("Detail tables. Get one with, for example, e0 <- ee_details(\"exports\")\n\n")
  cat(sprintf("  %-*s %s\n", w, paste0("\"", names(detail_tables), "\""),
              vapply(detail_tables, `[[`, "", "about")), sep = "")
  cat("\nHow to add one to your data: ?ee_join\n")
  invisible(tibble::tibble(type = names(detail_tables), contents = vapply(detail_tables, `[[`, "", "about")))
}

check_detail <- function(type) {
  ok <- is.character(type) && length(type) == 1 && !is.na(type)
  t <- if (ok) tolower(trimws(type)) else ""
  if (!t %in% names(detail_tables)) {
    abort(if (ok) paste0("There is no detail table \"", type, "\". ") else "`type` must be one name in quotes. ",
          "Use one of these: ", paste0("\"", names(detail_tables), "\"", collapse = ", "), ".")
  }
  t
}
