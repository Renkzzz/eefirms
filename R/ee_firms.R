#' Find companies by name or registry code
#'
#' Returns one row per company ever seen in the data, including closed
#' companies. Use it to look up a company's registry code (`reg_code`) and
#' basic facts.
#'
#' @param search Part of the company name, or the start of a registry code.
#'   Upper/lower case and Estonian letters do not matter: `"toostus"` also
#'   finds "Tööstus". Leave empty to get all companies.
#' @return A table (tibble), one row per company.
#' @export
#' @examplesIf interactive()
#' ee_firms("Telia")
#' ee_firms("10234957")
ee_firms <- function(search = NULL) {
  if (!is.null(search)) {
    if (length(search) != 1 || is.na(search) || !nzchar(trimws(search))) {
      abort("`search` must be one name or registry code in quotes, for example ee_firms(\"Telia\").")
    }
    s <- trimws(as.character(search))
  }
  x <- load_table("firms", "reg_code")
  if (!is.null(search)) {
    hit <- if (grepl("^[0-9]+$", s)) startsWith(x$reg_code, s)
           else grepl(fold_text(s), fold_text(x$name), fixed = TRUE)
    x <- take_rows(x, which(hit))
    if (!nrow(x)) say("No company matches \"", s, "\".")
  }
  survivorship_note(get_manifest()$archive_start[1])
  x
}
