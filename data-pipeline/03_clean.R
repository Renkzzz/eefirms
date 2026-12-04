# 03. Parse the raw files of one snapshot into tidy tables (one file per source).
# Input: raw/<snapshot>/ (files found by name pattern, so backfill can stage old files).
# Output: clean/<snapshot>/*.rds and meta.csv. Missing sources are an error unless EEFIRMS_PARTIAL=true.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

raw <- dir_raw(); out <- dir_clean()
dir.create(out, recursive = TRUE, showWarnings = FALSE)
meta <- list()
note <- function(kind, file, rows) meta[[length(meta) + 1]] <<- data.table(kind, file = basename(file), cutoff = cutoff_of(basename(file)), rows)
need <- function(kind, f) { if (is.na(f) && !PARTIAL) fail("source missing in %s: %s", raw, kind); !is.na(f) }

ELEMENTS <- c("Assets", "CurrentAssets", "NonCurrentAssets", "CashAndCashEquivalents", "Equity", "NetAssets",
              "RetainedEarningsLoss", "CurrentLiabilities", "NonCurrentLiabilities", "Revenue", "BusinessIncome",
              "LaborExpense", "EmployeeExpense", "DepreciationAndImpairmentLossReversal",
              "DepreciationAndImpairmentLossReversalNeg", "TotalProfitLoss", "SurplusDeficitFromOperatingActivities",
              "TotalProfitLossBeforeTax", "TotalAnnualPeriodProfitLoss", "NetSurplusDeficitForPeriod",
              "AverageNumberOfEmployeesInFullTimeEquivalentUnits", "IssuedCapital", "IssuedCapital2", "TotalRevenue")
# The open data have 26 non-consolidated elements; only LiabilitiesAndNetAssets (= assets) and
# ServiceFeeIncome (69 banks) are not read. See SOURCES.md.
PDF_LABELS <- c("Varad" = "Assets", "Müügitulu" = "Revenue",
                "Töötajate keskmine arv taandatuna täistööajale" = "AverageNumberOfEmployeesInFullTimeEquivalentUnits")
rik_codes <- character()

# ---- basic data (who is in the register today) -----------------------------
f <- find_file(raw, "lihtandmed\\.csv(\\.zip)?$")
if (need("basic", f)) {
  b <- read_src(f, c(name = "^nimi$", reg_code = "^ariregistri_kood$", form_full = "oiguslik_vorm$",
                     status_code = "^ettevotja_staatus$", founded = "esmakande", place = "^asukoha_ehak_tekstina$",
                     ehak_code = "^asukoha_ehak_kood$", vat_number = "^kmkr_nr$", register_url = "^teabesysteemi_link$"),
                sep = ";", optional = c("ehak_code", "vat_number", "register_url"))
  b <- b[form_full != "Füüsilisest isikust ettevõtja"]               # no sole proprietors (persons)
  b[, `:=`(legal_form = unname(LEGAL_FORM_ABBR[form_full]), founded = as_date_ee(founded),
           county = fifelse(grepl("maakond$", place), sub(" maakond$", "", sub(".*, ", "", place)), NA_character_),
           municipality = municipality_of(place), place = NULL)]
  b[is.na(legal_form), legal_form := form_full]
  if (anyDuplicated(b$reg_code)) fail("basic data: duplicate registry codes")
  if (any(!grepl("^\\d{8}$", b$reg_code))) fail("basic data: registry codes that are not 8 digits")
  saveRDS(b, file.path(out, "firms.rds")); note("basic", f, nrow(b)); rik_codes <- b$reg_code
  say("basic data: %d entities (no FIE)", nrow(b))
}

