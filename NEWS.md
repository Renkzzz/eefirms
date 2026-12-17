# eefirms 1.2.2

* New help page `?ee_sampling`: how to build a sampling frame (active
  companies with industry, size and e-mail) and draw nine kinds of survey
  samples with base R: simple random, systematic, stratified (also by industry
  and size, with weights), cluster, quota, purposive, snowball,
  self-selection and convenience samples, and how to compare who answered
  with the frame.
* README: how to cite eefirms in the text of a thesis and as BibTeX.
* Prepared for CRAN.

# eefirms 1.2.1

* `ee_contacts()` reads the register file about four times faster: the first
  call of the day now takes about 2-5 minutes instead of 5-10.

# eefirms 1.2.0

* Fewer functions, three kinds of tables: `ee_panel()` (one row per company
  and year), `ee_firms()` (companies today, one row per company) and the new
  `ee_details("...")` for the tables with several rows per company (taxes,
  exports, activities, owners, events, pledges). `ee_details()` with no type
  lists them.
* New `ee_contacts()`: today's e-mail, mobile, phone and website of every
  company, read straight from the e-Business Register on the student's
  computer (about 220 MB, once a day). eefirms does not store contact data.
* New help page `?ee_join` with step-by-step examples of adding the other
  tables to the panel (`d0`, `d1`, ...) without duplicating rows.
* `ee_taxes()`, `ee_exports()`, `ee_activities()`, `ee_owners()`,
  `ee_events()` and `ee_pledges()` still work, so older code keeps running;
  they are no longer listed in the help index or the README.
* README and help examples call the main table `d0`.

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
