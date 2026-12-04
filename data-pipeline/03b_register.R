# 03b. Parse the e-Business Register JSON files (register data, as opposed to annual reports) of one snapshot.
# Input:  raw/<snapshot>/ettevotja_rekvisiidid__{yldandmed,registrikaardid,kommertspandid,osanikud,
#         kaardile_kantud_isikud,kandevalised_isikud}.json.zip (streamed; yldandmed is 4.6 GB unzipped)
# Output: clean/<snapshot>/reg_firms.rds   one row per entity: capital, fiscal year, website, declared
#                                          activity, liquidation/bankruptcy dates, owner/board/pledge counts
#                          reg_events.rds  register entries and dated changes (name, address, capital, ...)
#                          reg_owners.rds  owners that are legal entities (companies, the state, ...)
#                          reg_pledges.rds commercial pledges; the pledgee only if it is a legal entity
#         and rows added to meta.csv.
#
# Person data. Shareholders, persons on the register card and persons off the card include natural
# persons. Their rows are only counted here (number of owners, board members, foreign and legal-entity
# shares). No name, ID code, birth date, address or e-mail of a natural person is kept in any output,
# and these raw files are never published. Sole proprietors (FIE) are dropped from every table.
# EEFIRMS_REG_MAX=<n> (development only) reads just the first n firms of each file.
source(file.path(dirname(sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)[1])), "lib", "common.R"))
source(file.path(PIPE, "lib", "json_stream.R"))

raw <- dir_raw(); out <- dir_clean()
dir.create(out, recursive = TRUE, showWarnings = FALSE)
MAXO <- as.numeric(Sys.getenv("EEFIRMS_REG_MAX", "Inf"))
files <- c(general = "yldandmed", cards = "registrikaardid", pledges = "kommertspandid", owners = "osanikud",
           board = "kaardile_kantud_isikud", offcard = "kandevalised_isikud")
src <- vapply(files, function(f) find_file(raw, paste0("__", f, "\\.json(\\.zip)?$")), "")
if (anyNA(src)) {
  if (PARTIAL) { say("register JSON files not found in %s: register tables skipped", raw); quit(save = "no") }
  fail("register files missing in %s: %s", raw, paste(files[is.na(src)], collapse = " "))
}
today <- as.IDate(SNAP)
COUNTRY <- fread(file.path(PIPE, "ref", "countries_et.csv"), encoding = "UTF-8", na.strings = "")
ENTRY <- fread(file.path(PIPE, "ref", "register_entry_types.csv"), colClasses = list(character = "code"))

`%||%` <- function(a, b) if (is.null(a)) b else a
s1 <- function(x) if (is.null(x) || !length(x)) NA_character_ else as.character(x[[1]])
codes <- function(x) vapply(x, function(o) sprintf("%08.0f", as.numeric(o$ariregistri_kood)), "")
# One row per record of a list inside each firm object (per = list of record lists, one per firm).
flat0 <- function(per, rc, fields) {
  n <- lengths(per); recs <- unlist(per, recursive = FALSE)
  if (!length(recs)) return(NULL)
  d <- as.data.table(setNames(lapply(fields, function(f) vapply(recs, function(e) s1(e[[f]]), "")), fields))
  d[, reg_code := rep(rc, n)]
}
flat <- function(x, get, fields) flat0(lapply(x, get), codes(x), fields)
stack <- function(parts, k) rbindlist(lapply(parts, `[[`, k), fill = TRUE)
dt <- as_date_ee
current <- function(d) d[is.na(lopp_kpv) | dt(lopp_kpv) > today]
country_of <- function(name_et) COUNTRY$country_code[match(name_et, COUNTRY$name_et)]
num <- function(x) suppressWarnings(as.numeric(x))

