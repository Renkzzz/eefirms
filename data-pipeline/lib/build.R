# Build the student tables (panel, firms, taxes) from the archive. Sourced by 05_validate.R.
# All derived variables are computed here, never in the package.

sum_na  <- function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
mean_na <- function(x) if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE)
pos     <- function(x) fifelse(!is.na(x) & x < 0, NA_real_, x)   # amounts that cannot be negative

# EMTAK code -> NACE Rev. 2 section (A-U). EMTAK 2008 by division; EMTAK 2025 via the Eurostat
# NACE Rev. 2.1 -> Rev. 2 correspondence. Ambiguous classes use the firm's most recent EMTAK 2008
# section when it is one of the candidates, otherwise the first candidate.
# Firm-years without an EMTAK row (about a quarter: mostly firms without revenue) take the firm's own
# section from its nearest other year, then the section in the tax data (EMTA, EMTAK 2008 names).
map_sector <- function(p, emta_sec = NULL) {
  ref <- fread(file.path(PIPE, "ref", "nace21_to_nace2.csv"), colClasses = "character")
  code <- p$emtak_code                     # 4- and 5-digit codes are both genuine EMTAK codes
  div <- suppressWarnings(as.integer(substr(code, 1, 2)))
  s08 <- fifelse(!is.na(div) & div >= 1 & div <= 99, LETTERS[pmax(findInterval(div, NACE2_DIV_BREAKS), 1)], NA_character_)
  cand <- ref$sections[match(substr(code, 1, 4), ref$class21)]
  cand[!is.na(cand) & cand == ""] <- NA_character_          # class without a NACE Rev. 2 counterpart
  p[, `:=`(emtak_code = code, s08 = fifelse(emtak_version == "EMTAK 2008", s08, NA_character_), cand = fifelse(emtak_version == "EMTAK 2025", cand, NA_character_))]
  setorder(p, reg_code, year)
  p[, last08 := zoo_locf(s08), by = reg_code]
  p[, amb_ok := FALSE]
  p[!is.na(cand) & nchar(cand) > 1 & !is.na(last08), amb_ok := mapply(grepl, last08, cand, fixed = TRUE)]
  p[, sector := fcase(!is.na(s08), s08,
                      !is.na(cand) & nchar(cand) == 1, cand,
                      amb_ok, last08,
                      !is.na(cand), substr(cand, 1, 1),
                      default = NA_character_)]
  p[, c("s08", "cand", "last08", "amb_ok") := NULL]
  p[, sector := fcoalesce(sector, zoo_locf(sector), rev(zoo_locf(rev(sector)))), by = reg_code]
  if (!is.null(emta_sec)) p[emta_sec, on = "reg_code", sector := fcoalesce(sector, i.emta_section)]
  p[, sector_name := unname(SECTION_NAMES[sector])]
}
zoo_locf <- function(x) { i <- cummax(seq_along(x) * !is.na(x)); c(NA, x)[i + 1] }   # last observation carried forward

