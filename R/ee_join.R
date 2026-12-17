#' Combine tables: add more data to the panel
#'
#' @description
#' eefirms has three kinds of tables. All of them have the column `reg_code`
#' (the registry code), so you can combine them with `merge()`.
#'
#' | Table | One row per | Get it with |
#' |---|---|---|
#' | Panel | company and year | [ee_panel()] |
#' | Company today | company | [ee_firms()], [ee_contacts()] |
#' | Details | several rows per company | [ee_details()] |
#'
#' The examples below call the main data `d0`, a detail table `e0` (for
#' exports), and the combined result `d1`. Run them line by line.
#'
#' @section Rule 1: check the number of rows:
#' After `merge()`, the new table should have as many rows as the panel. If
#' it has more, the other table had several rows for a company and year, and
#' your regression would count those companies several times.
#' ```
#' nrow(d1) == nrow(d0)   # must be TRUE
#' ```
#'
#' @section Rule 2: keep all companies with all.x = TRUE:
#' `merge(d0, x, ...)` keeps only companies that are in both tables.
#' `all.x = TRUE` keeps every row of `d0`; companies missing from `x` get
#' `NA`.
#'
#' @section Company today: one row per company:
#' [ee_firms()] describes each company as it is in the register today
#' (owners, board, share capital, VAT number, ...). Merge by `reg_code` only.
#' The same value is then repeated in every year of a company, so use these
#' columns to describe or group companies, not as values that change over
#' time.
#' ```
#' d0 <- ee_panel()
#' f0 <- ee_firms()
#' d1 <- merge(d0, f0[, c("reg_code", "n_owners", "parent_country")],
#'             by = "reg_code", all.x = TRUE)
#' nrow(d1) == nrow(d0)
#' ```
#'
#' @section Exports to one country: keep one row per company and year:
#' `ee_details("exports")` has one row per company, year and country. Keep
#' one country first, then merge by `reg_code` and `year`.
#' ```
#' e0 <- ee_details("exports")
#' fi <- e0[e0$country_code %in% "FI", c("reg_code", "year", "revenue")]
#' names(fi)[3] <- "revenue_fi"
#' d1 <- merge(d0, fi, by = c("reg_code", "year"), all.x = TRUE)
#' d1$revenue_fi[is.na(d1$revenue_fi) & !is.na(d1$export_share)] <- 0
#' nrow(d1) == nrow(d0)
#' ```
#' The last line but one sets the revenue from Finland to 0 for companies
#' that filled in the revenue-by-country annex but sold nothing in Finland.
#'
#' @section Exports to several countries: one column per country:
#' `reshape()` turns the rows of each country into columns (`revenue.FI`,
#' `revenue.SE`, ...). Choose the countries you need: all of them would give
#' more than 200 columns.
#' ```
#' e1 <- e0[e0$country_code %in% c("FI", "SE", "LV", "LT", "DE"),
#'          c("reg_code", "year", "country_code", "revenue")]
#' wide <- reshape(e1, idvar = c("reg_code", "year"), timevar = "country_code",
#'                 direction = "wide")
#' d1 <- merge(d0, wide, by = c("reg_code", "year"), all.x = TRUE)
#' nrow(d1) == nrow(d0)
#' ```
#'
#' @section Quarterly taxes: one value per year:
#' The panel already has the yearly sums (`tax_` columns). This example adds
#' the number of employees at the end of each year (the 4th quarter):
#' ```
#' t0 <- ee_details("taxes")
#' q4 <- t0[t0$quarter == 4, c("reg_code", "year", "tax_employees")]
#' names(q4)[3] <- "employees_q4"
#' d1 <- merge(d0, q4, by = c("reg_code", "year"), all.x = TRUE)
#' nrow(d1) == nrow(d0)
#' ```
#'
#' @section Events: one indicator per company and year:
#' ```
#' v0 <- ee_details("events")
#' m <- v0[v0$event == "merger", ]
#' m$year <- as.integer(format(m$date, "%Y"))
#' m <- unique(m[, c("reg_code", "year")])
#' m$merger <- TRUE
#' d1 <- merge(d0, m, by = c("reg_code", "year"), all.x = TRUE)
#' d1$merger[is.na(d1$merger)] <- FALSE
#' ```
#'
#' @section Contact data for a survey:
#' ```
#' c0 <- ee_contacts()
#' sample <- d0[d0$year == 2024 & d0$sector == "C" & d0$employees >= 10, ]
#' s1 <- merge(sample[, c("reg_code", "name", "employees")],
#'             c0[, c("reg_code", "email", "website")], by = "reg_code", all.x = TRUE)
#' ee_save(s1, "survey_sample.xlsx")
#' ```
#' Many e-mail addresses belong to people: use them only to contact the
#' companies and never publish them. To draw a random, stratified, cluster or
#' quota sample instead, see [ee_sampling].
#'
#' @name ee_join
#' @aliases joining merge-tables
#' @seealso [ee_panel()], [ee_firms()], [ee_contacts()], [ee_details()], [ee_sampling], [ee_save()]
NULL
