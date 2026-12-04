#' How to cite the data
#'
#' Prints a citation for your thesis: the package, the data version (a date),
#' the data sources and their licences, the archive start date for closed
#' companies, and how to load exactly the same data again later.
#'
#' @return The citation text, invisibly.
#' @export
#' @examplesIf interactive()
#' ee_cite()
ee_cite <- function() {
  m <- get_manifest()
  v <- m$data_version[1]
  start <- format_date_en(m$archive_start[1])
  txt <- c(
    "Please cite the data in your thesis as follows:", "",
    paste0("Pesor, R. (", substr(v, 1, 4), "). eefirms: Estonian company data for student theses ",
           "(R package version ", utils::packageVersion("eefirms"), ", data version ", v, "). ",
           "https://github.com/Renkzzz/eefirms"), "",
    "Data sources: Estonian e-Business Register open data, Centre of Registers and Information",
    "Systems (RIK), licence CC BY 4.0; Estonian Tax and Customs Board (EMTA) open data on taxes paid,",
    "turnover and number of employees.", "",
    paste0("Closed companies: eefirms has archived the company register monthly since ", start, "."),
    paste0("For companies closed before ", start, ", exit_year and some company details are missing,"),
    "and tax data of closed companies may be incomplete. See ?survivorship.", "",
    "To load exactly the same data again later, run this before ee_panel():",
    paste0("  options(eefirms.version = \"", v, "\")")
  )
  cat(txt, sep = "\n")
  invisible(paste(txt, collapse = "\n"))
}
