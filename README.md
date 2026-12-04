# eefirms

**Estonian company data for your thesis, in a few lines of R.**

eefirms gives you official data on Estonian companies, such as revenue, profit, assets, employees and taxes paid, as one ready-to-use table. You don't need to download files, clean spreadsheets or know how to program. Copy a line, paste it into RStudio and press Enter.

- **Annual reports** (e-Business Register): every year from 2019
- **Tax data** (Tax and Customs Board): every quarter from 2022
- Updated every month. Closed companies stay in the data (see [Before you write your thesis](#before-you-write-your-thesis)).

## Quick start

```r
install.packages("eefirms", repos = c("https://Renkzzz.r-universe.dev", "https://cloud.r-project.org"))  # only once
library(eefirms)      # every time you open RStudio
firms <- ee_panel()   # get the data
View(firms)           # look at it like a spreadsheet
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
firms <- ee_panel()
```

- `library(eefirms)` switches the package on. Run it every time you open RStudio.
- `firms <- ee_panel()` puts the data into a table called `firms`. **One row = one company in one year.**
- The first time takes about a minute because the data (170 MB) are downloaded. After that it takes seconds, even without internet.
- To see what each column means, run `ee_variables()`.

### 3. Keep only what you need

```r
recent <- ee_panel(years = 2021:2024)                 # only these years
manuf  <- ee_panel(sector = "C")                      # only manufacturing
both   <- ee_panel(years = 2021:2024, sector = "C")   # both filters at once
big    <- subset(firms, employees >= 10)              # only firms with 10+ employees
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
model <- feols(roa ~ log_assets + leverage | reg_code + year, data = firms)
summary(model)
```

- `roa ~ log_assets + leverage` explains return on assets with firm size and debt ratio.
- `| reg_code + year` adds firm and year fixed effects.

If you prefer the `plm` package, install it once with `install.packages("plm")`, then run:
`plm::plm(roa ~ log_assets + leverage, data = firms, index = c("reg_code", "year"), model = "within", effect = "twoways")`

### 5. Save to a file

```r
ee_save(firms, "my_data.csv")
```

R tells you where the file was saved. To open it in Excel, use **Data → From Text/CSV**.

Excel holds at most about one million rows, so the full table is saved as `.csv`. A smaller table, such as `both` from step 3, can also be saved as an Excel file: `ee_save(both, "my_data.xlsx")`.

### 6. Cite the data

```r
ee_cite()
```

Copy the text into your thesis. It includes the data version (a date), so others can repeat your analysis.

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
- **Extreme values.** Ratios can be huge for tiny firms. Consider a size limit, for example `subset(firms, assets >= 10000)`, and state it in your thesis.
- **Keep the same data.** New data arrive every month, so numbers may change slightly. To freeze your data, run `options(eefirms.version = "DATE")` before `ee_panel()`. The date is shown by `ee_cite()`.

## All functions

| Function | What it gives you |
|---|---|
| `ee_panel()` | Main table: one row per company per year |
| `ee_firms("name")` | Find companies by name or registry code |
| `ee_taxes()` | Tax data by quarter: taxes paid, turnover, employees |
| `ee_variables()` | What each column means |
| `ee_save(data, "file.csv")` | Save a table to a CSV or Excel (`.xlsx`) file |
| `ee_cite()` | How to cite the data |

For more detail, type `?` and the function name, for example `?ee_panel`.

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

- Estonian e-Business Register open data, Centre of Registers and Information Systems (RIK), licence CC BY 4.0.
- Estonian Tax and Customs Board (EMTA) open data.
- eefirms is an independent project, not affiliated with RIK or EMTA. The package code is under the MIT licence.