# ---- general data (yldandmed): attributes and dated changes ----------------------------------------
t0 <- Sys.time()
gy <- function(k) function(o) o$yldandmed[[k]]
parts <- json_stream(src[["general"]], max_objects = MAXO, fun = function(x) {
  y <- lapply(x, `[[`, "yldandmed")
  list(sc = data.table(reg_code = codes(x), form = vapply(y, function(z) s1(z$oiguslik_vorm), ""),
                       status = vapply(y, function(z) s1(z$staatus), "")),
       name = flat(x, gy("arinimed"), c("sisu", "algus_kpv", "lopp_kpv")),
       form = flat(x, gy("oiguslikud_vormid"), c("sisu", "algus_kpv", "lopp_kpv")),
       addr = flat(x, gy("aadressid"), c("ehak", "ehak_nimetus", "algus_kpv", "lopp_kpv")),
       cap = flat(x, gy("kapitalid"), c("kapitali_suurus", "kapitali_valuuta", "algus_kpv", "lopp_kpv")),
       stat = flat(x, gy("staatused"), c("staatus", "algus_kpv")),
       fy = flat(x, gy("majandusaastad"), c("maj_aasta_lopp", "algus_kpv", "lopp_kpv")),
       # only web sites: e-mail addresses and phone numbers can be personal and are never read
       web = flat(x, function(o) Filter(function(e) identical(e$liik, "WWW"), o$yldandmed$sidevahendid), c("sisu", "lopp_kpv")),
       act = flat(x, gy("teatatud_tegevusalad"), c("emtak_kood", "emtak_versioon_tekstina", "nace_kood", "on_pohitegevusala", "algus_kpv", "lopp_kpv")),
       succ = flat(x, gy("oigusjargsused"), c("tyyp", "algus_kpv")),
       seis = flat(x, gy("seisundi_muutused"), c("tyyp", "algus_kpv")),
       susp = flat(x, gy("ettevotja_tegevuse_aeg"), c("tyyp", "periood_algus_kpv", "periood_lopp_kpv", "algus_kpv")))
})
G <- lapply(setNames(nm = names(parts[[1]])), function(k) stack(parts, k)); rm(parts); invisible(gc())
fie <- G$sc[form %in% "FIE", reg_code]
keep <- G$sc[!form %in% "FIE", reg_code]
G <- lapply(G, function(d) if (!is.null(d)) d[reg_code %in% keep])
say("general: %d entities (%d FIE dropped) in %.1f min", length(keep), length(fie), as.numeric(Sys.time() - t0, units = "mins"))
if (length(keep) < 1000 && !is.finite(MAXO)) fail("general: only %d entities", length(keep))

RF <- G$sc[, .(reg_code, reg_status = unname(c(STATUS_EN, K = "deleted")[status]))]
cap <- current(G$cap)[order(reg_code, -dt(algus_kpv))][!duplicated(reg_code)]
RF[cap, on = "reg_code", `:=`(capital = num(i.kapitali_suurus), capital_currency = i.kapitali_valuuta)]
fy <- current(G$fy)[order(reg_code, -dt(algus_kpv))][!duplicated(reg_code)]
RF[fy, on = "reg_code", fiscal_year_end := sub("^(\\d{2})\\.(\\d{2})$", "\\2-\\1", i.maj_aasta_lopp)]
web <- current(G$web)[!duplicated(reg_code)]
RF[web, on = "reg_code", website := trimws(i.sisu)]
act <- current(G$act)[on_pohitegevusala == "TRUE"][order(reg_code, -dt(algus_kpv))][!duplicated(reg_code)]
RF[act, on = "reg_code", `:=`(activity_code = i.emtak_kood, activity_version = i.emtak_versioon_tekstina, activity_nace = i.nace_kood)]
lastof <- function(s) G$stat[staatus == s][order(reg_code, -dt(algus_kpv))][!duplicated(reg_code), .(reg_code, d = dt(algus_kpv))]
RF[lastof("L"), on = "reg_code", liquidation_date := i.d]
RF[lastof("N"), on = "reg_code", bankruptcy_date := i.d]

ev_change <- function(d, event, detail, date = "algus_kpv") if (!is.null(d) && nrow(d))
  data.table(reg_code = d$reg_code, date = dt(d[[date]]), event = event, detail = detail, kind = "change", entry_id = NA_character_)
