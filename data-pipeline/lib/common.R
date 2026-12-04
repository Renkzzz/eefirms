# Shared settings and helpers for the data pipeline. Sourced by every numbered script.
suppressMessages({ library(data.table); library(arrow) })
options(timeout = 3600, datatable.showProgress = FALSE, arrow.pull_as_vector = TRUE)

# ---- locations -------------------------------------------------------------
script_dir <- function() {
  a <- grep("^--file=", commandArgs(FALSE), value = TRUE)
  if (length(a)) dirname(normalizePath(sub("^--file=", "", a[1]))) else getwd()
}
PIPE <- normalizePath(file.path(script_dir()), winslash = "/")
if (basename(PIPE) %in% c("lib", "tests")) PIPE <- dirname(PIPE)
WORK <- Sys.getenv("EEFIRMS_WORK", file.path(dirname(PIPE), "_work", "pipeline"))
SNAP <- Sys.getenv("EEFIRMS_SNAPSHOT", format(Sys.Date()))   # snapshot / data version, YYYY-MM-DD
PARTIAL <- identical(Sys.getenv("EEFIRMS_PARTIAL"), "true")    # backfill: allow missing sources
dir_raw     <- function(s = SNAP) file.path(WORK, "raw", s)
dir_clean   <- function(s = SNAP) file.path(WORK, "clean", s)
dir_master  <- function(s = SNAP) file.path(WORK, "master", s)
dir_release <- function(s = SNAP) file.path(WORK, "release", s)

GITHUB_REPO <- "Renkzzz/eefirms"
RIK_PAGE  <- "https://avaandmed.ariregister.rik.ee/et/avaandmete-allalaadimine"
RIK_BASE  <- "https://avaandmed.ariregister.rik.ee"
EMTA_PAGE <- "https://www.emta.ee/ariklient/amet-uudised-ja-kontakt/uudised-pressiinfo-statistika/statistika-ja-avaandmed"

# ---- thresholds (measured in Phase 0, see SOURCES.md) -----------------------
DELETIONS_PER_DAY <- 20      # normal: 450-670 non-FIE deletions per 30 days
DELETION_FACTOR   <- 3
DELETION_FLOOR    <- 600
MAX_SHRINK        <- 0.10    # a table may not shrink by more than 10 %
MAX_NA_RISE       <- 0.10    # NA share of a column may not rise by more than 10 points
FIRST_YEAR        <- 2019L
SPOT_FIRMS <- c("10234957",  # Telia Eesti AS
                "10421629",  # Eesti Energia AS
                "12417834",  # Bolt Technology OÜ
                "10238429",  # AS Tallink Grupp
                "10060701")  # Swedbank AS

# ---- code lists ------------------------------------------------------------
BUSINESS_FORMS <- c("OÜ", "AS", "TÜ", "UÜ", "TÜH", "SE", "SCE", "FIL")
LEGAL_FORM_ABBR <- c(
  "Osaühing" = "OÜ", "Aktsiaselts" = "AS", "Täisühing" = "TÜ", "Usaldusühing" = "UÜ",
  "Tulundusühistu" = "TÜH", "Euroopa äriühing (Societas Europaea)" = "SE", "Euroopa ühistu" = "SCE",
  "Välismaa äriühingu filiaal" = "FIL", "Mittetulundusühing" = "MTÜ", "Korteriühistu" = "KÜ",
  "Sihtasutus" = "SA", "Ametiühing" = "AMETÜ", "Maaparandusühistu" = "MPÜ", "Erakond" = "ERAK",
  "Euroopa majandushuviühing" = "EMÜ", "Kohaliku omavalitsuse asutus" = "KOV",
  "Täidesaatva riigivõimu asutus või riigi muu institutsioon" = "RIIK",
  "Avalik-õiguslik juriidiline isik, põhiseaduslik institutsioon või nende asutus" = "AÕJI",
  "Füüsilisest isikust ettevõtja" = "FIE")
STATUS_EN <- c(R = "registered", L = "in liquidation", N = "bankrupt", D = "deleted")
SIZE_EN <- c("Mikroettevõtja" = "micro", "Väikeettevõtja" = "small",
             "Keskmise suurusega ettevõtja" = "medium", "Suurettevõtja" = "large")
