# Build ref/countries_et.csv: Estonian country names as RIK writes them in the annual reports
# (annex "revenue by region") and in the register files -> ISO 3166 alpha-2 code, English name
# and EU membership (EU-27 today; the UK is handled by year in lib/build.R).
# Source: the Unicode CLDR Estonian names in the R package countrycode, plus manual fixes for
# names RIK spells differently. Usage: Rscript make_country_ref.R <names.txt> <out csv>
# <names.txt>: one Estonian name per line (e.g. all distinct values of the "Riigi nimetus" column).
suppressMessages({ library(countrycode); library(data.table) })
a <- commandArgs(TRUE)
et <- unique(trimws(gsub("^u?[\"']+|[\"']+$", "", readLines(a[1], encoding = "UTF-8"))))
et <- et[nzchar(et)]
manual <- c("Holland" = "NL", "Suurbritannia" = "GB", "Makedoonia" = "MK", "Cote dIvoire" = "CI",
            "Cote d'Ivoire" = "CI", "Belau" = "PW", "Hongkong" = "HK", "Macau (Aomen)" = "MO",
            "Korea RDV" = "KP", "Korea Vabariik" = "KR", "Kongo DV" = "CD", "Kongo" = "CG",
            "Mani saar" = "IM", "Norfolk" = "NF", "Heard ja McDonald" = "HM", "Svaasimaa" = "SZ",
            "Saint-Barthélemy (FRA)" = "BL", "Saint-Martin (Prantsuse osa) (FRA)" = "MF",
            "Ühendriikide hajasaared" = "UM", "Palestiina" = "PS", "Kosovo" = "XK", "Ahvenamaa" = "AX",
            "Turks ja Caicos" = "TC", "Prantsuse Lõunaalad" = "TF", "Briti India ookeani ala" = "IO",
            "Antarktis" = "AQ", "Taiwan" = "TW", "Laos" = "LA", "Sao Tomé ja Principe" = "ST",
            "Bonaire, Sint Eustatius ja Saba" = "BQ", "Ameerika Ühendriigid" = "US", "Cabo Verde" = "CV", "Kenya" = "KE", "Myanmar" = "MM",
            "Brunei Darussalam" = "BN", "Timor-Leste" = "TL", "Määramata" = NA)
cl <- countrycode::codelist
iso <- cl$iso2c[match(tolower(et), tolower(cl$cldr.name.et))]
iso[et %in% names(manual)] <- manual[et[et %in% names(manual)]]
eu27 <- c("AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE", "IT", "LV",
          "LT", "LU", "MT", "NL", "PL", "PT", "RO", "SK", "SI", "ES", "SE")
out <- data.table(name_et = et, country_code = iso,
                  country = ifelse(iso == "XK", "Kosovo", suppressWarnings(countrycode(iso, "iso2c", "country.name.en"))),
                  eu = iso %in% eu27)
# aggregate rows of the report form ("other EU countries", "other non-EU countries", "not specified")
out[grepl("^Müük Euroopa Liidu riikidele", name_et), `:=`(country_code = NA, country = "Other EU countries", eu = TRUE)]
out[grepl("^Müük välja(poole|spool) Euroopa Liidu", name_et), `:=`(country_code = NA, country = "Other non-EU countries", eu = FALSE)]
out[name_et %in% c("Mujal nimetamata territooriumid", "Määramata"), `:=`(country_code = NA, country = "Not specified", eu = NA)]
bad <- out[is.na(country)]
if (nrow(bad)) stop("no country for: ", paste(bad$name_et, collapse = ", "))
setorder(out, name_et)
fwrite(out, a[2])
cat(nrow(out), "names,", out[!is.na(country_code), uniqueN(country_code)], "countries\n")
