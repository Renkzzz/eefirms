#' Get the company panel: one row per company per year
#'
#' Downloads (the first time) and returns the main table: one row for each
#' company and financial year, with annual-report figures, tax data and
#' ready-made ratios such as `roa` and `leverage`. Run [ee_variables()] to see
#' what every column means.
#'
#' The first call downloads the data, which takes a minute or two. Later calls
#' read the copy saved on your computer and also work without internet.
#'
#' To add more data, such as owners, exports by country or contact data, see
#' [ee_join].
#'
#' @param years Which financial years you want, for example `2021:2024`.
#'   Leave empty for all years.
#' @param sector Industry letter(s), for example `"C"` for manufacturing or
#'   `c("G", "I")`. Leave empty for all industries. The letters are listed in
#'   the README and in the error message if you type an unknown letter.
#' @param all_entities `FALSE` (the default) gives business companies only
#'   (OÜ, AS, TÜ, UÜ, cooperatives, SE, SCE and branches of foreign companies).
#'   `TRUE` also gives non-profits, foundations, apartment associations and
#'   public bodies.
#' @return A table (tibble) sorted by `reg_code` and `year`.
#' @seealso [survivorship] about closed companies, [ee_save()] to save the table.
#' @export
#' @examplesIf interactive()
#' d0 <- ee_panel(years = 2023, sector = "C")
#' summary(d0$roa)
ee_panel <- function(years = NULL, sector = NULL, all_entities = FALSE) {
  check_flag(all_entities, "all_entities")
  sector <- check_sector(sector)
  years <- check_years(years, "panel", "annual reports")
  keep <- if (!all_entities || !is.null(sector)) function(x) {
    k <- if (all_entities) rep(TRUE, length(x$reg_code)) else x$business %in% TRUE
    if (!is.null(sector)) k <- k & x$sector %in% sector
    k
  }
  out <- load_table("panel", c("reg_code", "year"), years, keep)
  survivorship_note(get_manifest()$archive_start[1])
  out
}
