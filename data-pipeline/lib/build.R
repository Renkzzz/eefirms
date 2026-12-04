# Build the student tables (panel, firms, taxes) from the archive. Sourced by 05_validate.R.
# All derived variables are computed here, never in the package.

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
  rq <- function(n) if (file.exists(f <- file.path(mdir, paste0(n, ".parquet")))) read_pq(f)
  MA <- rq("master_activities"); MG <- rq("master_geo"); EVA <- rq("master_events")
  RGF <- rq("master_regfirms"); RGE <- rq("master_regevents"); RGO <- rq("master_owners"); RGP <- rq("master_pledges")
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
          "NetSurplusDeficitForPeriod", "AverageNumberOfEmployeesInFullTimeEquivalentUnits", "emtak_code", "emtak_version", "export_share",
          "IssuedCapital", "IssuedCapital2", "TotalRevenue", "auditor_code", "audit_opinion", "going_concern")
  chr <- c("emtak_code", "emtak_version", "auditor_code", "audit_opinion")
  for (j in setdiff(el, names(p))) p[, (j) := if (j %in% chr) NA_character_ else if (j == "going_concern") NA else NA_real_]
  # auditor: only registry codes of legal entities (an auditor working as a sole proprietor is a person)
  ent_codes <- union(MF$reg_code, if (!is.null(RGF)) RGF$reg_code)
  p[!auditor_code %in% ent_codes, auditor_code := NA_character_]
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
    audit_type = fcase(is.na(engagement), "none", engagement %in% names(ENGAGEMENT_EN), unname(ENGAGEMENT_EN[engagement]), default = NA_character_),
    issued_capital = pos(fcoalesce(IssuedCapital, IssuedCapital2)), total_income = TotalRevenue,
    months = as.integer(round(as.numeric(period_end - period_start + 1) / 30.44)))]
  p <- add_exports(p, MG)
  es <- if (!is.null(MT) && "activity_section" %in% names(MT))
    MT[!is.na(activity_section)][order(reg_code, -year, -quarter)][!duplicated(reg_code), .(reg_code, emta_section = activity_section)]
  p <- map_sector(p, es)

  # ---- firms: everyone ever seen in basic data, reports or tax data ----
  for (j in setdiff(c("municipality", "vat_number", "register_url"), names(MF))) MF[, (j) := NA_character_]
  f <- MF[, .(reg_code, name, legal_form, county, municipality, founded = as.IDate(founded), status_code, in_register,
              deleted_date = as.IDate(deleted_date), first_seen = as.IDate(first_seen), last_seen = as.IDate(last_seen),
              vat_number, register_url)]
  lr <- MR[order(reg_code, -report_year)][!duplicated(reg_code), .(reg_code, legal_form)]
  f <- rbind(f, lr[!f, on = "reg_code"][, `:=`(status_code = "D", in_register = FALSE)], fill = TRUE)
  if (!is.null(MT)) {
    lt <- MT[order(reg_code, -year, -quarter)][!duplicated(reg_code), .(reg_code, t_name = name, t_county = county)]
    f <- rbind(f, lt[!f, on = "reg_code", .(reg_code)][, `:=`(status_code = "D", in_register = FALSE)], fill = TRUE)
    f[lt, on = "reg_code", `:=`(name = fcoalesce(name, i.t_name), county = fcoalesce(county, i.t_county))]
  }
  f[, `:=`(business = legal_form %in% BUSINESS_FORMS, status = unname(STATUS_EN[status_code]), exit_year = as.integer(year(deleted_date)))]
  ls <- p[order(reg_code, -year)][!duplicated(reg_code) & !is.na(sector), .(reg_code, sector, sector_name)]
  f[ls, on = "reg_code", `:=`(sector = i.sector, sector_name = i.sector_name)]
  reg <- add_register(f, RGF, RGO, RGE, RGP, EVA)
  f <- reg$firms
  p[f, on = c(auditor_code = "reg_code"), auditor_name := i.name]
  p[, auditor_name := as.character(auditor_name)]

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
  long <- function(x, tab) if (!is.null(x) && nrow(x)) pick(x, tab)
  list(panel = pick(p, "panel"), firms = pick(f, "firms"), taxes = if (!is.null(tq)) pick(tq, "taxes"),
       exports = long(exports_long(p, MG), "exports"), activities = long(activities_long(p, MA), "activities"),
       owners = long(reg$owners, "owners"), events = long(reg$events, "events"), pledges = long(reg$pledges, "pledges"),
       spot_ids = p[reg_code %in% SPOT_FIRMS, .(reg_code, year, report_id)])
}