# ---- annual reports: general data -------------------------------------------
f <- find_file(raw, "^1\\.aruannete_yldandmed.*\\.(zip|csv)$")
if (need("general", f)) {
  r <- read_src(f, c(report_id = "^report_id$", filled_id = "aru+anne_report_id$", reg_code = "^registrikood$",
                     legal_form = "iguslik vorm", rik_status = "^staatus$", report_year = "^aruandeaast",
                     consolidated = "konsolideeritud", period_start = "^period_start$", period_end = "^period_end$",
                     submitted = "^esitatud", engagement = "auditi t", size_class = "^valitud",
                     opinion = "audiitori otsuse", mod_emphasis = "asjaolu r", mod_other = "muu asjaolu",
                     mod_going_concern = "tegevuse jatkuvus", auditor_code = "AEV"),
                sep = ";", optional = c("opinion", "mod_emphasis", "mod_other", "mod_going_concern", "auditor_code"))
  blank <- c("engagement", "opinion", "mod_emphasis", "mod_other", "mod_going_concern", "auditor_code")   # blanks are " "
  for (j in blank) set(r, j = j, value = { v <- trimws(r[[j]]); fifelse(v == "", NA_character_, v) })
  r[, `:=`(join_id = fcoalesce(filled_id, report_id), filled_id = NULL, report_year = as.integer(report_year),
           consolidated = consolidated == "Jah", period_start = as_date_ee(period_start),
           period_end = as_date_ee(period_end), submitted = as_date_ee(submitted),
           auditor_code = fifelse(grepl("^\\d{8}$", auditor_code), auditor_code, NA_character_),
           going_concern = fifelse(is.na(opinion), NA, !is.na(mod_going_concern)),
           emphasis_of_matter = fifelse(is.na(opinion), NA, !is.na(mod_emphasis)),
           other_matter = fifelse(is.na(opinion), NA, !is.na(mod_other)))]
  r[, c("mod_emphasis", "mod_other", "mod_going_concern") := NULL]
  unk <- r[!is.na(opinion) & !opinion %in% names(OPINION_EN) & !grepl("^Teostatud", opinion), unique(opinion)]
  if (length(unk)) fail("general data: unknown audit opinion texts: %s", paste(unk, collapse = " | "))
  r[, audit_opinion := unname(OPINION_EN[opinion])][, opinion := NULL]
  r[is.na(audit_opinion), c("going_concern", "emphasis_of_matter", "other_matter") := NA]
  if (anyDuplicated(r$report_id)) fail("general data: duplicate report_id")
  saveRDS(r, file.path(out, "reports.rds")); note("general", f, nrow(r)); rik_codes <- union(rik_codes, r$reg_code)
  say("general data: %d reports, years %s", nrow(r), paste(range(r$report_year), collapse = "-"))
}

# ---- main activity (EMTAK) -------------------------------------------------
f <- find_file(raw, "^2\\.EMTAK_myygitulu.*\\.(zip|csv)$")
if (need("emtak", f)) {
  e <- read_src(f, c(join_id = "^report_id$", emtak_code = "^emtak$", rev = "Jaotatud", main = "tegevusala", emtak_version = "version"), sep = ";")
  n <- nrow(e)
  e[, rev := as.numeric(rev)][, main := main %in% "jah"]
  # long table: revenue by activity (EMTAK code) per report
  a <- e[!is.na(emtak_code), .(revenue = sum_na(rev), main = any(main)), by = .(join_id, emtak_code, emtak_version)]
  saveRDS(a, file.path(out, "activities.rds")); rm(a)
  setorder(e, join_id, -main, -rev, na.last = TRUE)
  e <- unique(e, by = "join_id")[, .(join_id, emtak_code, emtak_version)]
  saveRDS(e, file.path(out, "sectors.rds")); note("emtak", f, n)
}

# ---- revenue by country -> export share ---------------------------------------
f <- find_file(raw, "^3\\.myygitulu_geograafiline.*\\.(zip|csv)$")
if (need("geo", f)) {
  g <- read_src(f, c(report_id = "^report_id$", country = "Riigi", v = "piirkondade"), sep = ";")
  n <- nrow(g)
  g[, `:=`(country = trimws(gsub("^u?[\"']+|[\"']+$", "", country)), v = as.numeric(v))]
  # long table: revenue by country per report (Estonian names; mapped to ISO codes in lib/build.R)
  saveRDS(g[!is.na(country), .(revenue = sum_na(v)), by = .(report_id, country)], file.path(out, "geo.rds"))
  g <- g[, .(total = sum(v, na.rm = TRUE), abroad = sum(v[country != "Eesti"], na.rm = TRUE)), by = report_id]
  g <- g[, .(report_id, export_share = fifelse(total > 0, abroad / total, NA_real_))]
  g[export_share < 0 | export_share > 1, export_share := NA_real_]   # negative correction rows make the share meaningless
  saveRDS(g, file.path(out, "exports.rds")); note("geo", f, n)
}

