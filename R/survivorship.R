#' Closed companies and survivorship bias
#'
#' @description
#' If you study only the companies that still exist, your results look better
#' than reality: the companies that failed are missing. This is called
#' survivorship bias. eefirms keeps closed companies in the data so that you
#' can avoid it.
#'
#' @section What you get for closed companies:
#' * Their annual reports stay in [ee_panel()]. Closed companies have
#'   `in_register = FALSE` and `status = "deleted"`.
#' * When a company closes, the official company list drops its name, county
#'   and founding date. eefirms saves this list every month since the archive
#'   start (10 April 2025) and never deletes a company. For companies that
#'   closed after the archive start you therefore also get `name`, `county`,
#'   `founded`, `deleted_date` and `exit_year` (the year they closed).
#' * `deleted_date` is approximate: it is the date of the first monthly copy
#'   in which the company was missing, so it can be up to about a month late.
#'
#' @section Limits (mention them in your thesis):
#' * For companies that closed before the archive start, `exit_year` and
#'   `deleted_date` are empty, and `name`, `county` and `founded` may be empty
#'   too. Their annual reports are still included.
#' * The Tax and Customs Board removes closed companies from its files, so tax
#'   data (`tax_` columns and [ee_taxes()]) of closed companies may be
#'   incomplete.
#' * A company that stops filing reports but is not yet deleted still has
#'   `in_register = TRUE`. Missing years are not the same as closure.
#'
#' @section Studying firm exit:
#' `exit_year` lets you study which companies close and why, for example:
#' ```
#' firms <- ee_panel()
#' firms$exit <- !is.na(firms$exit_year) & firms$exit_year == firms$year + 1
#' ```
#' Because the archive starts in April 2025, exits can be dated from 2025
#' onwards.
#'
#' @name survivorship
#' @aliases survivorship-bias
#' @seealso [ee_panel()], [ee_cite()]
NULL