# ---- revenue by country (annex 3) ------------------------------------------------------------------
# Country names are Estonian; ref/countries_et.csv maps them to ISO codes, English names and EU
# membership (EU-27; the UK counts as EU for financial years up to 2019).
geo_of <- function(p, MG) {
  if (is.null(MG)) return(NULL)
  ctry <- fread(file.path(PIPE, "ref", "countries_et.csv"), encoding = "UTF-8", na.strings = "")
  g <- MG[report_id %in% p$report_id]
  g[ctry, on = c(country = "name_et"), `:=`(country_code = i.country_code, cname = i.country, eu0 = i.eu)]
  unm <- g[is.na(cname), unique(country)]
  if (length(unm)) say("revenue by country: names not in ref/countries_et.csv (treated as not specified): %s", paste(head(unm, 10), collapse = " | "))
  g[is.na(cname), `:=`(cname = "Not specified", eu0 = NA)]
  g[p, on = "report_id", `:=`(reg_code = i.reg_code, year = i.year)]
  g[, `:=`(eu = fifelse(country_code %in% "GB", year <= 2019L, eu0), home = country_code %in% "EE")]
  g[, tot := sum(revenue, na.rm = TRUE), by = report_id]
  g
}
add_exports <- function(p, MG) {
  g <- geo_of(p, MG)
  new <- c("export_eu_share", "export_non_eu_share", "export_countries", "main_export_country")
  if (is.null(g)) { p[, (new) := list(NA_real_, NA_real_, NA_integer_, NA_character_)]; return(p) }
  ex <- g[, .(tot = tot[1], eu_r = sum(revenue[!home & eu %in% TRUE], na.rm = TRUE), neu_r = sum(revenue[!home & eu %in% FALSE], na.rm = TRUE),
              n_c = uniqueN(country_code[!home & !is.na(country_code) & revenue > 0 & !is.na(revenue)]),
              main = { k <- which(!home & !is.na(country_code) & revenue > 0 & !is.na(revenue)); if (length(k)) country_code[k][which.max(revenue[k])] else NA_character_ }),
          by = report_id]
  ex[, `:=`(eu_s = fifelse(tot > 0, eu_r / tot, NA_real_), neu_s = fifelse(tot > 0, neu_r / tot, NA_real_))]
  ex[!(eu_s %between% c(0, 1)) | !(neu_s %between% c(0, 1)), c("eu_s", "neu_s") := NA_real_]   # negative correction rows
  p[ex, on = "report_id", `:=`(export_eu_share = i.eu_s, export_non_eu_share = i.neu_s, export_countries = i.n_c, main_export_country = i.main)]
  p
}
exports_long <- function(p, MG) {
  g <- geo_of(p, MG)
  if (is.null(g)) return(NULL)
  # two Estonian spellings can map to one country: add them up
  g <- g[, .(revenue = sum_na(revenue), tot = tot[1]), by = .(reg_code, year, country_code, country = cname, eu)]
  g <- g[, .(reg_code, year, country_code, country, eu, revenue, share = fifelse(tot > 0, revenue / tot, NA_real_))]
  setorder(g, reg_code, year, -revenue, na.last = TRUE)
  g
}