OPINION_EN <- c("Märkuseta" = "unmodified", "Märkusega" = "qualified", "Vastupidine" = "adverse",
                "Avaldamisest loobumine" = "disclaimer")          # "Teostatud (... vt dokument)": only in the PDF -> NA
ENGAGEMENT_EN <- c("Audit" = "audit", "Ülevaatus" = "review",
                   "Audiitorkogu näidis - üks revident" = "internal auditor",
                   "Audiitorkogu näidis - mitu revidenti" = "internal auditor")   # "vt PDF", "tühi vorm" -> NA
TAXPAYER_EN <- c("Äriühing" = "company", "Mittetulundusühing" = "non-profit", "Sihtasutus" = "foundation",
                 "Valitsus- ja riigiasutus" = "government", "Mitteresident" = "non-resident",
                 "Eestis asuv rahvusvaheline organisatsioon" = "international organisation", "FIE" = "FIE",
                 # English EMTA files
                 "Company" = "company", "Non-profit association" = "non-profit", "Foundation" = "foundation",
                 "Government or state authority" = "government", "Non-resident" = "non-resident",
                 "International organisation located in Estonia" = "international organisation",
                 "Self-employed person" = "FIE")
SECTION_NAMES <- c(
  A = "Agriculture, forestry and fishing", B = "Mining and quarrying", C = "Manufacturing",
  D = "Electricity, gas, steam and air conditioning supply",
  E = "Water supply; sewerage, waste management and remediation", F = "Construction",
  G = "Wholesale and retail trade; repair of motor vehicles", H = "Transportation and storage",
  I = "Accommodation and food service activities", J = "Information and communication",
  K = "Financial and insurance activities", L = "Real estate activities",
  M = "Professional, scientific and technical activities", N = "Administrative and support service activities",
  O = "Public administration and defence; compulsory social security", P = "Education",
  Q = "Human health and social work activities", R = "Arts, entertainment and recreation",
  S = "Other service activities", T = "Activities of households as employers",
  U = "Activities of extraterritorial organisations and bodies")
SECTION_ET <- c(   # EMTAK 2008 section names as EMTA writes them (upper case) -> letter
  A = "PÕLLUMAJANDUS, METSAMAJANDUS JA KALAPÜÜK", B = "MÄETÖÖSTUS", C = "TÖÖTLEV TÖÖSTUS",
  D = "ELEKTRIENERGIA, GAASI, AURU JA KONDITSIONEERITUD ÕHUGA VARUSTAMINE",
  E = "VEEVARUSTUS; KANALISATSIOON, JÄÄTME- JA SAASTEKÄITLUS", F = "EHITUS",
  G = "HULGI- JA JAEKAUBANDUS; MOOTORSÕIDUKITE JA MOOTORRATASTE REMONT", H = "VEONDUS JA LAONDUS",
  I = "MAJUTUS JA TOITLUSTUS", J = "INFO JA SIDE", K = "FINANTS- JA KINDLUSTUSTEGEVUS", L = "KINNISVARAALANE TEGEVUS",
  M = "KUTSE-, TEADUS- JA TEHNIKAALANE TEGEVUS", N = "HALDUS- JA ABITEGEVUSED",
  O = "AVALIK HALDUS JA RIIGIKAITSE; KOHUSTUSLIK SOTSIAALKINDLUSTUS", P = "HARIDUS",
  Q = "TERVISHOID JA SOTSIAALHOOLEKANNE", R = "KUNST, MEELELAHUTUS JA VABA AEG", S = "MUUD TEENINDAVAD TEGEVUSED",
  T = "KODUMAJAPIDAMISTE KUI TÖÖANDJATE TEGEVUS", U = "EKSTERRITORIAALSETE ORGANISATSIOONIDE JA ÜKSUSTE TEGEVUS")
section_from_et <- function(x) {   # exact name, else the section whose name starts the text
  out <- names(SECTION_ET)[match(x, SECTION_ET)]
  i <- which(is.na(out) & !is.na(x))
  for (k in names(SECTION_ET)) out[i][startsWith(x[i], SECTION_ET[[k]])] <- k
  out
}
NACE2_DIV_BREAKS <-c(1, 5, 10, 35, 36, 41, 45, 49, 55, 58, 64, 68, 69, 77, 84, 85, 86, 90, 94, 97, 99)

