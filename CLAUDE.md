# CLAUDE.md: `eefirms`, Estonian firm data for student theses

## 0. Read this first

**Maintainer:** Renee, Assistant Professor at Estonian Business School (EBS).
Talk to Renee in Estonian and keep your messages short and concrete. Write everything in the repository (code, docs, messages, commits) in English.

**Users:** bachelor's and master's students with **no programming experience**. They use R + RStudio on their own Windows/macOS laptops, and some use low-memory cloud setups. Typical use: a firm-level fixed-effects panel regression for a thesis.

**Goal:** an English-language R package, `eefirms`, that gives students Estonian firm-level data as ready-to-use data frames for panel regressions. The data come from e-Business Register annual reports and Tax and Customs Board tax data.

**Non-negotiables**
1. Works flawlessly for non-programmers: no cryptic errors, no flooded console, no surprises.
2. Students install it with one line, without Rtools or a GitHub token.
3. Every student-facing function is tiny and works with zero or one argument.
4. Survivorship bias is handled and clearly disclosed (Section 3).
5. Students never receive broken data. All fragile work runs in a monitored pipeline, and if it fails, students keep the last good data.

**README.md is the contract.** It is written for students and describes exactly how the package must behave. Make it true. If something in it turns out to be impossible or unwise, stop and ask Renee before you change the behaviour or the README.

**Placeholders:** all filled in (contact in README is renee.pesor@ebs.ee). (GitHub user is `Renkzzz`; package name `eefirms` confirmed; repo at `C:\Users\renee.pesor\eefirms`; `archive_start` = 2025-04-10, the oldest basic-data snapshot, written in README as "10 April 2025".) Also replace the download-time estimate in README with the measured time.

**Ask Renee before:**
- choosing the final package name (default `eefirms`; check that it is free on CRAN and GitHub);
- choosing the GitHub account or organisation (personal vs EBS);
- starting the backfill: ask where her older raw RIK/EMTA downloads are (Section 3);
- changing any behaviour described in README.

**Reuse:** Renee already has an R pipeline that downloads RIK open data. It uses parallel downloads with `future.apply`, `data.table::fread` parsing, `make.names()` normalisation, regex-tolerant column matching for Estonian character variants, and logic for keeping deleted companies. Ask where it is and reuse its proven parts.

## 1. Architecture

```
RIK + EMTA open data ──► data pipeline (GitHub Actions, monthly)
                         discover links → download → clean → ARCHIVE MERGE → validate
                                                                │ only if every check passes
                                                                ▼
                         GitHub Release "data-YYYY-MM-DD" (.rds files) + manifest.csv on branch `data`
                                                                │
student's R ◄── eefirms (thin): read manifest → download the needed files → cache → return a tibble
```

- **The pipeline** (`data-pipeline/`, excluded from the package build via `.Rbuildignore`) does all the complex work: finding links, parsing, harmonising, the survivorship archive, derived variables and validation.
- **The package** stays thin. It downloads prepared files, caches them, filters them and returns them. Less code means fewer bugs on student machines.
- Never commit data to the git repository. Data live only in releases.

## 2. Data sources (verify every statement in Phase 0)

### 2.1 RIK e-Business Register open data (licence CC BY 4.0)
Page: https://avaandmed.ariregister.rik.ee/et/avaandmete-allalaadimine (English: `/en/downloading-open-data`)

| Dataset | Use | Notes |
|---|---|---|
| Basic data (`lihtandmed`): CSV, with a Parquet version also linked; updated daily | firm list, legal form, status, first registration date, address → county | defines who is "in the register" at each snapshot |
| Annual reports 1, general data (`1.aruannete_yldandmed_kuni_<DDMMYYYY>…zip`) | period, submission date, report category (size class), audit status | key `aruande_id` |
| Annual reports 2, revenue by EMTAK (`2.EMTAK_myygitulu_…zip`) | main sector per firm-year (the code with the largest revenue share) | companies only |
| Annual reports 3, revenue by region (`3.myygitulu_geograafiline_…zip`) | `export_share` (revenue outside Estonia / total), if clean | only firms that filled in this annex |
| Annual reports 4, key indicators, one file per year (`4.<YEAR>_aruannete_elemendid_kuni_<DDMMYYYY>.zip`), 2019–2025 | financial variables | main period only; non-consolidated |

