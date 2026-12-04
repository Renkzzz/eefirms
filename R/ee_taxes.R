#' Get tax data by quarter
#'
#' Returns data from the Estonian Tax and Customs Board: taxes paid, labour
#' taxes, turnover from VAT returns and the number of employees, one row per
#' company and quarter (from 2022). Only legal entities are included, no sole
#' proprietors.
#'
#' These figures are measured differently from the annual reports: the
#' turnover is from VAT returns, and the employee count is on the last day of
#' the quarter. A blank value (`NA`) is not the same as zero. The panel from
#' [ee_panel()] already contains yearly sums of these data (`tax_` columns).
#'
#' @param years Which years you want, for example `2023:2024`. Leave empty for
#'   all years.
#' @return A table (tibble) sorted by `reg_code`, `year` and `quarter`.
#' @export
#' @examplesIf interactive()
#' tax <- ee_taxes(years = 2024)
ee_taxes <- function(years = NULL) {
  years <- check_years(years, "taxes", "tax data")
  out <- load_table("taxes", c("reg_code", "year", "quarter"), years)
  survivorship_note(get_manifest()$archive_start[1])
  out
}