# ---- small helpers -----------------------------------------------------------
say  <- function(...) cat(format(Sys.time(), "%H:%M:%S"), sprintf(...), "\n")
fail <- function(...) { msg <- sprintf(...); cat("FAILED:", msg, "\n"); quit(status = 1, save = "no") }
as_date_ee <- function(x) as.IDate(x, format = "%d.%m.%Y")
# EHAK place name "Pirita linnaosa, Tallinn, Harju maakond" -> municipality "Tallinn" (the part
# before the county); "Tartu linn, Tartu maakond" -> "Tartu linn". NA if only the county is known.
municipality_of <- function(place) {
  p <- strsplit(ifelse(is.na(place), "", place), ", ", fixed = TRUE)
  vapply(p, function(z) if (length(z) >= 2 && grepl("maakond$", z[length(z)])) z[length(z) - 1] else NA_character_, "")
}
sum_na  <- function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
mean_na <- function(x) if (all(is.na(x))) NA_real_ else mean(x, na.rm = TRUE)
div <- function(a, b) fifelse(!is.na(b) & b > 0 & !is.na(a), a / b, NA_real_)
cutoff_of <- function(f) { m <- regmatches(f, regexpr("kuni_\\d{8}", f)); if (length(m)) as.IDate(sub("kuni_", "", m), "%d%m%Y") else as.IDate(NA) }
find_file <- function(dir, pattern) {
  f <- list.files(dir, pattern, full.names = TRUE, ignore.case = TRUE)
  if (length(f) > 1) f <- f[order(grepl("\\.zip$", f), decreasing = TRUE)]   # prefer zip over loose csv
  if (length(f)) f[1] else NA_character_
}
# Read a semicolon or comma CSV, from a zip or plain, matching columns by regex.
# cols: named vector new_name = regex. Missing columns are a hard error (source changed), except
# those named in `optional` (columns that older files lack): they are returned as NA.
read_src <- function(path, cols = NULL, sep = "auto", char = TRUE, optional = character(), ...) {
  if (grepl("\\.zip$", path)) {
    inner <- unzip(path, list = TRUE)$Name[1]
    tmp <- file.path(tempdir(), "unz"); dir.create(tmp, FALSE)
    on.exit(unlink(file.path(tmp, inner)), add = TRUE)
    path <- unzip(path, inner, exdir = tmp)
  }
  h <- names(fread(path, sep = sep, nrows = 0, encoding = "UTF-8"))
  h0 <- sub("^﻿", "", h)
  if (is.null(cols)) return(fread(path, sep = sep, encoding = "UTF-8", na.strings = c("", "NA"),
                                  colClasses = if (char) "character", ...))
  i <- vapply(unname(cols), function(p) { k <- grep(p, h0, ignore.case = TRUE); if (length(k)) k[1] else NA_integer_ }, 1L, USE.NAMES = FALSE)
  miss <- names(cols)[is.na(i)]
  if (length(setdiff(miss, optional))) fail("%s: columns not found: %s", basename(path), paste(setdiff(miss, optional), collapse = ", "))
  d <- fread(path, sep = sep, select = i[!is.na(i)], encoding = "UTF-8", na.strings = c("", "NA"),
             colClasses = if (char) "character", ...)
  setnames(d, h[i[!is.na(i)]], names(cols)[!is.na(i)])
  for (j in miss) set(d, j = j, value = NA_character_)
  setcolorder(d, names(cols))
  d
}
latest_dir <- function(kind, before = SNAP, marker = "VALID") {
  root <- file.path(WORK, kind)
  if (!dir.exists(root)) return(NA_character_)
  d <- sort(list.dirs(root, recursive = FALSE, full.names = FALSE))
  d <- d[grepl("^\\d{4}-\\d{2}-\\d{2}$", d) & d < before]
  if (!is.null(marker)) d <- d[file.exists(file.path(root, d, marker))]
  if (length(d)) d[length(d)] else NA_character_
}
read_pq  <- function(f) {             # parquet returns Date; keep data.table's IDate so rbind() matches
  x <- as.data.table(read_parquet(f))
  for (j in names(x)[vapply(x, inherits, TRUE, "Date")]) set(x, j = j, value = as.IDate(x[[j]]))
  x
}
write_pq <- function(x, f) write_parquet(x, f, compression = "zstd")