# ---- key indicators, one file per report year ----------------------------------
el_years <- unique(sub("^4\\.(\\d{4}).*", "\\1", list.files(raw, "^4\\.\\d{4}_aruannete_elemendid.*\\.(zip|csv)$")))
for (y in el_years) {
  f <- find_file(raw, paste0("^4\\.", y, "_aruannete_elemendid.*\\.(zip|csv)$"))
  x <- read_src(f, c(join_id = "^report_id$", tbl = "^tabel$", label = "label", el = "nimetus", v = "vaartus"), sep = ";")
  n <- nrow(x)
  # PDF rows carry only the Estonian label, and their element name is an empty string (not NA).
  # They fill only what the structured tables lack (priority 4); "... Konsolideeritud" labels are ignored.
  x[(is.na(el) | el == "") & tbl == "PDF", el := unname(PDF_LABELS[trimws(label)])]
  x <- x[el %in% ELEMENTS]
  x[, `:=`(v = as.numeric(v), p = fcase(tbl == "PDF", 4L, grepl("jaotamise|katmise", tbl), 3L, grepl("^Likvid|ppbilanss", tbl), 2L, default = 1L))]
  setorder(x, join_id, el, p)
  x <- dcast(unique(x, by = c("join_id", "el")), join_id ~ el, value.var = "v")
  for (j in setdiff(ELEMENTS, names(x))) set(x, j = j, value = NA_real_)
  setcolorder(x, c("join_id", ELEMENTS))
  saveRDS(x, file.path(out, paste0("elements_", y, ".rds"))); note(paste0("elements_", y), f, n)
  say("elements %s: %d reports", y, nrow(x)); rm(x); invisible(gc())
}
if (!PARTIAL && !length(list.files(out, "^elements_"))) fail("no key-indicator files in %s", raw)

# ---- EMTA taxes, turnover and employees ----------------------------------------
read_emta <- function(f) {
  x <- read_src(f, sep = ",")
  if (ncol(x) != 23 || !grepl("Andmete seis|Data date", names(x)[1]) || !grepl("Registrikood|Registry code", names(x)[2]) ||
      !grepl("Riiklikud|State taxes", names(x)[8]) || !grepl("Töötajate|employees", names(x)[23]))
    fail("%s: unexpected EMTA layout", basename(f))
  setnames(x, 1:7, c("data_date", "reg_code", "name", "type_raw", "county_raw", "activity", "year"))
  q <- function(k) names(x)[k + 0:3]
  l <- melt(x, id.vars = 1:7, measure.vars = list(q(8), q(12), q(16), q(20)), variable.name = "quarter",
            value.name = c("tax_total", "tax_labour", "tax_turnover", "tax_employees"))
  l[, `:=`(quarter = as.integer(quarter), year = as.integer(year), data_date = as_date_ee(data_date))]
  for (j in c("tax_total", "tax_labour", "tax_turnover", "tax_employees")) set(l, j = j, value = as.numeric(l[[j]]))
  l[, taxpayer_type := unname(TAXPAYER_EN[type_raw])]
  if (anyNA(l$taxpayer_type)) fail("%s: unknown taxpayer types: %s", basename(f), paste(unique(l[is.na(taxpayer_type), type_raw]), collapse = ", "))
  l <- l[taxpayer_type != "FIE"]                                      # no sole proprietors (persons)
  l <- l[taxpayer_type != "non-resident" | (grepl("^\\d{8}$", reg_code) & reg_code %in% rik_codes)]
  l <- l[!(is.na(tax_total) & is.na(tax_labour) & is.na(tax_turnover) & is.na(tax_employees))]
  l[, `:=`(county = trimws(sub("\\(.*$", "", county_raw)), activity_section = section_from_et(toupper(trimws(activity))))]
  if (l[!is.na(activity) & is.na(activity_section), .N]) say("EMTA: unmapped activity names: %s", paste(head(unique(l[!is.na(activity) & is.na(activity_section), activity]), 5), collapse = " | "))
  l[, c("type_raw", "county_raw", "activity") := NULL]
  l
}
fe <- c(emta_current = find_file(raw, "(tasutud_maksud_kaesolev_aasta|emta_current).*\\.csv$"),
        emta_prior = find_file(raw, "(tasutud_maksud_varasemad_aastad|emta_prior).*\\.csv$"))
fe <- fe[vapply(names(fe), function(k) need(k, fe[[k]]), TRUE)]
if (length(fe)) {
  t <- rbindlist(lapply(names(fe), function(k) { l <- read_emta(fe[[k]]); note(k, fe[[k]], nrow(l)); l }))
  d <- t[, .N, by = .(reg_code, year, quarter)][N > 1]
  if (nrow(d) > 100) fail("EMTA: %d duplicate (code, year, quarter) keys", nrow(d))
  t <- unique(t, by = c("reg_code", "year", "quarter"))
  saveRDS(t, file.path(out, "taxes.rds"))
  say("EMTA: %d firm-quarters, years %s, data date %s", nrow(t), paste(range(t$year), collapse = "-"), paste(unique(t$data_date), collapse = " "))
}

fwrite(rbindlist(meta), file.path(out, "meta.csv"))
say("clean %s done: %s", SNAP, paste(rbindlist(meta)$kind, collapse = " "))
