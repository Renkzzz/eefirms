# eefirms

**Estonian company data for your thesis, in a few lines of R.**

eefirms gives you official data on Estonian companies, such as revenue, profit, assets, employees and taxes paid, as one ready-to-use table. You don't need to download files, clean spreadsheets or know how to program. Copy a line, paste it into RStudio and press Enter.

- **Annual reports** (e-Business Register): every year from 2019
- **Tax data** (Tax and Customs Board): every quarter from 2022
- **Register data**: exports by country, owners, board size, pledges, the full register history, and today's e-mail, phone and website
- Updated every month. Closed companies stay in the data (see [Before you write your thesis](#before-you-write-your-thesis)).

## Quick start

```r
install.packages("eefirms", repos = c("https://Renkzzz.r-universe.dev", "https://cloud.r-project.org"))  # only once
library(eefirms)      # every time you open RStudio
d0 <- ee_panel()      # get the data
View(d0)              # look at it like a spreadsheet
```

## Step by step

### 1. Install (only once)

1. Install **R**: https://cloud.r-project.org
2. Install **RStudio Desktop**: https://posit.co/download/rstudio-desktop/
3. Open RStudio and click in the **Console**, the panel with the `>` sign. Paste this line and press **Enter**:

```r
install.packages("eefirms", repos = c("https://Renkzzz.r-universe.dev", "https://cloud.r-project.org"))
```

### 2. Get the data

```r
library(eefirms)
d0 <- ee_panel()
```

- `library(eefirms)` switches the package on. Run it every time you open RStudio.
- `d0 <- ee_panel()` puts the data into a table called `d0` ("data, version 0"). **One row = one company in one year.** When you change the data, save the result under a new name (`d1`, `d2`, ...), so `d0` always stays the original.
- The first time takes about a minute because the data (180 MB) are downloaded. After that it takes seconds, even without internet.
- To see what each column means, run `ee_variables()`.

### 3. Keep only what you need

```r
recent <- ee_panel(years = 2021:2024)                 # only these years
manuf  <- ee_panel(sector = "C")                      # only manufacturing
both   <- ee_panel(years = 2021:2024, sector = "C")   # both filters at once
big    <- subset(d0, employees >= 10)                 # only firms with 10+ employees
ee_firms("Telia")                                     # find a company by name
```

**Industry letters:**

| Letter | Industry | Letter | Industry |
|---|---|---|---|
| A | agriculture | K | finance and insurance |
| B | mining | L | real estate |
| C | manufacturing | M | professional and scientific services |
| D | energy | N | administrative services |
| E | water and waste | O | public administration |
| F | construction | P | education |
| G | wholesale and retail trade | Q | health and social work |
| H | transport | R | arts and recreation |
| I | hotels and restaurants | S | other services |
| J | information and communication | | |

By default you get **business companies** (OÜ, AS and similar). To also include non-profits, foundations and apartment associations, add `all_entities = TRUE`.

### 4. Run a panel regression

```r
install.packages("fixest")   # only once
library(fixest)
model <- feols(roa ~ log_assets + leverage | reg_code + year, data = d0)
summary(model)
```

- `roa ~ log_assets + leverage` explains return on assets with firm size and debt ratio.
- `| reg_code + year` adds firm and year fixed effects.

If you prefer the `plm` package, install it once with `install.packages("plm")`, then run:
`plm::plm(roa ~ log_assets + leverage, data = d0, index = c("reg_code", "year"), model = "within", effect = "twoways")`

### 5. Save to a file

```r
ee_save(d0, "my_data.csv")
```

R tells you where the file was saved. To open it in Excel, use **Data → From Text/CSV**.

Excel holds at most about one million rows, so the full table is saved as `.csv`. A smaller table, such as `both` from step 3, can also be saved as an Excel file: `ee_save(both, "my_data.xlsx")`.

### 6. Cite the data

```r
ee_cite()
```

Copy the reference into the reference list of your thesis, and the data sources into your data section. The reference includes the data version (a date), so others can repeat your analysis. In the text you can write, for example:

> The company data come from the annual reports in the Estonian e-Business Register and from the Estonian Tax and Customs Board, prepared with the R package eefirms (Pesor, 2026).

Use the year that `ee_cite()` shows. Using Zotero, Mendeley or LaTeX? `citation("eefirms")` gives the reference in BibTeX format.

## Add more data

`ee_panel()` is all most theses need: besides the annual reports it has tax data, export shares and audit information. For more, there are three other tables. Each has the column `reg_code`, so you can add it to `d0` with `merge()`:

```r
f0 <- ee_firms()                 # companies today: owners, board, capital, VAT number, ... (one row per company)
d1 <- merge(d0, f0[, c("reg_code", "n_owners", "owner_foreign_share")], by = "reg_code", all.x = TRUE)
nrow(d1) == nrow(d0)             # TRUE: still one row per company and year

ee_details()                     # list of tables with several rows per company (exports by country, owners, ...)
e0 <- ee_details("exports")      # revenue by country

c0 <- ee_contacts()              # today's e-mail, phone and website, straight from the register (2-5 minutes)
```

- **`ee_firms()`** shows each company as it is in the register today: number of owners and board members, foreign, company and state ownership, parent company, share capital, municipality, VAT number and pledges. Owners who are people are never named, only counted.
- **`ee_details()`** has tables with several rows per company: quarterly taxes, exports by country, revenue by activity, owners that are companies, the register history (mergers, bankruptcy, ...) and pledges.
- **`ee_contacts()`** downloads the register file of the day, so the e-mail addresses are always fresh, for example for a survey. Many addresses belong to people: use them only to contact the companies, and never publish them.
- **A survey sample** (simple random, systematic, stratified by industry and size, cluster, quota, purposive, snowball, ...): run `?ee_sampling`.
- **Step-by-step examples** of adding these tables to `d0` (one country's exports, all countries as columns, mergers, a survey list): run `?ee_join`.

## Before you write your thesis

- **Closed companies (survivorship bias).** If you study only the companies that still exist, results look better than reality. That is why eefirms keeps closed companies in your table.
  - The annual reports of closed companies stay in the data. These companies have `in_register = FALSE`.
  - When a company closes, the official company list drops its name, county and founding date. eefirms saves this list every month and **never deletes a company**. For companies that closed after 10 April 2025, you therefore also get `name`, `county`, `founded` and `exit_year` (the year they closed).
  - Limit: for companies that closed before 10 April 2025, `exit_year` is empty, and `name`, `county` and `founded` may be empty too. Tax data (`tax_` columns) of closed companies may be incomplete. Mention this as a limitation in your thesis.
- **`year`** is the year in which the company's financial year ends. `months` shows how long the financial year was: a company's first year is often shorter or longer than 12 months.
- **Two sources, two meanings.**
  - `revenue` and `employees` come from annual reports.
  - `tax_turnover` and `tax_employees` come from the Tax and Customs Board (from 2022) and are measured differently.
  - Don't mix them in one variable.
- **Empty cells (`NA`)** mean the value was not reported or cannot be calculated, for example ROE when equity is negative.
- **Extreme values.** Ratios can be huge for tiny firms. Consider a size limit, for example `subset(d0, assets >= 10000)`, and state it in your thesis. R shows very large or small numbers like `1.2e+03` (= 1200); to see ordinary numbers, run `options(scipen = 999)`.
- **Keep the same data.** New data arrive every month, so numbers may change slightly. To freeze your data, run `options(eefirms.version = "DATE")` before `ee_panel()`. The date is shown by `ee_cite()`.

## All functions

| Function | What it gives you |
|---|---|
| `ee_panel()` | Main table: one row per company per year |
| `ee_firms()` | Companies today: one row per company. `ee_firms("name")` finds a company |
| `ee_contacts()` | Today's e-mail, phone and website: one row per company |
| `ee_details("...")` | Several rows per company: taxes by quarter, exports, owners, register history, ... |
| `ee_variables()` | What each column means |
| `ee_save(data, "file.csv")` | Save a table to a CSV or Excel (`.xlsx`) file |
| `ee_cite()` | How to cite the data |

For more detail, type `?` and the function name, for example `?ee_panel`. How to combine tables: `?ee_join`. How to draw a survey sample: `?ee_sampling`.

## Most used columns

| Column | Meaning |
|---|---|
| `reg_code` | Registry code (company ID) |
| `year` | Financial year |
| `name` | Company name |
| `sector` | Industry letter (see the table above) |
| `revenue` | Sales revenue, € |
| `net_profit` | Profit for the year, € |
| `assets` | Total assets, € |
| `equity` | Equity, € |
| `employees` | Average number of employees (full-time equivalent) |
| `roa` | Return on assets = net_profit / assets |
| `leverage` | Debt ratio = liabilities / assets |
| `firm_age` | Years since registration |
| `in_register` | `FALSE` = the company has closed |

All columns: `ee_variables()`.

## Something went wrong?

| You see | Do this |
|---|---|
| `could not find function "ee_panel"` | Run `library(eefirms)` first |
| `there is no package called 'eefirms'` | Run the install line again (step 1) |
| A download error | Check your internet connection and try again |
| Anything else | Ask your supervisor or write to renee.pesor@ebs.ee |

## Data sources and licence

- Estonian e-Business Register open data, Centre of Registers and Information Systems (RIK), licence CC BY 4.0: annual reports and register data. People who own or manage companies are never named in eefirms; they are only counted. `ee_contacts()` reads the contact data from the register on your own computer; eefirms does not store them.
- Estonian Tax and Customs Board (EMTA) open data.
- eefirms is an independent project, not affiliated with RIK or EMTA. The package code is under the MIT licence.
