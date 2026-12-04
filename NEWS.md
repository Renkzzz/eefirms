# eefirms 1.1.0

* Five new functions give the rest of what the e-Business Register publishes:
  `ee_exports()` (revenue by country), `ee_activities()` (revenue by field of
  activity), `ee_owners()` (owners that are legal entities), `ee_events()`
  (register history: founding, amendments, mergers, divisions, bankruptcy,
  name, address and capital changes) and `ee_pledges()` (commercial pledges).
* `ee_panel()` has new columns: `export_eu_share`, `export_non_eu_share`,
  `export_countries`, `main_export_country`, `issued_capital`, `total_income`,
  `audit_type`, `audit_opinion`, `going_concern`, `auditor_code`,
  `auditor_name` and `submitted`.
* `ee_firms()` has new columns: municipality, VAT number, website, register
  page, share capital, financial-year end, declared activity, liquidation and
  bankruptcy dates, owner counts and shares (foreign, legal-entity, public),
  parent company, board size and pledges.
* People who own or manage companies are never named; they are only counted.
* Older data versions (pinned with `options(eefirms.version)`) do not have the
  new tables and say so.

# eefirms 1.0.0

* First public release. Install from r-universe with the line in README.
* `ee_save()` says when saving a large table will take a while.
* The data dictionary (`ee_variables()`) explains why profit and equity are
  empty for companies that file their annual report only as a PDF, and what
  "revenue" means for banks.
* README: the full table is saved as `.csv` (it has more rows than Excel
  allows), and the first download time is measured (about a minute).

# eefirms 0.9.0

* First version: `ee_panel()`, `ee_firms()`, `ee_taxes()`, `ee_variables()`,
  `ee_save()` and `ee_cite()`.
* Data from e-Business Register annual reports (2019 onwards) and Tax and
  Customs Board quarterly data (2022 onwards), updated monthly, with an archive
  that keeps closed companies (archive start 10 April 2025).
