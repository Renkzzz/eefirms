#' eefirms: Estonian company data for student theses
#'
#' eefirms gives you official data on Estonian companies as one ready-to-use
#' table: revenue, profit, assets, employees, taxes paid and common ratios,
#' one row per company and year.
#'
#' @section Start here:
#' ```
#' library(eefirms)
#' d0 <- ee_panel()   # the main table
#' ee_variables()     # what each column means
#' ```
#'
#' @section Functions:
#' Data:
#' * [ee_panel()]: the main table, one row per company per year
#' * [ee_firms()]: companies as they are today, one row per company
#' * [ee_contacts()]: today's e-mail, phone and website, straight from the
#'   register
#' * [ee_details()]: tables with several rows per company: quarterly taxes,
#'   exports by country, activities, owners, register history, pledges
#'
#' Tools:
#' * [ee_variables()]: what each column means
#' * [ee_save()]: save a table to Excel or CSV
#' * [ee_cite()]: how to cite the data
#'
#' How to combine the tables: [ee_join]. How to draw a survey sample:
#' [ee_sampling].
#'
#' @section Data sources:
#' * Annual reports from the Estonian e-Business Register open data (Centre
#'   of Registers and Information Systems, RIK), from 2019, licence CC BY 4.0.
#' * Register data from the same source: share capital, owners, board size,
#'   pledges and the full history of register entries. Natural persons are
#'   never named; they are only counted. Contact data ([ee_contacts()]) are
#'   read from the register on your own computer and are not stored by
#'   eefirms.
#' * Taxes paid, turnover and employees from the Estonian Tax and Customs
#'   Board (EMTA) open data, by quarter from 2022.
#'
#' The data are updated every month. Closed companies stay in the data; read
#' [survivorship] before you write your thesis.
#'
#' @section Options:
#' * `options(eefirms.version = "YYYY-MM-DD")` loads an older data version, so
#'   you can repeat an analysis with exactly the same data. [ee_cite()] shows
#'   your current version. `options(eefirms.version = NULL)` goes back to the
#'   newest data.
#' * `options(eefirms.quiet = TRUE)` turns off all messages.
#'
#' @section Where the data are saved:
#' Downloaded files are saved in the folder given by
#' `tools::R_user_dir("eefirms", "cache")`, one subfolder per data version
#' (up to about 1.3 GB each when every table has been downloaded, unpacked
#' so that they load fast). The two newest versions are kept, and the contact
#' data of the last day [ee_contacts()] was used (about 10 MB). You can delete
#' the folder at any time; the data are then downloaded again when needed.
#'
#' @keywords internal
"_PACKAGE"
