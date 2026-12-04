# 01. Find this month's download links on the RIK and EMTA pages (never hard-code URLs).
# Output: raw/<snapshot>/links.csv (source, kind, file, url). Fails if an expected file is missing.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))

get_page <- function(url) {
  for (k in 1:3) {
    p <- tryCatch(paste(readLines(url, warn = FALSE, encoding = "UTF-8"), collapse = "\n"), error = function(e) NULL)
    if (!is.null(p) && nchar(p) > 1000) return(p)
    Sys.sleep(5 * k)
  }
  fail("could not read %s", url)
}
hrefs <- function(page) unique(gsub('^href="|"$', "", regmatches(page, gregexpr('href="[^"]+"', page))[[1]]))

rik <- hrefs(get_page(RIK_PAGE))
rik_kinds <- c(general = "/1\\.aruannete_yldandmed_kuni_\\d{8}[^/]*\\.zip$",
               emtak = "/2\\.EMTAK_myygitulu_kuni_\\d{8}[^/]*\\.zip$",
               geo = "/3\\.myygitulu_geograafiline_kuni_\\d{8}[^/]*\\.zip$",
               elements = "/4\\.\\d{4}_aruannete_elemendid_kuni_\\d{8}[^/]*\\.zip$",
               basic = "/ettevotja_rekvisiidid__lihtandmed\\.csv\\.zip$",
               # register JSON files (03b_register.R). owners/board/offcard contain natural persons: they are
               # only aggregated in 03b, never stored in clean files and never published (not even as raw files).
               reg_general = "/ettevotja_rekvisiidid__yldandmed\\.json\\.zip$",
               reg_cards = "/ettevotja_rekvisiidid__registrikaardid\\.json\\.zip$",
               reg_pledges = "/ettevotja_rekvisiidid__kommertspandid\\.json\\.zip$",
               reg_owners = "/ettevotja_rekvisiidid__osanikud\\.json\\.zip$",
               reg_board = "/ettevotja_rekvisiidid__kaardile_kantud_isikud\\.json\\.zip$",
               reg_offcard = "/ettevotja_rekvisiidid__kandevalised_isikud\\.json\\.zip$")
L <- rbindlist(lapply(names(rik_kinds), function(k) {
  u <- grep(rik_kinds[[k]], rik, value = TRUE)
  if (length(u)) data.table(source = "RIK", kind = k, url = ifelse(grepl("^https?://", u), u, paste0(RIK_BASE, u)))
}))

emta <- hrefs(get_page(EMTA_PAGE))
emta_kinds <- c(emta_current = "ncfailid\\.emta\\.ee/.*/download/tasutud_maksud_kaesolev_aasta\\.csv$",
                emta_prior = "ncfailid\\.emta\\.ee/.*/download/tasutud_maksud_varasemad_aastad\\.csv$")
L <- rbind(L, rbindlist(lapply(names(emta_kinds), function(k) {
  u <- grep(emta_kinds[[k]], emta, value = TRUE)
  if (length(u)) data.table(source = "EMTA", kind = k, url = u[1])
})))
L[, file := basename(url)]

# Expected: one of each, and element files for every year from FIRST_YEAR to (snapshot year - 2).
# (The file for the previous year appears during the year, so it is not required in January.)
need <- c("general", "emtak", "geo", "basic", "emta_current", "emta_prior",
          "reg_general", "reg_cards", "reg_pledges", "reg_owners", "reg_board", "reg_offcard")
miss <- setdiff(need, L$kind)
yrs <- as.integer(sub("^4\\.(\\d{4}).*", "\\1", L[kind == "elements", file]))
miss_y <- setdiff(FIRST_YEAR:(as.integer(substr(SNAP, 1, 4)) - 2L), yrs)
if (length(miss) || length(miss_y)) fail("links not found: %s %s", paste(miss, collapse = " "), paste(miss_y, collapse = " "))
if (L[kind != "elements", .N, by = kind][N > 1, .N]) fail("more than one link for: %s", paste(L[kind != "elements", .N, by = kind][N > 1, kind], collapse = " "))
cut <- unique(na.omit(cutoff_of(L[source == "RIK", file])))
if (length(cut) != 1) fail("RIK files have different cut-off dates: %s", paste(cut, collapse = " "))

dir.create(dir_raw(), recursive = TRUE, showWarnings = FALSE)
fwrite(L, file.path(dir_raw(), "links.csv"))
say("found %d files (RIK cut-off %s, element years %s)", nrow(L), cut, paste(range(yrs), collapse = "-"))
