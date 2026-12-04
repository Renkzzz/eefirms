# Builds the small synthetic fixture release used by the offline tests. Not run by the tests.
# Run from the package root:  Rscript tests/testthat/fixtures/make_fixtures.R
# Two data versions: 2026-01-05 (latest) and 2025-12-05 (older, for version pinning).
# Files are stored like the real release: plain data.frames, low-cardinality text as factors, gzip.
vars <- read.csv("data-pipeline/variables.csv", colClasses = "character")
out <- "tests/testthat/fixtures"

empty_col <- function(type, n) switch(type, character = rep(NA_character_, n), integer = rep(NA_integer_, n),
  numeric = rep(NA_real_, n), logical = rep(NA, n), Date = as.Date(rep(NA_character_, n)))

frame <- function(table, values) {
  v <- vars[vars$table == table, ]
  n <- length(values[[1]])
  cols <- lapply(seq_len(nrow(v)), function(i) {
    x <- values[[v$name[i]]]
    if (is.null(x)) empty_col(v$type[i], n) else x
  })
  stats::setNames(as.data.frame(cols, stringsAsFactors = FALSE), v$name)
}

save_df <- function(x, f) {
  for (j in names(x)) if (is.character(x[[j]]) && !j %in% c("reg_code", "name")) x[[j]] <- factor(x[[j]])
  saveRDS(x, f, compress = TRUE)
}

firms <- frame("firms", list(
  reg_code = c("10000001", "10000002", "10000003", "80000004", "10000005", "10000006"),
  name = c("Õnne Pagar OÜ", "Tallinna Ehitus AS", "Suletud Kaubandus OÜ", "Spordiklubi Kalev MTÜ",
           NA, "Pärnu Kala OÜ"),
  legal_form = c("OÜ", "AS", "OÜ", "MTÜ", "OÜ", "OÜ"),
  business = c(TRUE, TRUE, TRUE, FALSE, TRUE, TRUE),
  county = c("Harju", "Harju", "Tartu", "Harju", NA, "Pärnu"),
  founded = as.Date(c("2010-03-01", "1995-06-15", "2015-01-20", "2001-09-09", NA, "2019-11-30")),
  sector = c("C", "F", "G", "R", "G", "C"),
  in_register = c(TRUE, TRUE, FALSE, TRUE, FALSE, TRUE),
  status = c("registered", "registered", "deleted", "registered", "deleted", "registered"),
  deleted_date = as.Date(c(NA, NA, "2025-07-12", NA, NA, NA)),
  exit_year = c(NA, NA, 2025L, NA, NA, NA),
  first_seen = as.Date("2025-04-10"), last_seen = as.Date(c(rep("2026-01-05", 2), "2025-06-12", "2026-01-05", NA, "2026-01-05"))))
firms$first_seen[5] <- NA
sn <- c(C = "Manufacturing", F = "Construction", G = "Wholesale and retail trade; repair of motor vehicles",
        R = "Arts, entertainment and recreation")
firms$sector_name <- unname(sn[firms$sector])

panel_year <- function(y, scale = 1) {
  f <- firms[firms$reg_code != if (y == 2023) "10000003" else "", ]
  n <- nrow(f)
  rev <- scale * c(500000, 2e6, 80000, 20000, 1000, 300000)[match(f$reg_code, firms$reg_code)] * (1 + (y - 2022) / 10)
  assets <- rev * 0.8
  p <- frame("panel", list(reg_code = f$reg_code, year = rep(as.integer(y), n), name = f$name,
    legal_form = f$legal_form, business = f$business, county = f$county, sector = f$sector,
    sector_name = f$sector_name, emtak_code = c(C = "10711", F = "41201", G = "46901", R = "93121")[f$sector],
    emtak_version = "EMTAK 2008", founded = f$founded, firm_age = as.integer(y - as.integer(format(f$founded, "%Y"))),
    in_register = f$in_register, status = f$status, deleted_date = f$deleted_date, exit_year = f$exit_year,
    revenue = rev, assets = assets, equity = assets * 0.4, net_profit = rev * 0.05, employees = round(rev / 50000, 1),
    months = rep(12L, n), audited = rev > 1e6))
  p$roa <- p$net_profit / p$assets
  p$log_assets <- log(p$assets)
  p$leverage <- 0.6
  p
}

taxes_2023 <- frame("taxes", list(reg_code = rep(c("10000001", "10000002", "10000006"), each = 4),
  year = rep(2023L, 12), quarter = rep(1:4, 3),
  name = rep(c("ÕNNE PAGAR OÜ", "TALLINNA EHITUS AS", "PÄRNU KALA OÜ"), each = 4),
  taxpayer_type = "company", tax_total = c(1:12) * 1000, tax_labour = c(1:12) * 600,
  tax_turnover = c(1:12) * 10000, tax_employees = c(5, 5, 6, 6, 20, 21, 22, 22, 3, 3, 3, NA),
  revised = FALSE, data_date = as.Date("2025-10-10")))