# ---- revenue by activity (annex 2) ------------------------------------------------------------------
activities_long <- function(p, MA) {
  if (is.null(MA)) return(NULL)
  a <- MA[join_id %in% p$join_id]
  a[p, on = "join_id", `:=`(reg_code = i.reg_code, year = i.year)]
  a <- a[!is.na(reg_code)]
  ref <- fread(file.path(PIPE, "ref", "nace21_to_nace2.csv"), colClasses = "character")
  div <- suppressWarnings(as.integer(substr(a$emtak_code, 1, 2)))
  s08 <- fifelse(!is.na(div) & div >= 1 & div <= 99, LETTERS[pmax(findInterval(div, NACE2_DIV_BREAKS), 1)], NA_character_)
  cand <- ref$sections[match(substr(a$emtak_code, 1, 4), ref$class21)]
  a[, sector := fifelse(emtak_version == "EMTAK 2008", s08, substr(fifelse(cand == "", NA_character_, cand), 1, 1))]
  a[, sector_name := unname(SECTION_NAMES[sector])]
  a[, share := { t <- sum(revenue, na.rm = TRUE); if (t > 0) revenue / t else NA_real_ }, by = join_id]
  setorder(a, reg_code, year, -revenue, na.last = TRUE)
  a
}

# ---- register data (03b): firm attributes, owners, events, pledges -------------------------------------
add_register <- function(f, RGF, RGO, RGE, RGP, EVA) {
  cols <- c("capital", "capital_currency", "fiscal_year_end", "website", "activity_code", "activity_version",
            "liquidation_date", "bankruptcy_date", "n_owners", "n_owners_entity", "n_owners_foreign", "owner_entity_share",
            "owner_foreign_share", "largest_owner_share", "n_board", "n_board_foreign", "n_procurators", "n_supervisory",
            "n_pledges", "pledges_amount")
  if (is.null(RGF)) {
    f[, c(cols, "owner_public_share", "parent_code", "parent_country") := NA]
    return(list(firms = f))
  }
  f[RGF, on = "reg_code", (cols) := mget(paste0("i.", cols))]
  for (j in c("liquidation_date", "bankruptcy_date")) set(f, j = j, value = as.IDate(f[[j]]))
  latest <- max(RGF$last_seen)
  own <- RGO[, .(reg_code, owner_code, owner_name, owner_country, role, share_pct, share_amount, share_currency, joint,
                 start_date = as.IDate(start_date), current = last_seen == latest, first_seen = as.IDate(first_seen), last_seen = as.IDate(last_seen))]
  co <- own[current == TRUE]
  # state and local-government bodies have registry codes starting with 7
  pub <- co[grepl("^7", owner_code), .(s = pmin(sum(share_pct, na.rm = TRUE), 100)), by = reg_code]
  f[pub, on = "reg_code", owner_public_share := i.s]
  f[!is.na(owner_entity_share) & is.na(owner_public_share), owner_public_share := 0]
  par <- co[share_pct > 50][order(reg_code, -share_pct)][!duplicated(reg_code)]
  f[par, on = "reg_code", `:=`(parent_code = i.owner_code, parent_country = i.owner_country)]
  if (!"parent_code" %in% names(f)) f[, c("parent_code", "parent_country") := NA_character_]
  ev <- RGE[, .(reg_code, date = as.IDate(date), kind, event, detail)]
  if (!is.null(EVA)) ev <- rbind(ev, EVA[event %in% c("deleted", "restored"),
    .(reg_code, date = as.IDate(date), kind = "archive", event = fifelse(event == "deleted", "left_register", "returned_to_register"),
      detail = fifelse(event == "deleted", "First monthly snapshot without the company (approximate deletion date)",
                       "The company was back in the register"))])
  setorder(ev, reg_code, date, kind, event)
  pl <- RGP[, .(reg_code, pledge_id, pledge_no, rank, amount, currency, start_date = as.IDate(start_date), end_date = as.IDate(end_date),
                pledgee_type, pledgee_code, pledgee_name, pledgee_country, current = last_seen == latest)]
  setorder(pl, reg_code, pledge_no, pledgee_name, na.last = TRUE)
  list(firms = f, owners = own, events = ev, pledges = pl)
}
