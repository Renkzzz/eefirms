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