exports_year <- function(y) frame("exports", list(
  reg_code = c("10000001", "10000001", "10000001", "10000002", "10000002"), year = rep(as.integer(y), 5),
  country_code = c("EE", "FI", NA, "EE", "US"), country = c("Estonia", "Finland", "Other EU countries", "Estonia", "United States"),
  eu = c(TRUE, TRUE, TRUE, TRUE, FALSE), revenue = c(300000, 150000, 50000, 1.9e6, 1e5), share = c(0.6, 0.3, 0.1, 0.95, 0.05)))
activities_2023 <- frame("activities", list(
  reg_code = c("10000001", "10000001", "10000002"), year = rep(2023L, 3), emtak_code = c("10711", "47241", "41201"),
  emtak_version = "EMTAK 2008", sector = c("C", "G", "F"),
  sector_name = c("Manufacturing", "Wholesale and retail trade; repair of motor vehicles", "Construction"),
  main = c(TRUE, FALSE, TRUE), revenue = c(400000, 150000, 2.2e6), share = c(0.727, 0.273, 1)))
owners <- frame("owners", list(
  reg_code = c("10000001", "10000006", "10000006"), owner_code = c("10000002", "12345678", "FI1234567"),
  owner_name = c("Tallinna Ehitus AS", "Kala Grupp OÜ", "Kala Oy"), owner_country = c("EE", "EE", "FI"),
  role = "shareholder", share_pct = c(100, 60, 40), share_amount = c(2500, 1500, 1000), share_currency = "EUR",
  joint = FALSE, start_date = as.Date(c("2012-05-01", "2020-01-10", "2021-03-03")), current = c(TRUE, TRUE, FALSE),
  first_seen = as.Date("2026-01-05"), last_seen = as.Date(c("2026-01-05", "2026-01-05", "2026-01-05"))))
events <- frame("events", list(
  reg_code = c("10000001", "10000001", "10000002", "10000003", "10000003"),
  date = as.Date(c("2010-03-01", "2018-06-01", "2015-02-02", "2024-11-01", "2025-07-12")),
  kind = c("entry", "change", "entry", "entry", "archive"), event = c("first_entry", "name", "merger", "bankruptcy", "left_register"),
  detail = c("First entry in the register", "Õnne Pagar OÜ", "Second, constitutive merger entry (acquiring company)",
             "Declaration of bankruptcy", "First monthly snapshot without the company (approximate deletion date)")))
pledges <- frame("pledges", list(
  reg_code = c("10000002", "10000006"), pledge_id = c("101", "102"), pledge_no = c(1L, 1L), rank = c(1L, 1L),
  amount = c(500000, 80000), currency = "EUR", start_date = as.Date(c("2019-04-01", "2023-09-09")),
  pledgee_type = c("legal entity", "natural person"), pledgee_code = c("10060701", NA), pledgee_name = c("Swedbank AS", NA),
  pledgee_country = c("EE", NA), current = TRUE))

write_version <- function(v, scale, with_taxes) {
  d <- file.path(out, v)
  dir.create(d, recursive = TRUE, showWarnings = FALSE)
  save_df(panel_year(2022, scale), file.path(d, "panel_2022.rds"))
  save_df(panel_year(2023, scale), file.path(d, "panel_2023.rds"))
  save_df(firms, file.path(d, "firms.rds"))
  if (with_taxes) {   # the latest version also has the tables added in eefirms 1.1.0
    save_df(taxes_2023, file.path(d, "taxes_2023.rds"))
    save_df(exports_year(2022), file.path(d, "exports_2022.rds"))
    save_df(exports_year(2023), file.path(d, "exports_2023.rds"))
    save_df(activities_2023, file.path(d, "activities_2023.rds"))
    for (t in c("owners", "events", "pledges")) save_df(get(t), file.path(d, paste0(t, ".rds")))
  }
  files <- list.files(d, "\\.rds$")
  rows <- vapply(file.path(d, files), function(f) nrow(readRDS(f)), 1L)
  m <- data.frame(table = sub("(_\\d{4})?\\.rds$", "", files), year = suppressWarnings(as.integer(sub("\\D+_?(\\d{4})?\\.rds$", "\\1", files))),
    file = files, url = paste0("FIXTURE/", files), md5 = unname(tools::md5sum(file.path(d, files))),
    size = file.size(file.path(d, files)), rows = unname(rows), data_version = v, archive_start = "2025-04-10")
  write.csv(m, file.path(d, "manifest.csv"), row.names = FALSE, na = "")
}
write_version("2026-01-05", 1, TRUE)
write_version("2025-12-05", 0.5, FALSE)
