# Small internal helpers. Nothing here is exported.

# Session state: the manifest (checked at most once per session) and which notes were shown.
.ee <- new.env(parent = emptyenv())

is_quiet <- function() isTRUE(getOption("eefirms.quiet", FALSE))

say <- function(...) if (!is_quiet()) message(...)

# Stop with a plain-English message and no "Error in f(x):" call prefix.
abort <- function(...) stop(paste0(...), call. = FALSE)

section_names <- c(
  A = "Agriculture, forestry and fishing", B = "Mining and quarrying", C = "Manufacturing",
  D = "Electricity, gas, steam and air conditioning supply",
  E = "Water supply; sewerage, waste management and remediation", F = "Construction",
  G = "Wholesale and retail trade; repair of motor vehicles", H = "Transportation and storage",
  I = "Accommodation and food service activities", J = "Information and communication",
  K = "Financial and insurance activities", L = "Real estate activities",
  M = "Professional, scientific and technical activities",
  N = "Administrative and support service activities",
  O = "Public administration and defence; compulsory social security", P = "Education",
  Q = "Human health and social work activities", R = "Arts, entertainment and recreation",
  S = "Other service activities", T = "Activities of households as employers",
  U = "Activities of extraterritorial organisations and bodies"
)

format_mb <- function(bytes) {
  mb <- sum(bytes) / 1024^2
  if (mb < 1) "less than 1 MB" else sprintf("%.0f MB", mb)
}

format_years <- function(y) {
  y <- sort(unique(y))
  if (length(y) == 1) return(as.character(y))
  if (length(y) && all(diff(y) == 1)) sprintf("%d-%d", min(y), max(y)) else paste(y, collapse = ", ")
}

# Fold Estonian (and a few other) accented letters and case, for name search.
fold_text <- function(x) {
  x <- tolower(x)
  from <- intToUtf8(c(245, 228, 246, 252, 353, 382, 233, 232, 225, 224, 229, 248, 230))
  chartr(from, "oaouszeeaaaoa", x)
}

# Show the two-line survivorship note once per session.
survivorship_note <- function(archive_start) {
  if (isTRUE(.ee$note_shown)) return(invisible())
  .ee$note_shown <- TRUE
  say("Note: closed companies are included (in_register = FALSE). For companies closed before ",
      format_date_en(archive_start), ",\nexit_year and some details are missing. See ?survivorship.")
}

format_date_en <- function(d) {
  d <- as.Date(d)
  if (is.na(d)) return("the archive start")
  paste(as.integer(format(d, "%d")), month.name[as.integer(format(d, "%m"))], format(d, "%Y"))
}
