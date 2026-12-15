#' Older names of the detail tables
#'
#' These functions from eefirms 1.0 and 1.1 still work, so older code keeps
#' running. New code can use [ee_details()] instead:
#'
#' | Older name | Same as |
#' |---|---|
#' | `ee_taxes(years)` | `ee_details("taxes", years)` |
#' | `ee_exports(years)` | `ee_details("exports", years)` |
#' | `ee_activities(years)` | `ee_details("activities", years)` |
#' | `ee_owners()` | `ee_details("owners")` |
#' | `ee_events(type)` | `ee_details("events")`, keeping only the event types in `type` |
#' | `ee_pledges()` | `ee_details("pledges")` |
#'
#' @param years Which years you want. Leave empty for all years.
#' @param type Event type(s) to keep, for example `"merger"`. Leave empty for
#'   all events.
#' @return A table (tibble).
#' @name older-names
#' @keywords internal
NULL

#' @rdname older-names
#' @export
ee_taxes <- function(years = NULL) ee_details("taxes", years)

#' @rdname older-names
#' @export
ee_exports <- function(years = NULL) ee_details("exports", years)

#' @rdname older-names
#' @export
ee_activities <- function(years = NULL) ee_details("activities", years)

#' @rdname older-names
#' @export
ee_owners <- function() ee_details("owners")

#' @rdname older-names
#' @export
ee_pledges <- function() ee_details("pledges")

#' @rdname older-names
#' @export
ee_events <- function(type = NULL) {
  if (!is.null(type) && (!is.character(type) || !length(type) || anyNA(type))) {
    abort("`type` must be event types in quotes, for example ee_events(type = \"merger\").")
  }
  out <- ee_details("events")
  if (is.null(type)) return(out)
  avail <- sort(unique(out$event))
  bad <- setdiff(type, avail)
  if (length(bad)) {
    abort("Unknown event type \"", bad[1], "\". Use one of these:\n",
          paste(strwrap(paste(avail, collapse = ", "), indent = 2, exdent = 2), collapse = "\n"))
  }
  take_rows(out, which(out$event %in% type))
}
