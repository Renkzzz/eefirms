#' Get company owners that are legal entities
#'
#' Returns the owners of each company that are themselves companies or other
#' legal entities (Estonian or foreign companies, foundations, the state,
#' municipalities): one row per company and owner, with the percent owned.
#' Use it to find parent companies, groups and foreign or state ownership.
#'
#' Owners who are natural persons are never listed by name. They are only
#' counted in [ee_firms()] (`n_owners`, `owner_foreign_share`, ...).
#' Shareholders of public limited companies (AS) are in the register only if
#' the company has a single shareholder, so most ASs have no rows here.
#'
#' `current = FALSE` marks owners that have gone from the register since
#' eefirms started following it (see `first_seen` and `last_seen`).
#'
#' @return A table (tibble) sorted by `reg_code`, largest owner first.
#' @export
#' @examplesIf interactive()
#' own <- ee_owners()
#' own[own$owner_country != "EE" & own$current, ]
ee_owners <- function() {
  check_table("owners", "owner data")
  out <- load_table("owners", "reg_code")
  survivorship_note(get_manifest()$archive_start[1])
  out
}

#' Get the register history of companies: one row per event
#'
#' Returns dated events from the e-Business Register: every register entry
#' (founding, amendments, capital changes, mergers, divisions,
#' transformations, liquidation, bankruptcy, deletion, ...) and every change
#' of name, address, capital, legal form and status. Use it for event studies
#' or to date mergers and restructurings. Run `table(ee_events()$event)` to
#' see all event types.
#'
#' @param type Event type(s) to keep, for example `"merger"` or
#'   `c("bankruptcy", "deletion")`. Leave empty for all events (several
#'   million rows).
#' @return A table (tibble) sorted by `reg_code` and `date`.
#' @export
#' @examplesIf interactive()
#' mergers <- ee_events(type = "merger")
ee_events <- function(type = NULL) {
  if (!is.null(type) && (!is.character(type) || !length(type) || anyNA(type))) {
    abort("`type` must be event types in quotes, for example ee_events(type = \"merger\").")
  }
  check_table("events", "register history")
  out <- load_table("events", "reg_code")
  if (!is.null(type)) {
    avail <- sort(unique(out$event))
    bad <- setdiff(type, avail)
    if (length(bad)) {
      abort("Unknown event type \"", bad[1], "\". Use one of these:\n",
            paste(strwrap(paste(avail, collapse = ", "), indent = 2, exdent = 2), collapse = "\n"))
    }
    out <- take_rows(out, which(out$event %in% type))
  }
  survivorship_note(get_manifest()$archive_start[1])
  out
}

#' Get commercial pledges
#'
#' Returns the commercial pledges in the e-Business Register: a company
#' pledges its movable assets as security for a loan, usually to a bank. One
#' row per pledge and pledgee, with the amount, ranking and dates. The
#' pledgee is named only if it is a legal entity. [ee_firms()] has the number
#' and total amount of each company's pledges (`n_pledges`,
#' `pledges_amount`).
#'
#' @return A table (tibble) sorted by `reg_code`.
#' @export
#' @examplesIf interactive()
#' pl <- ee_pledges()
#' table(pl$pledgee_name)
ee_pledges <- function() {
  check_table("pledges", "pledge data")
  out <- load_table("pledges", "reg_code")
  survivorship_note(get_manifest()$archive_start[1])
  out
}
