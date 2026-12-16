# Data sources: Phase 0 findings

Explored on 2026-12-03. The scripts are in `data-pipeline/phase0/`: `explore_rik.R`, `explore_snapshots.R` and `explore_emta_extra.R`. They read Renee's local snapshots (listed under "Backfill material" below).

## Summary answers

| Question | Answer |
|---|---|
| Do direct links work without accepting the licence interactively? | **Yes.** Plain HTTP GET on `/sites/default/files/...` returns the zip (200, `application/zip`). The page says "Avaandmete allalaadimise eelduseks on nõustumine litsentsitingimustega", but there is no technical gate. EMTA Nextcloud `/s/<token>/download/<file>` links also work directly. |
| Key-indicator files: long or wide? Element names? | **Long**: `report_id; tabel; elemendi_label; elemendi_nimetus; vaartus`. There are 47 distinct `elemendi_nimetus` values, the same set every year 2019–2025 (list below). |
| Do the annual-report files contain deleted firms? | **Yes, and they keep them.** The general data have `staatus = "Kustutatud"` on 131,855 reports from 45,591 firms that are not in today's basic data. Between the 31.08.2025 and 31.10.2026 files, **no firm-year and no firm disappeared** (0 of 1.40 M). |
| How are repeat reports represented? | **They replace the original in place.** There is always exactly one row per `registrikood × aruandeaasta`. A corrected report gets a new `report_id`, and the old id vanishes: 1,557 firm-years changed id between the two snapshots, and every one of them is still present. `taidetud_aruanne_report_id` (1,924 rows) is a different thing: for "vt PDF" reports it points to the filled-in data report, and EMTAK and elements hang under that id (`join_id = coalesce(taidetud, report_id)`, as in Renee's `02_d0_ariregister.R`). |
| EMTA layout, encoding, FIE flag? | UTF-8 without BOM, comma separator, quoted header. **Wide**: one row per taxpayer × year, with 4 quarter columns for each of 4 measures. FIEs are flagged with `Liik == "FIE"`. Some FIE codes are concatenated, e.g. `"10018768; 12110188"`, and every duplicate key belongs to an FIE. Non-residents: `Liik == "Mitteresident"`, codes `A000…` or 8 digits. |
| Which EMTAK version does each record use? | Reports for 2019–2023 use **EMTAK 2008** (0.1–1.6 % are EMTAK 2025). Reports for 2024–2025 use **EMTAK 2025** (678 of the 2024 reports are EMTAK 2008). The version is given per row in `emtak_version`. EMTA `Tegevusala` is an upper-case **section name** in EMTAK 2008 wording and has no code. |
| Normal monthly deletion rate? | **About 450–670 non-FIE entities per 30 days** disappear from the basic data (≈0.15 % of 358k). Measured across 5 snapshot pairs between 2025-04 and 2026-12. 3× ≈ **2,000 per 30 days** is the proposed safety-valve threshold, scaled by days between snapshots. Restorations happen: 4–20 per snapshot pair. |

## Consequence for the survivorship design (needs Renee's decision)

CLAUDE.md §3 and README assume that a deleted firm disappears **together with its past years**. For RIK annual reports the data say otherwise: the reports stay, with `staatus = "Kustutatud"`. Only these disappear:
- the firm's **basic data** (name, legal form in full, founding date, address and county), because `lihtandmed` lists only R/L/N entities;
- possibly **EMTA rows**: 21 codes from the July 2026 file were gone in October. Yet 16,634 legal-entity codes in the EMTA files belong to firms that RIK already marks `Kustutatud`, so EMTA's exclusion is slow or partial.

So the panel can contain deleted firms from as far back as 2019, even before `archive_start`. The archive is still needed for four things: names, county and founding date of deleted firms; `deleted_date`; revised tax rows; and protection if RIK ever changes this practice. For firms deleted before the first snapshot (2025-04-10), `in_register = FALSE` is known from the report status, but `deleted_date` and `exit_year` are unknown, and so are `name` and `county` unless an older snapshot has them.

## RIK e-Business Register

Page: `https://avaandmed.ariregister.rik.ee/et/avaandmete-allalaadimine`. Links are relative (`/sites/default/files/...`), and person-level files sit under `/sites/default/files/avaandmed/`. **There is no Parquet link on the page** (CLAUDE.md says there is), so use the CSV.

Refresh timing seen on 2026-12-03:
- Annual-report zips: `Last-Modified: 2026-11-09`. The inner CSVs are dated 2026-11-02, with cut-off `kuni_31102026`. So the files appear around the 2nd–9th of each month, with the previous month-end as the cut-off.
- `lihtandmed`: refreshed daily (inner file 05:01 today).
- The monthly run on the 12th suits both RIK and EMTA.

| File | Zip / CSV | Rows | Notes |
|---|---|---|---|
| `1.aruannete_yldandmed_kuni_<DDMMYYYY>_<n>.zip` | 20.8 / 257 MB | 1,687,349 reports | `;`, UTF-8 without BOM, all fields quoted. Columns: `report_id; taidetud_aruanne_report_id; registrikood; õiguslik vorm; staatus; aruandeaasta; kas konsolideeritud?; period_start; period_end; esitatud_kpv; kas auditeeritud?; valitud aruanne kategooria; minimaalne kategooria andmete alusel; auditi töövõtu liik; audiitori otsuse tüüp; modifikatsioon …(3); Audiitorettevõtja (AEV)`. Dates are `dd.mm.yyyy`. The zip suffix `_0` / `_1` varies. |
| `2.EMTAK_myygitulu_kuni_….zip` | 12.1 / 67 MB | 1,556,261 | `report_id; emtak; Jaotatud müügitulu; põhitegevusala (jah/ei); emtak_version`. `emtak` is read as an integer and loses its leading zeros (`6820`), so read it as character. |
| `3.myygitulu_geograafiline_kuni_….zip` | 4.3 / 18 MB | 661,945 rows, 301,565 reports | `report_id; Riigi nimetus; Müügitulu geograafiliste piirkondade lõikes`. Country names are Estonian, plus the residual rows "Müük Euroopa Liidu riikidele, muud" and "Müük väljaspool Euroopa Liidu riike, muud". |
| `4.<YEAR>_aruannete_elemendid_kuni_….zip` (2019–2025) | 18.6–23.7 / 254–320 MB each | 3.07–3.89 M rows, 211–258k reports | Long format. `vaartus` is like `"946.0"`. |
| `ettevotja_rekvisiidid__lihtandmed.csv.zip` | 18.7 / 98 MB | 382,250 | `;`, **UTF-8 with BOM**, unquoted. Includes 24,408 FIEs (exclude them). Status `R` 372,660, `L` 8,917, `N` 673; no deleted entities. County is the last part of `asukoha_ehak_tekstina`. |

**Year definition:** `aruandeaasta` equals `year(period_end)` in 97.7 % of reports. Where they differ, the financial year ends in a later calendar year than `aruandeaasta`: e.g. 01.04.2019–31.03.2020 is `aruandeaasta = 2019`. 25,359 firms have a non-calendar financial year. CLAUDE.md defines `year` as the year the financial year ends, so use `year(period_end)` and check for duplicates (two periods ending in the same calendar year, e.g. a short first year). The `months` distribution: 12 months for 1.55 M reports; 4–18 months for the rest (first and last years).

**Submission lag:** the median is 180 days after the period end; 90 % within 357 days; 99 % within 913 days. So the latest year is always incomplete (2025: 250k reports versus 259k for 2024).

**Header drift between snapshots:** the 2025 files had `aruandeaast` and `täidetud_aruuanne_report_id` (with a typo), and lacked the AEV column. Keep the regex column matching.

**Legal forms (report file, abbreviations):** OÜ 1.40 M, MTÜ 138k, KÜ 109k, AS 13.7k, UÜ 10.7k, TÜH 10.3k, SA 5.0k, TÜ 1.8k, FIL 1.4k, AMETÜ 1.0k, MPÜ 405, ERAK 77, SE 72, EMÜ 52, SCE 5. Business companies by default = OÜ, AS, TÜ, UÜ, TÜH (tulundusühistu), SE (and probably SCE and FIL; to be decided).

**Element names (47)**, with the number of reports using each in the 2025 file:
- Assets 247.6k
- CurrentAssets 246.1k
- AverageNumberOfEmployeesInFullTimeEquivalentUnits 245.0k
- LaborExpense 233.1k
- CashAndCashEquivalents 232.4k
- Equity 214.2k
- TotalAnnualPeriodProfitLoss 212.9k
- IssuedCapital 211.9k
- TotalProfitLossBeforeTax 210.2k
- TotalProfitLoss (Ärikasum = operating profit) 209.7k
- CurrentLiabilities 207.9k
- RetainedEarningsLoss 199.5k
- Revenue 198.5k
- NonCurrentAssets 157.2k
- EmployeeExpense (Tööjõukulud, other scheme) 128.5k
- DepreciationAndImpairmentLossReversal 113.0k
- NonCurrentLiabilities 94.1k
- non-profit scheme: LiabilitiesAndNetAssets, NetSurplusDeficitForPeriod, SurplusDeficitFromOperatingActivities, NetAssets, TotalRevenue (≈33k each)
- BusinessIncome 12.9k
- *empty name* 3.4k (PDF table, Estonian label only)
- DepreciationAndImpairmentLossReversalNeg 2.4k
- IssuedCapital2 (AS share capital) 1.8k
- 20 `…Consolidated` variants (≈660)
- ServiceFeeIncome 51

**Element oddities:**
- There is **no total-liabilities element** for companies, so `leverage` needs the (assets − equity)/assets fallback, or current + non-current. NonCurrentLiabilities is missing for 55 % of reports, and missing probably means 0 in micro schemes; to be checked.
- Labour costs come under two names (LaborExpense or EmployeeExpense) depending on the scheme. Both are negative in the income statement, so use `abs()`. Depreciation comes in two sign conventions (`…Reversal` and `…Neg`).
- 203,672 report × element pairs appear in more than one table (e.g. balance sheet plus profit allocation). Use the table priority from `02_d0_ariregister.R`.
- PDF-only reports (`tabel == "PDF"`, ≈3.4k) have only revenue, assets and employees, with an empty element name. Map them from the Estonian label.
- About 200 reports per year in the element files have no row in the general data.

## EMTA (Tax and Customs Board): tasutud maksud, käive ja töötajate arv

Page: `https://www.emta.ee/ariklient/amet-uudised-ja-kontakt/uudised-pressiinfo-statistika/statistika-ja-avaandmed`. Find the links on the page with the file names `tasutud_maksud_kaesolev_aasta.csv` and `tasutud_maksud_varasemad_aastad.csv`. Their tokens differ from the `.xlsx` twins. Use `ncfailid.emta.ee/s/<token>/download/<file>`.

| File | Size | Rows | Years |
|---|---|---|---|
| `tasutud_maksud_kaesolev_aasta.csv` | 65 MB | 469,591 | 2025, 2026 |
| `tasutud_maksud_varasemad_aastad.csv` | 91 MB | 642,315 | 2022–2024 |

**Columns:**
- `Andmete seis; Registrikood; Nimi; Liik; Maakond; Tegevusala; Aasta`
- then `Riiklikud maksud I–IV kv; Tööjõumaksud I–IV kv; Käive I–IV kv; Töötajate arv I–IV kv`

**Data date:** `Andmete seis` (e.g. `10.10.2026`) is the same in both files. The "earlier years" file is also re-issued every quarter.

**Liik (current file):**

| Liik | Rows |
|---|---|
| Äriühing | 347k |
| Mitteresident | 82k |
| Mittetulundusühing | 29k |
| FIE | 7.1k |
| Valitsus- ja riigiasutus | 3.4k |
| Sihtasutus | 1.0k |
| Eestis asuv rahvusvaheline organisatsioon | 4 |

**English version:** there is also an English version (Type `Company`, `Self-employed person`, …). Use the Estonian one.

**Quirks:**
- **Blank ≠ 0.** Employee counts are never 0 (min 1); blank means none or not reported. Taxes: about 33 % blank, 7 % zero.
- **Negative values appear only in turnover** (Käive, ≈2.8k cells, from VAT credit). Taxes are never negative, which fits "refunds larger than taxes paid are shown as 0".
- Key `(Registrikood, Aasta)` is unique **except for FIEs**: there are 11 duplicate keys, all FIE, and they are excluded anyway.
- `Maakond` is written like `"Harju ( Tallinn )"`; blank in 22 % of rows. `Tegevusala` is blank in 15 %.
- **Revisions are common.** Between the 10.07.2026 and 10.10.2026 files, 51,209 taxpayers had at least one changed 2025 cell, mostly state taxes in Q2 and Q4. So `revised = TRUE` will be frequent; keep the latest value.
- Deleted entities: 21 codes from July were gone in October. But 16,634 legal-entity codes in the EMTA files are firms RIK marks `Kustutatud`, so the exclusion is not immediate.
- Older firm-level quarterly files (2017–2021) are **not** on the current page. The `ettevotluse_statistika_*` files there are aggregates. To be searched later (Wayback Machine, avaandmed.eesti.ee).

## Phase 1 findings and pipeline rules

- **PDF-only reports.** Large groups (Tallink, Eesti Energia, Swedbank, Bolt) often have the revenue, assets or employees figures only in the `PDF` table. There `elemendi_nimetus` is an **empty string** (not NA), so it must be matched on `""`. The pipeline maps the three non-consolidated labels (`Müügitulu`, `Varad`, `Töötajate keskmine arv taandatuna täistööajale`). These rows only fill values that the structured tables lack (table priority 4). `... Konsolideeritud` labels are ignored.
- **EMTAK codes have 4 or 5 digits** (`6820`, `4652` and `68201` are all genuine). Never pad them with zeros.
- **About a quarter of reports have no EMTAK row**, mostly firms without revenue: 334k of 1.40M OÜ reports. The sector order is:
  1. the report's own code (EMTAK 2008 by division; EMTAK 2025 through the Eurostat NACE 2.1 → 2 table in `ref/`);
  2. the same firm's section from its nearest other year;
  3. the section in the EMTA tax data (EMTAK 2008 section names).
  
  This gives 88–93 % coverage of business firm-years.
- Out of 651 NACE Rev. 2.1 classes, 28 map to more than one Rev. 2 section. For these, the firm's own latest EMTAK 2008 section is used if it is a candidate; otherwise the first candidate. Classes without a Rev. 2 counterpart give no sector.
- **`export_share`** is set to NA outside 0–1 (negative correction rows in the revenue-by-country annex). **`leverage`** is NA when assets − equity < 0.
- The **2026 panel year** has about 3.5k rows: financial years that started in 2025 and end in 2026.
- **Deletion dates are interval-censored.** `deleted_date` is the first snapshot in which the firm was missing. In the backfill the snapshot gaps are 5 and 12 months, so `exit_year` 2025/2026 is approximate for firms that closed between 2025-09-15 and 2026-09-05. From the first monthly run on, the error is ±1 month.
- The safety-valve limit on deletions is max(600, 60 × days since the previous basic-data snapshot). Observed values: 2,349 deletions over 158 days, 7,750 over 355 days, then 150–202 per 9–10 days.
- **Spot check against ariregister.rik.ee (2026-12-04):**
  - Telia Eesti AS: revenue and profit match exactly for every year 2019–2025.
  - Eesti Energia AS: revenue matches for every year, including the PDF-only 2025 report (342,713,275). Profit matches except in 2020: the website shows −18.1 M, while the open-data element `TotalAnnualPeriodProfitLoss` is −18.0 M.
- **Revisions:** at 10.10.2026, EMTA changed 153,389 firm-quarters published at 10.07.2026. They are flagged `revised = TRUE`.

## Backfill material (Renee's local snapshots)

| Snapshot (cut-off) | Location | Contents |
|---|---|---|
| 2025-04-10 | `~/Downloads/ettevotja_rekvisiidid__lihtandmed.csv/` | basic data only (350,580 rows) |
| 31.08.2025 (downloaded 2025-09-15) | `~/Documents/Äriregistri andmed/data/raw` | full RIK set 2019–2024 + basic data; also person-level files (do not use) |
| 31.08.2026 (downloaded 2026-09-05) | `~/eesti-macro-forecast/logs/ar_probe` | general data, elements 2024–2025, EMTAK, geo, basic data; EMTA current + prior (English, 10.07.2026) |
| (basic data 2026-11-14) | `~/Desktop/Cowork OS/…/raw_open_data_2026` | full RIK set (cut-off 31.10.2026) + basic data |
| 31.10.2026 (downloaded 2026-11-24) | `~/Downloads/roosiorg_konkurendid/roosiorg_konkurendid/raw` | full RIK set 2019–2025 + basic data |
| 2026-12-03 | downloaded in Phase 0 | basic data, EMTA (10.10.2026) |

`archive_start` would be **2025-04-10** (the oldest basic-data snapshot).

## Phase 2 findings: release file format and loading speed

- Release `.rds` files are plain data.frames; text columns with few distinct values are stored as
  factors and compressed with gzip (`saveRDS(compress = TRUE)`), not xz: xz took 4.0 s to read one
  panel year, gzip + factors 1.4 s. The package turns factors back into character columns.
- `report_id` is not in the student panel. Its 1.7 million unique strings doubled loading time; it
  stays in the master tables and in `spotcheck.csv`.
- After download and md5 check the package saves each file uncompressed in the cache (about 650 MB
  per data version, two versions kept). A marker `<file>.md5` holds the manifest md5 and the
  unpacked size, so later sessions verify files without re-hashing.
- Measured on a Windows laptop (release 2026-12-03, 170 MB download): first `ee_panel()` 9 s plus
  download time; later calls in a new R session about 4 s; one year 0.3 s and 104 MB of memory;
  default panel 1.43 million rows, 522 MB of memory.

## Phase 4 findings: acceptance test (2026-12-04)

- **Spot-check firms vs the e-Business Register website** (company page, "Kuva näitajad"): Telia Eesti AS, AS Tallink Grupp, Eesti Energia AS and Bolt Technology OÜ match exactly (revenue and profit, 2023-2025), including the empty values. Swedbank AS: profit matches for 2023-2024 (2025: 310.8 M in the open data, 311.0 M on the website); "revenue" differs because banks have no sales-revenue element. The open data give sales revenue from the PDF cover data (523 M), while the website shows fee income (`ServiceFeeIncome`, 105 M).
- **PDF filers.** About 3,400 reports a year (mostly large IFRS reporters, e.g. Tallink, Eesti Energia, Bolt) exist only as PDF. For them the open data contain just three PDF cover labels: `Müügitulu`, `Varad` and `Töötajate keskmine arv taandatuna täistööajale` (plus "Konsolideeritud" variants, which we ignore). Profit, equity and all other items are empty, on the website too. Among firms with assets of at least 10 M EUR, 1-6 % lack net_profit in a given year for this reason. Documented in variables.csv.
- **Student timings** (Windows, R 4.4.1, EBS network, real GitHub server, empty cache):
  - install line 5 s (source package, no Rtools needed);
  - first `ee_panel()` 29 s (170 MB);
  - `ee_panel()` in a new session 5 s, then 2.6 s;
  - `ee_panel(years = 2024)` 1.2 s;
  - `ee_save(firms, "my_data.csv")` 59 s (493 MB);
  - `feols` 0.6 s.
- **Memory** (peak working set of the whole R process): default panel 1.6-1.8 GB; one year 346 MB.
- **Offline:** with a cache, the package uses the saved data and says so. With no cache and no internet, it gives a plain error that says to check the connection.
- **r-universe:** for about 20 minutes after a new universe first appears, its CDN answers "no packages found". Windows binaries are built for R release, oldrel and devel. R 4.4 installs the source package, which needs no compilation.

## Register JSON files (eefirms 1.1.0, 2026-12-04)

Source: the same RIK page, files `ettevotja_rekvisiidid__<name>.json.zip`, updated daily. Each is one
pretty-printed JSON array of firm objects (`ariregistri_kood`, `nimi`, then lists). `lib/json_stream.R`
cuts the objects out line by line (every object starts with `    {` and ends with `    }` or `    },`)
and parses them in batches of 5,000, so the 4.6 GB `yldandmed` never has to fit in memory.

| File | Zip | Unzipped | Streaming time | Used for |
|---|---|---|---|---|
| yldandmed (general data) | 231 MB | 4.6 GB | 7.4 min | capital, fiscal year, website (WWW only), declared activity, status history, names, addresses, legal forms, successions, state changes, activity periods |
| registrikaardid (register cards) | 23 MB | 0.6 GB | 1.1 min | 2.17 million dated register entries, 60 entry types (`ref/register_entry_types.csv`) |
| kommertspandid (commercial pledges) | 1 MB | 22 MB | seconds | pledges (all currently valid; pledgees 99.6 % legal entities) |
| osanikud (shareholders) | 34 MB | | ~1 min | OÜ shareholders; counted, legal entities named |
| kaardile_kantud_isikud (persons on the card) | 46 MB | | ~1 min | board members, procurators, partners of TÜ/UÜ; counted only |
| kandevalised_isikud (persons off the card) | 38 MB | | ~1 min | supervisory board; sole shareholders of ASs; counted, legal entities named |
| maarused (registrar rulings) | 75 MB | 1.8 GB | 2.0 min | **not used**: 2.9 million rulings, 67 % are "K1 Kanne" (the ruling behind an entry that registrikaardid already has) |
| kasusaajad (beneficial owners) | 28 MB | | | **not used**: persons only, and no longer published since 10.07.2026 |

Findings:
- All JSON files include sole proprietors (FIE: 24,406 of 400,000 entities in yldandmed); 03b drops them
  everywhere, also as owners or pledgees. No deleted firms are in yldandmed (`kustutamise_kpv` is never set).
- Person fields present in the files (names, birth dates, ID hashes, addresses, e-mails) are never read
  into outputs: 03b blanks names and codes of every row with `isiku_tyyp != "J"` right after parsing.
- Contact data (`sidevahendid`): EMAIL, MOB, TEL, FAX, WWW, MUU. The pipeline reads only WWW (e-mails and
  phones can be personal). In 2026-12, 98 % of non-FIE entities gave an e-mail (65 % at free-mail domains
  such as gmail.com, 16 % generic info@/office@ at a company domain), 46 % a mobile, 12 % a phone and 6 %
  a website. Since 1.2.0 `ee_contacts()` reads EMAIL, MOB, TEL and WWW from this file on the student's
  computer; nothing is published. It needs no JSON package: the file is pretty-printed with one field per
  line (company fields at 8 spaces, `oiguslik_vorm` at 12, contact fields at 20; `sisu` two lines and
  `lopp_kpv` three lines below `liik`). Since 1.2.1 it reads 32 MB raw blocks cut after the last complete
  company and picks the fields with four PCRE passes (`useBytes = TRUE`): about 2 minutes for the 4.3 GB,
  against 6-8 minutes with `readLines()` (unzipping alone takes 5 s; creating 104 million strings and
  `Encoding<-` on them was the cost). Without `useBytes = TRUE`, `gregexpr()` on a 32 MB UTF-8 string is
  extremely slow.
- Shareholder rows (`osanikud`) have `osaluse_protsent` (string, e.g. "75.04"), `osaluse_omandiliik`
  (L = sole, Y = joint) and `grupp` (joint owners share a group). No `lopp_kpv` is ever set: the files
  hold the current state, so the archive (first_seen/last_seen) records ownership changes.
- Shares held through the Nasdaq CSD show the account type before the name ("Omanikukonto: X AS");
  the prefix is removed. AS shareholders are listed only for single-shareholder ASs ("Aktsionär").
- Countries are given as Estonian names (`valis_kood_riik_tekstina`, `aadress_riik_tekstina`) and ISO
  alpha-3 codes with typos (`LAT`); eefirms maps the Estonian names with `ref/countries_et.csv`.
- Registry codes starting with 7 belong to state and local-government bodies (`owner_public_share`).

## Annual-report extras (eefirms 1.1.0)

- General data: `auditi töövõtu liik` (audit, review, internal auditor), `audiitori otsuse tüüp`
  (Märkuseta 49k, Märkusega 6.4k, Vastupidine 184, Avaldamisest loobumine 542, "see document" 4.2k),
  three modification flags and `Audiitorettevõtja (AEV)` = registry code of the audit firm. Blank
  cells are a single space, not empty.
- Key indicators: only 26 non-consolidated elements exist in the open data. Added in 1.1.0:
  `IssuedCapital` (219k reports in 2024), `IssuedCapital2` (1.9k) and `TotalRevenue` (non-profits'
  total income, 34k). Not used: `LiabilitiesAndNetAssets` (= assets) and `ServiceFeeIncome` (69 banks).
- Revenue by country: 236 distinct Estonian country names (some quoted, e.g. `'Poola'`), plus the
  rows "Müük Euroopa Liidu riikidele, muud" and "Müük välja(poole|spool) Euroopa Liidu riike, muud".
  `ref/make_country_ref.R` maps them (CLDR Estonian names from countrycode + manual fixes).