fmt_cap <- function(v, cur) paste(format(num(v), big.mark = ",", scientific = FALSE, trim = TRUE), cur)
SUCC_EN <- c(YMB = "transformation", JAGUN = "division", YHIN = "merger")
SEIS_EN <- c(LOPET = "dissolution", JATK = "continuation of activity", PANKV = "bankruptcy declared",
             PANKL = "bankruptcy proceedings ended", ERIT = "special regime", KUST = "deleted from the register")
SUSP_EN <- c(TP = "activity suspended", AT = "temporary activity", HA = "seasonal activity")
EV <- rbind(
  ev_change(G$name, "name", G$name$sisu),
  ev_change(G$form, "legal_form", G$form$sisu),
  ev_change(G$addr, "address", G$addr$ehak_nimetus),
  ev_change(G$cap, "capital", fmt_cap(G$cap$kapitali_suurus, G$cap$kapitali_valuuta)),
  ev_change(G$stat, "status", unname(c(STATUS_EN, K = "deleted")[G$stat$staatus])),
  ev_change(G$succ, "succession", fcoalesce(unname(SUCC_EN[G$succ$tyyp]), G$succ$tyyp)),
  ev_change(G$seis, "state_change", fcoalesce(unname(SEIS_EN[G$seis$tyyp]), G$seis$tyyp)),
  ev_change(G$susp, "activity_period", paste(fcoalesce(unname(SUSP_EN[G$susp$tyyp]), G$susp$tyyp), "from", G$susp$periood_algus_kpv,
                                             fifelse(is.na(G$susp$periood_lopp_kpv), "", paste("to", G$susp$periood_lopp_kpv)))))
rm(G); invisible(gc())

# ---- register card entries (registrikaardid) --------------------------------------------------------
t0 <- Sys.time()
parts <- json_stream(src[["cards"]], max_objects = MAXO, fun = function(x) {
  per <- lapply(x, function(o) unlist(lapply(o$registrikaardid, function(k) {
    id <- paste(k$kaardi_piirkond, k$kaardi_nr, k$kaardi_tyyp, sep = "-")
    lapply(k$kanded, function(e) { e$card <- id; e }) }), recursive = FALSE))
  flat0(per, codes(x), c("card", "kande_nr", "kpv", "kandeliik"))
})
K <- rbindlist(parts)[reg_code %in% keep]; rm(parts)
unk <- setdiff(unique(K$kandeliik), ENTRY$code)
if (length(unk)) say("register entries: unknown entry types %s (kept as 'other')", paste(unk, collapse = " "))
K[ENTRY, on = c(kandeliik = "code"), `:=`(event = i.event, detail = i.description)]
EV <- rbind(EV, K[, .(reg_code, date = dt(kpv), event = fcoalesce(event, "other"), detail, kind = "entry",
                      entry_id = paste(card, kande_nr, sep = "-"))])
say("register entries: %d in %.1f min", nrow(K), as.numeric(Sys.time() - t0, units = "mins")); rm(K)
EV <- unique(EV[!is.na(date)])
setorder(EV, reg_code, date, kind, event)

# ---- commercial pledges (kommertspandid) -------------------------------------------------------------
parts <- json_stream(src[["pledges"]], max_objects = MAXO, fun = function(x) {
  per <- lapply(x, function(o) unlist(lapply(o$kommertspandiandmed, function(p) {
    base <- p[c("pandi_id", "pandi_number", "pandi_olek", "pandi_jarjekoht", "pandi_summa", "pandi_valuuta", "algus_kpv", "lopp_kpv")]
    if (!length(p$pandipidajad)) return(list(base))
    lapply(p$pandipidajad, function(h) c(base, h[c("pidaja_isikuliik", "pidaja_nimi", "pidaja_kood", "pidaja_riik_tekstina")]))
  }), recursive = FALSE))
  flat0(per, codes(x), c("pandi_id", "pandi_number", "pandi_olek", "pandi_jarjekoht", "pandi_summa", "pandi_valuuta", "algus_kpv",
                         "lopp_kpv", "pidaja_isikuliik", "pidaja_nimi", "pidaja_kood", "pidaja_riik_tekstina"))
})
P <- rbindlist(parts)[reg_code %in% keep]; rm(parts)
ent <- P$pidaja_isikuliik %in% "J" & !P$pidaja_kood %in% fie
PL <- P[, .(reg_code, pledge_id = pandi_id, pledge_no = as.integer(pandi_number), rank = as.integer(pandi_jarjekoht),
            amount = num(pandi_summa), currency = pandi_valuuta, start_date = dt(algus_kpv), end_date = dt(lopp_kpv),
            pledgee_type = fcase(pidaja_isikuliik == "J", "legal entity", pidaja_isikuliik == "F", "natural person", default = NA_character_),
            pledgee_code = fifelse(ent, pidaja_kood, NA_character_), pledgee_name = fifelse(ent, trimws(pidaja_nimi), NA_character_),
            pledgee_country = fifelse(ent, fcoalesce(country_of(pidaja_riik_tekstina), fifelse(grepl("^\\d{8}$", pidaja_kood), "EE", NA_character_)), NA_character_))]