Annual-report files are refreshed monthly. The key indicators are:
- cash, current assets, non-current assets, total assets;
- current liabilities, non-current liabilities, equity, retained earnings;
- revenue (companies) or income from business (non-companies);
- labour costs, depreciation and impairment;
- operating profit, profit before tax, profit for the year;
- FTE employees.

Facts that drive the design:
- **Never hard-code URLs.** File names contain a cut-off date (`kuni_31102026`) that changes every month. Find the links by parsing the download page and matching patterns.
- **Deleted firms disappear.** Open data contain only entities that are registered, in liquidation or in bankruptcy (see Section 3).
- Downloading requires accepting licence terms. Check whether the direct links work without an interactive step.
- Since 1 Nov 2024 the files contain no personal ID codes. **Never publish person-level data.** Since 1.1.0 (Renee's decision, Dec 2026) the register JSON files are used (`03b_register.R`): shareholders, persons on and off the register card are read only to count them (number of owners and board members, foreign, legal-entity and public shares). Only owners and pledgees that are legal entities are named. The person files are never stored in clean files or published, not even in the raw release. Beneficial owners (`kasusaajad`) are not used.

### 2.2 EMTA (Tax and Customs Board) open data: "Tasutud maksud, käive ja töötajate arv"
Page: https://www.emta.ee/ariklient/amet-uudised-ja-kontakt/uudised-pressiinfo-statistika/statistika-ja-avaandmed

- There are two CSV files: one for the current and previous year, one for 2022–2024. The links are Nextcloud shares with random tokens (`ncfailid.emta.ee/s/<token>/download/<file>`), so find them on the page.
- New data are released quarterly, on the 10th of the month after each quarter.
- For each taxpayer and quarter: state taxes paid, labour taxes, VAT-declared turnover (VAT return rows 1–3) and the number of employees on the last day of the quarter.
- Caveats to document:
  - The turnover window is shifted: the 10 April release covers December–February.
  - Deleted legal entities are excluded.
  - Blank is not the same as zero.
  - Refunds larger than taxes paid are shown as 0.
  - Codes starting with a letter belong to non-residents.
  - Turnover differs from annual-report revenue, and average wages cannot be computed from these data.
- **Exclude sole proprietors (FIE) and anything person-level.** This avoids GDPR issues, and theses do not need these data.
- Optional backfill: look for older quarterly files (2017–2021), for example on avaandmed.eesti.ee or in the Wayback Machine.

### 2.3 Sector classification change
EMTAK 2025 (= NACE Rev. 2.1) replaced EMTAK 2008 on 1 Jan 2025. It has 22 sections (A–V) instead of 21, and some section letters moved. Records may use either version.
- Keep the raw `emtak_code` and `emtak_version`.
- Give every year one consistent `sector` (letters A–U, NACE Rev. 2 / EMTAK 2008) and an English `sector_name`.
- Map 2025 codes with the official correspondence: Eurostat's NACE Rev. 2 ↔ Rev. 2.1 table, or RIK's EMTAK search, which shows 2008 ↔ 2025.
- If a mapping is ambiguous, use the firm's own most recent pre-2025 code. Document the rule.

## 3. Survivorship bias: the archive (core feature)

**Problem.** RIK basic data and EMTA publish only firms that exist today. Phase 0 (see `data-pipeline/SOURCES.md`) showed that RIK annual-report files *keep* deleted firms' reports, with `staatus = "Kustutatud"`. What disappears is the firm's basic data (name, county, founding date), the deletion date, and (slowly) its EMTA rows. Without the archive, a panel would lack exit dates and firm attributes for exits, and firm exit could not be studied. RIK could also change its practice at any time.

**Solution: a cumulative, append-only archive.** Every monthly run is a snapshot, and the archive keeps everything it has ever seen.

Rules:
1. **Keep the raw files.** Store the raw source files of every run in a release `raw-YYYY-MM-DD`. This preserves provenance and lets you rebuild everything if the cleaning logic changes. Keep these monthly for 12 months, then quarterly.
2. **Never drop a record.** Master tables are cumulative, keyed by `reg_code` (firms), `aruande_id` (reports) and `reg_code × year × quarter` (taxes). Each record has `first_seen` and `last_seen` (snapshot dates).
3. **Mark deleted firms instead of removing them.** When a firm is missing from the basic data:
   - keep it and its last known attributes;
   - set `in_register = FALSE` and `status = "deleted"`;
   - set `deleted_date` to the date of the first snapshot where it is missing (approximate, ±1 month).

   A firm whose latest report has `staatus = "Kustutatud"` but which no snapshot ever listed (deleted before `archive_start`) gets `in_register = FALSE`, `deleted_date = NA` and `exit_year = NA`.
4. **Handle restorations.** If a firm reappears in the register, set `in_register = TRUE`, clear `deleted_date` and log the event.
5. **Repeat reports.** Keep every corrected or repeat report in the archive. Student tables use the latest submission per firm and period.
6. **Revised tax rows.** If a later file revises a tax row, keep the latest value and set `revised = TRUE`.
7. **Safety valve.** FAIL the run and publish nothing if either of these happens:
   - more firms disappear in one run than about 3× the normal monthly deletion rate (measure that rate in Phase 0);
   - any table shrinks by more than 10 %.

   A broken source file must never mark thousands of firms as deleted.
8. **Backfill before the first public release.** Ingest Renee's older raw downloads, and any older files found online, from oldest to newest, so the archive starts as early as possible. Store `archive_start` (the oldest snapshot date) in the manifest.
9. **Disclose the limit.** Firms deleted before `archive_start` keep their annual reports, but they have no `exit_year`, and `name`, `county` and `founded` may be missing. Tax data of deleted firms may be incomplete. Say so in four places: a note once per session, `?survivorship`, README and `ee_cite()`.
10. **Bonus for research.** Add `exit_year` (the year of `deleted_date`, NA if the firm is alive) so students can study firm exit and survival.

## 4. Pipeline (`data-pipeline/`)

The scripts run in this order. Each one must be idempotent and run both locally and in CI:
1. `01_discover_links.R`
2. `02_download.R` (3 retries; check size > 0 and md5)
3. `03_clean.R`
4. `04_archive_merge.R`
5. `05_validate.R`
6. `06_build_and_publish.R`

Cleaning and variables:
- `data-pipeline/variables.csv` is the single source of truth for column names. It holds the source name or pattern, the English name, label, unit, source and notes. `ee_variables()`, the help pages and the README table must all match it.
- Cleaning rules:
  - `reg_code` is an 8-digit character string, and amounts are numeric EUR.
  - `year` is the calendar year in which the financial year ends, and `months` is the length of the financial period.
  - Keep one row per firm-year, using the latest submission.
- Compute derived variables **here**, not in the package (see 5.2).
- The pipeline may use extra packages (`data.table`, `xml2`/`rvest`, `nanoparquet` or `arrow`, `jsonlite`, `future.apply`). They are not package dependencies.

Outputs are the assets of release `data-YYYY-MM-DD`, saved as `.rds` with `compress = "xz"`:
- `panel_<year>.rds`: firm-year panel for all entity types, with all variables from 5.2
- `firms.rds`: one row per firm ever seen
- `taxes_<year>.rds`: firm-quarter EMTA data, legal entities only
- `variables.csv`: the data dictionary
- master tables (`master_*.parquet`), which the next run reads

Then commit `manifest.csv` to branch `data`. It lists, per file: table, year, file URL, md5 and number of rows, plus `data_version` and `archive_start`. The package reads it from
`https://raw.githubusercontent.com/Renkzzz/eefirms/data/manifest.csv`.

Validation (`05`). If any check fails, nothing is released:
- All expected sources are found and parsed, and the required columns are present.
- Keys are unique: `(reg_code, year)` in the panel and `(reg_code, year, quarter)` in taxes.
- Row counts and NA shares stay within thresholds compared with the previous release.
- Values are plausible: assets ≥ 0, employees ≥ 0, years in the expected range.
- Five spot-check firms (for example Telia Eesti AS, Eesti Energia AS, Bolt Technology OÜ) are unchanged from the previous release unless a new report arrived.

## 5. Package (student side)

### 5.1 Functions (seven student-facing since 1.2.0)

Since 1.2.0 (Renee's decision, Dec 2026) there are three kinds of tables, kept apart: the **panel**
(`ee_panel()`, history, one row per firm-year), the **firm today** (`ee_firms()` at the data version,
`ee_contacts()` live from RIK) and **details** with several rows per firm (`ee_details(type)`). Firm-today
columns are never put into the panel; students merge them by `reg_code` (help page `?ee_join`, which
names the tables `d0`, `f0`, `e0`, `c0`, `d1`). The 1.0/1.1 functions `ee_taxes()`, `ee_exports()`,
`ee_activities()`, `ee_owners()`, `ee_events()` and `ee_pledges()` stay exported for old code but are
hidden from the index (`?older-names`) and README.

| Function | Returns |
|---|---|
| `ee_panel(years = NULL, sector = NULL, all_entities = FALSE)` | The firm-year panel (5.2). By default only business companies (OÜ, AS, TÜ, UÜ, tulundusühistu, SE, SCE, and FIL = branch of a foreign company; codes in the report file: OÜ, AS, TÜ, UÜ, TÜH, SE, SCE, FIL). `all_entities = TRUE` adds non-profits, foundations, apartment associations and public bodies. |
| `ee_firms(search = NULL)` | One row per firm ever seen. `search` is part of the name (case- and accent-insensitive) or a registry code. |
| `ee_contacts()` | Today's e-mail, mobile, phone and website per firm (no FIE). Downloads RIK's `yldandmed.json.zip` (~220 MB) on the student's computer, reads it with base R (no JSON package), caches the result for the day in `<cache>/contacts/`. Contact data are never stored in releases or on GitHub. |
| `ee_details(type = NULL, years = NULL)` | `"taxes"`, `"exports"`, `"activities"`, `"owners"`, `"events"`, `"pledges"`; no type prints the list. |
| `ee_variables()` | Prints the full data dictionary (all rows) and returns it invisibly. |
| `ee_save(data, file)` | Writes `.xlsx` (via writexl) or `.csv` (UTF-8), chosen by the file extension, and prints the full path. If the data have more rows than Excel allows (1,048,575 data rows), stop and suggest fewer years, a sector filter or `.csv`. |
| `ee_cite()` | Citation text: package, data version, `archive_start`, and attribution for RIK (CC BY 4.0) and EMTA. |

Check inputs and give helpful messages. For an unknown year, list the available years. For an unknown sector, list the valid letters with their names.

### 5.2 `ee_panel()` columns
One row per `reg_code` × `year`, sorted.
- **IDs and firm:** `reg_code` (chr), `year` (int), `name`, `legal_form`, `county`, `sector`, `sector_name`, `founded` (Date), `firm_age`, `in_register` (lgl), `deleted_date` (Date), `exit_year`
- **Annual report (EUR):** `revenue`, `assets`, `current_assets`, `cash`, `equity`, `current_liabilities`, `noncurrent_liabilities`, `labour_costs`, `depreciation`, `operating_profit`, `net_profit`, `profit_before_tax`, `employees` (FTE), `size_class`, `audited`, `months`, `export_share` (if available)
- **Tax office, yearly totals (2022 onwards):** `tax_total`, `tax_labour` and `tax_turnover` (sums of quarters); `tax_employees` (mean of the quarter-end counts)
- **Derived variables.** Each is NA when its denominator is ≤ 0 or missing.

  | Variable | Definition |
  |---|---|
  | `log_assets`, `log_revenue` | natural logs |
  | `roa` | net_profit / assets |
  | `roe` | net_profit / equity |
  | `leverage` | (current + non-current liabilities) / assets; fallback (assets − equity) / assets |
  | `current_ratio` | current_assets / current_liabilities |
  | `profit_margin` | net_profit / revenue |
  | `ebitda` | operating_profit + depreciation |
  | `labour_productivity` | revenue / employees |
  | `revenue_growth` | revenue / previous-year revenue − 1 (consecutive years only) |

### 5.3 Behaviour
- **Downloads and cache:**
  - Download only the files needed, and cache them in `tools::R_user_dir("eefirms", "cache")` per `data_version`.
  - Verify md5 and re-download corrupt files.
  - Check the manifest at most once per session.
- **Offline:**
  - With a cache, use the cached data and show a short message.
  - With no cache and no internet, give a plain-English error that says what to do.
- **Messages:**
  - The first download prints one line with the size and "this happens only once"; after that, stay silent.
  - Once per session, show a two-line survivorship note that points to `?survivorship`.
  - `options(eefirms.quiet = TRUE)` silences all messages.
- **Version pinning:** `options(eefirms.version = "YYYY-MM-DD")` loads an older data release, so results can be reproduced. Mention it in README and `ee_cite()`.
- **Output:**
  - Return tibbles, so printing never floods the console.
  - Raise `options(timeout)` locally during downloads.
  - Never show a raw HTTP/curl error alone. Always add one sentence explaining it and the next step.

### 5.4 Technical rules
- **Dependencies:**
  - `Depends: R (>= 4.2)`. R 4.2 is UTF-8 on Windows, so õ, ä, ö and ü display correctly.
  - `Imports:` only `tibble` and `writexl`; use base R for everything else.
  - `Suggests:` `fixest`, `plm`, `testthat`.
- **CRAN-ready:**
  - No compiled code.
  - Write only to the cache directory or `tempdir()`.
  - No internet use in examples or tests on CRAN (use `\donttest{}`, `skip_on_cran()`, `skip_if_offline()`).
- **Documentation:** roxygen2 with markdown, short and in plain English. Each page says what you get, explains the arguments and gives one example. Add the topics `?eefirms` and `?survivorship`.
- **Tests:** testthat 3e. Use small fixture files in `tests/testthat/fixtures/` so tests run offline, and add one online end-to-end test.
- **Style:** base R inside the package, snake_case, short functions (about 40 lines at most).

## 6. Repository layout
```
eefirms/
├── CLAUDE.md, README.md, NEWS.md, DESCRIPTION, NAMESPACE, LICENSE (MIT)
├── R/                     # exported functions + small internal helpers
├── man/                   # generated by roxygen2
├── tests/testthat/        # offline tests + fixtures
├── inst/CITATION
├── data-pipeline/         # maintainer-only, listed in .Rbuildignore
│   ├── 01_discover_links.R … 06_build_and_publish.R
│   ├── variables.csv
│   └── SOURCES.md         # findings from Phase 0
└── .github/workflows/
    ├── R-CMD-check.yaml   # on push/PR: Windows, macOS, Linux; R release + oldrel-1
    ├── update-data.yaml   # monthly cron + manual run; publishes only if validation passes
    └── smoke-test.yaml    # weekly: install from r-universe exactly as README says, run every README code block
```

## 7. CI and distribution
- **`update-data.yaml`:**
  - Runs on the 12th of each month, after EMTA's release on the 10th; adjust once Phase 0 shows when RIK refreshes its monthly files. Also allow manual runs (`workflow_dispatch`).
  - Needs `permissions: contents: write`.
  - If a run fails, GitHub emails Renee.
  - The monthly commit to branch `data` also keeps the schedule alive. GitHub disables scheduled workflows in public repositories after 60 days without activity.
- **Licences:** a public GitHub repository with MIT-licensed code. Put data attribution in README, `ee_cite()` and the release notes.
- **r-universe:** create a repo `Renkzzz.r-universe.dev` with `packages.json` and install the r-universe GitHub app. This builds Windows and macOS binaries. The student install line (keep it identical in README):
  `install.packages("eefirms", repos = c("https://Renkzzz.r-universe.dev", "https://cloud.r-project.org"))`
- **CRAN:** optional, later.

## 8. Work plan
After each phase, stop and report to Renee in Estonian, briefly.

0. **Explore the sources.** Download everything once. Write `data-pipeline/SOURCES.md` covering files, columns, encodings, separators, row counts, years, sizes and oddities. Answer these questions:
   - Do direct links work without accepting the licence interactively?
   - Are the key-indicator files long or wide, and what are the element names?
   - Do the annual-report files contain deleted firms?
   - How are repeat reports represented?
   - What is the EMTA layout and encoding, and how are FIEs flagged?
   - Which EMTAK version does each record use?
   - What is the normal monthly deletion rate?
1. **Pipeline and archive:** run them locally end to end, including the backfill.
2. **Package:** functions, docs, tests.
3. **GitHub:** repository, workflows, r-universe, first data release.
4. **Student acceptance test:** run the checks below, fix any friction, tag `v1.0.0`.

## 9. Definition of done
- On a fresh Windows laptop with only R and RStudio, the README install line, `ee_panel()`, the `feols` example and `ee_save()` work with zero edits.
- The first `ee_panel()` takes under 2 minutes on normal broadband and under 10 seconds afterwards. It works offline after the first download.
- The default `ee_panel()` runs comfortably on an 8 GB laptop, and a single year works within 1 GB RAM.
- `R CMD check --as-cran` gives 0 errors, 0 warnings and 0 notes on Windows, macOS and Linux.
- Every README code block runs exactly as written (checked by the weekly smoke test).
- Keys are unique, and values for the spot-check firms match the e-Business Register website.
- It is demonstrated that a failed validation publishes nothing and students keep the previous data.