build_tables <- function(mdir) {
  MF <- read_pq(file.path(mdir, "master_firms.parquet"))
  MR <- read_pq(file.path(mdir, "master_reports.parquet"))
  MT <- if (file.exists(f <- file.path(mdir, "master_taxes.parquet"))) read_pq(f)
  vars <- fread(file.path(PIPE, "variables.csv"))

  # ---- one report per firm and financial year (latest submission) ----
  p <- MR[report_year >= FIRST_YEAR]
  p[, rid := as.numeric(report_id)]
  setorder(p, reg_code, report_year, -last_seen, -submitted, -rid, na.last = TRUE)
  p <- unique(p, by = c("reg_code", "report_year"))
  p[, year := fifelse(is.na(period_end), report_year, as.integer(year(period_end)))]
  setorder(p, reg_code, year, -period_end, -submitted, na.last = TRUE)   # two periods ending in one year: keep the later
  p <- unique(p, by = c("reg_code", "year"))
  el <- c("Revenue", "BusinessIncome", "Assets", "CurrentAssets", "NonCurrentAssets", "CashAndCashEquivalents", "Equity",
          "NetAssets", "RetainedEarningsLoss", "CurrentLiabilities", "NonCurrentLiabilities", "LaborExpense", "EmployeeExpense",
          "DepreciationAndImpairmentLossReversal", "DepreciationAndImpairmentLossReversalNeg", "TotalProfitLoss",
          "SurplusDeficitFromOperatingActivities", "TotalProfitLossBeforeTax", "TotalAnnualPeriodProfitLoss",
          "NetSurplusDeficitForPeriod", "AverageNumberOfEmployeesInFullTimeEquivalentUnits", "emtak_code", "emtak_version", "export_share")
  for (j in setdiff(el, names(p))) p[, (j) := if (j %in% c("emtak_code", "emtak_version")) NA_character_ else NA_real_]
  p[, `:=`(
    revenue = fcoalesce(Revenue, BusinessIncome), assets = pos(Assets), current_assets = pos(CurrentAssets),
    noncurrent_assets = pos(NonCurrentAssets), cash = pos(CashAndCashEquivalents), equity = fcoalesce(Equity, NetAssets),
    retained_earnings = RetainedEarningsLoss, current_liabilities = pos(CurrentLiabilities),
    noncurrent_liabilities = pos(NonCurrentLiabilities), labour_costs = abs(fcoalesce(LaborExpense, EmployeeExpense)),
    depreciation = abs(fcoalesce(DepreciationAndImpairmentLossReversal, DepreciationAndImpairmentLossReversalNeg)),
    operating_profit = fcoalesce(TotalProfitLoss, SurplusDeficitFromOperatingActivities),
    profit_before_tax = TotalProfitLossBeforeTax, net_profit = fcoalesce(TotalAnnualPeriodProfitLoss, NetSurplusDeficitForPeriod),
    employees = pos(AverageNumberOfEmployeesInFullTimeEquivalentUnits),
    size_class = unname(SIZE_EN[size_class]),
    audited = fcase(engagement == "Audit", TRUE, engagement %in% c("vt PDF", "tühi vorm"), NA, default = FALSE),
    months = as.integer(round(as.numeric(period_end - period_start + 1) / 30.44)))]
  es <- if (!is.null(MT) && "activity_section" %in% names(MT))
    MT[!is.na(activity_section)][order(reg_code, -year, -quarter)][!duplicated(reg_code), .(reg_code, emta_section = activity_section)]
  p <- map_sector(p, es)

  # ---- firms: everyone ever seen in basic data, reports or tax data ----
  f <- MF[, .(reg_code, name, legal_form, county, founded = as.IDate(founded), status_code, in_register,
              deleted_date = as.IDate(deleted_date), first_seen = as.IDate(first_seen), last_seen = as.IDate(last_seen))]
  lr <- MR[order(reg_code, -report_year)][!duplicated(reg_code), .(reg_code, legal_form)]
  f <- rbind(f, lr[!f, on = "reg_code"][, `:=`(name = NA_character_, county = NA_character_, founded = as.IDate(NA), status_code = "D",
             in_register = FALSE, deleted_date = as.IDate(NA), first_seen = as.IDate(NA), last_seen = as.IDate(NA))], use.names = TRUE)
  if (!is.null(MT)) {
    lt <- MT[order(reg_code, -year, -quarter)][!duplicated(reg_code), .(reg_code, t_name = name, t_county = county)]
    f <- rbind(f, lt[!f, on = "reg_code", .(reg_code)][, `:=`(name = NA_character_, legal_form = NA_character_, county = NA_character_,
               founded = as.IDate(NA), status_code = "D", in_register = FALSE, deleted_date = as.IDate(NA),
               first_seen = as.IDate(NA), last_seen = as.IDate(NA))], use.names = TRUE)
    f[lt, on = "reg_code", `:=`(name = fcoalesce(name, i.t_name), county = fcoalesce(county, i.t_county))]
  }
  f[, `:=`(business = legal_form %in% BUSINESS_FORMS, status = unname(STATUS_EN[status_code]), exit_year = as.integer(year(deleted_date)))]
  ls <- p[order(reg_code, -year)][!duplicated(reg_code) & !is.na(sector), .(reg_code, sector, sector_name)]
  f[ls, on = "reg_code", `:=`(sector = i.sector, sector_name = i.sector_name)]

  # ---- taxes ----
  tq <- NULL
  if (!is.null(MT)) {
    tq <- MT[, .(reg_code, year = as.integer(year), quarter = as.integer(quarter), name, taxpayer_type, tax_total, tax_labour,
                 tax_turnover, tax_employees, revised, data_date = as.IDate(data_date))]
    ty <- tq[, .(tax_total = sum_na(tax_total), tax_labour = sum_na(tax_labour), tax_turnover = sum_na(tax_turnover),
                 tax_employees = mean_na(tax_employees)), by = .(reg_code, year)]
    p <- merge(p, ty, by = c("reg_code", "year"), all.x = TRUE)
  } else p[, c("tax_total", "tax_labour", "tax_turnover", "tax_employees") := NA_real_]

  # ---- firm attributes and derived variables ----
  p[f, on = "reg_code", `:=`(name = i.name, county = i.county, founded = i.founded, in_register = i.in_register,
                             status = i.status, deleted_date = i.deleted_date, exit_year = i.exit_year, f_form = i.legal_form)]
  p[, legal_form := fcoalesce(legal_form, f_form)][, business := legal_form %in% BUSINESS_FORMS]
  p[, firm_age := as.integer(year - year(founded))]
  liab <- p[, fifelse(!is.na(current_liabilities) & !is.na(noncurrent_liabilities), current_liabilities + noncurrent_liabilities,
                      fifelse(!is.na(assets) & !is.na(equity), assets - equity, NA_real_))]
  liab[!is.na(liab) & liab < 0] <- NA_real_                 # equity above assets: a reporting error
  p[, `:=`(log_assets = fifelse(assets > 0, log(assets), NA_real_), log_revenue = fifelse(revenue > 0, log(abs(revenue)), NA_real_),
           roa = div(net_profit, assets), roe = div(net_profit, equity), leverage = div(liab, assets),
           current_ratio = div(current_assets, current_liabilities), profit_margin = div(net_profit, revenue),
           ebitda = operating_profit + depreciation, labour_productivity = div(revenue, employees))]
  setorder(p, reg_code, year)
  p[, revenue_growth := fifelse(year - shift(year) == 1L, div(revenue, shift(revenue)) - 1, NA_real_), by = reg_code]

  pick <- function(x, tab) { cols <- vars[table == tab, name]; miss <- setdiff(cols, names(x))
    if (length(miss)) stop("build: columns missing from ", tab, ": ", paste(miss, collapse = ", "))
    x <- x[, ..cols]; setkeyv(x, intersect(c("reg_code", "year", "quarter"), cols)); x }
  # report_id is not given to students (1.7 million unique strings make loading slow); the spot
  # check in 05 still needs it.
  list(panel = pick(p, "panel"), firms = pick(f, "firms"), taxes = if (!is.null(tq)) pick(tq, "taxes"),
       spot_ids = p[reg_code %in% SPOT_FIRMS, .(reg_code, year, report_id)])
}