rm(P)
pa <- unique(PL[is.na(end_date) | end_date > today], by = "pledge_id")[, .(n_pledges = .N, pledges_amount = sum_na(fifelse(currency == "EUR", amount, NA_real_))), by = reg_code]
RF[pa, on = "reg_code", `:=`(n_pledges = i.n_pledges, pledges_amount = i.pledges_amount)]
say("pledges: %d rows, %d firms", nrow(PL), nrow(pa))

# ---- persons: shareholders, persons on and off the register card -----------------------------------
# Only these fields are read. Names and codes are kept only for legal entities (isiku_tyyp J).
PF <- c("isiku_tyyp", "isiku_roll", "nimi_arinimi", "isikukood_registrikood", "valis_kood", "valis_kood_riik_tekstina",
        "aadress_riik_tekstina", "osaluse_protsent", "osaluse_suurus", "osaluse_valuuta", "osaluse_omandiliik", "grupp",
        "algus_kpv", "lopp_kpv", "kirje_id")
read_persons <- function(f, key) {
  parts <- json_stream(f, max_objects = MAXO, fun = function(x) {
    d <- flat(x, function(o) o[[key]], PF)
    if (is.null(d)) return(NULL)
    d <- d[reg_code %in% keep]
    d[isiku_tyyp != "J" | is.na(isiku_tyyp), c("nimi_arinimi", "isikukood_registrikood", "valis_kood") := NA_character_]   # natural persons: no identifiers
    d
  })
  d <- current(rbindlist(parts))
  d[, country := fcoalesce(country_of(valis_kood_riik_tekstina), country_of(aadress_riik_tekstina),
                           fifelse(grepl("^\\d{8}$", isikukood_registrikood) & is.na(valis_kood), "EE", NA_character_))]
  d[, foreign := !is.na(country) & country != "EE"]
  d[isiku_tyyp == "J" & isikukood_registrikood %in% fie, isiku_tyyp := "F"]   # an FIE is a person
  d[isiku_tyyp != "J" | is.na(isiku_tyyp), c("nimi_arinimi", "isikukood_registrikood", "valis_kood") := NA_character_]
  d[, c("valis_kood_riik_tekstina", "aadress_riik_tekstina") := NULL]
  d
}
O <- read_persons(src[["owners"]], "osanikud")[, role := "shareholder"]
B <- read_persons(src[["board"]], "kaardile_kantud_isikud")
X <- read_persons(src[["offcard"]], "kaardivalised_isikud")
# owners = shareholders of private limited companies (OÜ), shareholders of public limited companies
# (AS) where the register lists them, and partners of general/limited partnerships (TÜ, UÜ)
own <- rbind(O, X[isiku_roll == "S"][, role := "shareholder"],
             B[isiku_roll %in% c("TOSAN", "UOSAN")][, role := fifelse(isiku_roll == "TOSAN", "general partner", "limited partner")])
own[, `:=`(pct = num(osaluse_protsent), entity = isiku_tyyp %in% "J",
           stake = fifelse(osaluse_omandiliik %in% "Y" & !is.na(grupp), paste0("g", grupp), paste0("k", kirje_id)))]
