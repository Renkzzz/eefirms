#' Get revenue by country: one row per company, year and country
#'
#' Returns the annual-report annex "revenue by geographical area": how much
#' revenue each company earned in each country, including Estonia
#' (`country_code` `"EE"`). Only companies that filled in this annex are
#' included. The panel from [ee_panel()] already has summary columns
#' (`export_share`, `export_eu_share`, `export_non_eu_share`,
#' `export_countries`, `main_export_country`).
#'
#' Some reports give a sum for "other EU countries" or "other non-EU
#' countries" instead of naming every country; these rows have an empty
#' `country_code`.
#'
#' @param years Which financial years you want, for example `2021:2024`.
#'   Leave empty for all years.
#' @return A table (tibble) sorted by `reg_code` and `year`, largest market
#'   first.
#' @export
#' @examplesIf interactive()
#' ex <- ee_exports(years = 2024)
#' ex[ex$country_code %in% "FI", ]
ee_exports <- function(years = NULL) {
  years <- check_years(years, "exports", "revenue-by-country data")
  out <- load_table("exports", c("reg_code", "year"), years)
  survivorship_note(get_manifest()$archive_start[1])
  out
}

#' Get revenue by activity: one row per company, year and activity
#'
#' Returns the annual-report annex "revenue by field of activity": how much
#' revenue each company earned in each activity (EMTAK code), with the
#' industry letter (`sector`). The activity with the largest revenue decides
#' the company's `sector` in [ee_panel()]; this table shows all of them, for
#' example to measure diversification.
#'
#' @param years Which financial years you want, for example `2021:2024`.
#'   Leave empty for all years.
#' @return A table (tibble) sorted by `reg_code` and `year`, largest activity
#'   first.
#' @export
#' @examplesIf interactive()
#' act <- ee_activities(years = 2024)
ee_activities <- function(years = NULL) {
  years <- check_years(years, "activities", "revenue-by-activity data")
  out <- load_table("activities", c("reg_code", "year"), years)
  survivorship_note(get_manifest()$archive_start[1])
  out
}