st <- own[, .(pct = pct[1], entity = all(entity), foreign = all(foreign)), by = .(reg_code, role, stake)]
agg <- own[, .(n_owners = .N, n_owners_entity = sum(entity), n_owners_foreign = sum(foreign)), by = reg_code]
sh <- st[!is.na(pct), .(owner_entity_share = pmin(sum(pct[entity]), 100), owner_foreign_share = pmin(sum(pct[foreign]), 100),
                        largest_owner_share = pmin(max(pct), 100)), by = reg_code]
RF[agg, on = "reg_code", `:=`(n_owners = i.n_owners, n_owners_entity = i.n_owners_entity, n_owners_foreign = i.n_owners_foreign)]
RF[sh, on = "reg_code", `:=`(owner_entity_share = i.owner_entity_share, owner_foreign_share = i.owner_foreign_share,
                             largest_owner_share = i.largest_owner_share)]
# Shares held in the Nasdaq CSD register show the account type before the name ("Omanikukonto: X AS").
OW <- own[entity == TRUE, .(reg_code, owner_code = fcoalesce(isikukood_registrikood, valis_kood), owner_name = trimws(sub("^[[:alpha:]]+konto: *", "", nimi_arinimi)),
                            owner_country = country, role, share_pct = pct, share_amount = num(osaluse_suurus),
                            share_currency = osaluse_valuuta, joint = osaluse_omandiliik %in% "Y", start_date = dt(algus_kpv))]
# one owner with several stakes (e.g. one sole and one joint): one row with the sums
OW <- OW[, .(owner_country = owner_country[1], share_pct = sum_na(share_pct), share_amount = sum_na(share_amount),
             share_currency = share_currency[1], joint = any(joint)), by = .(reg_code, owner_code, owner_name, role, start_date)]
setcolorder(OW, c("reg_code", "owner_code", "owner_name", "owner_country", "role", "share_pct", "share_amount", "share_currency", "joint", "start_date"))
setorder(OW, reg_code, -share_pct, owner_name, na.last = TRUE)
BOARD <- c("JUHL", "JUHJ", "JUHA", "JUHE")
bd <- B[, .(n_board = sum(isiku_roll %in% BOARD), n_board_foreign = sum(isiku_roll %in% BOARD & foreign),
            n_procurators = sum(isiku_roll == "PROK")), by = reg_code]
sv <- X[isiku_roll %in% c("E", "N"), .(n_supervisory = .N), by = reg_code]
RF[bd, on = "reg_code", `:=`(n_board = i.n_board, n_board_foreign = i.n_board_foreign, n_procurators = i.n_procurators)]
RF[sv, on = "reg_code", n_supervisory := i.n_supervisory]
for (j in c("n_board", "n_procurators", "n_supervisory", "n_pledges")) set(RF, which(is.na(RF[[j]])), j, 0L)
RF[is.na(pledges_amount), pledges_amount := 0]
say("persons: %d owners (%d legal entities), %d on card, %d off card -> counts only", nrow(own), nrow(OW), nrow(B), nrow(X))
rm(O, B, X, own, st); invisible(gc())

# ---- write --------------------------------------------------------------------------------------------
stopifnot(!anyDuplicated(RF$reg_code), all(grepl("^\\d{8}$", RF$reg_code)))
for (x in list(list(RF, "reg_firms"), list(EV, "reg_events"), list(OW, "reg_owners"), list(PL, "reg_pledges")))
  saveRDS(x[[1]], file.path(out, paste0(x[[2]], ".rds")))
mf <- file.path(out, "meta.csv")
meta <- if (file.exists(mf)) fread(mf, colClasses = list(character = "cutoff"))[!startsWith(kind, "reg_")]
add <- data.table(kind = c("reg_firms", "reg_events", "reg_owners", "reg_pledges"),
                  file = basename(src[c("general", "cards", "owners", "pledges")]), cutoff = NA_character_,
                  rows = c(nrow(RF), nrow(EV), nrow(OW), nrow(PL)))
fwrite(rbind(meta, add, fill = TRUE), mf)
say("register %s done: %d firms, %d events, %d entity owners, %d pledge rows", SNAP, nrow(RF), nrow(EV), nrow(OW), nrow(PL))
