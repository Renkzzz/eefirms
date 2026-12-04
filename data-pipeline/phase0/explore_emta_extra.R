# Phase 0: EMTA oddities (duplicate keys, negative values, odd code widths, overlap with RIK).
suppressMessages(library(data.table)); options(width = 200)
P0 <- "C:/Users/renee.pesor/eefirms/_work/phase0"
cur <- fread(file.path(P0, "emta/tasutud_maksud_kaesolev_aasta.csv"), encoding = "UTF-8", colClasses = list(character = 1:7), na.strings = "")
prv <- fread(file.path(P0, "emta/tasutud_maksud_varasemad_aastad.csv"), encoding = "UTF-8", colClasses = list(character = 1:7), na.strings = "")
x <- rbind(prv, cur)
d <- x[, .N, by = .(Registrikood, Aasta)][N > 1]
cat("duplicate (code, year):", nrow(d), "\n"); print(x[d[1:3], on = .(Registrikood, Aasta)][, 1:12])
cat("Liik of duplicates:\n"); print(x[d, on = .(Registrikood, Aasta)][, .N, by = Liik])
cat("\ncodes wider than 11 chars (first 5):\n"); print(x[nchar(Registrikood) > 11, .(Registrikood, Nimi, Liik)][1:5])
num <- names(x)[8:23]
neg <- melt(x, id.vars = c("Registrikood", "Liik"), measure.vars = num)[value < 0]
cat("\nnegative cells by column:\n"); print(neg[, .N, by = variable]); print(neg[, .N, by = Liik])
cat("\nemployees value range:\n"); print(summary(unlist(x[, grep("Töötajate", num, value = TRUE), with = FALSE])))
L <- fread(cmd = paste("unzip -p", shQuote(file.path(P0, "rik/ettevotja_rekvisiidid__lihtandmed.csv.zip"))), sep = ";", encoding = "UTF-8", select = 2, colClasses = "character")[[1]]
R <- unique(fread(cmd = paste("unzip -p", shQuote(file.path(P0, "rik/1.aruannete_yldandmed_kuni_31102026_0.zip"))), sep = ";", select = c(3, 5), colClasses = "character"))
setnames(R, c("code", "status"))
leg <- x[Liik %in% c("Äriühing", "Mittetulundusühing", "Sihtasutus", "Valitsus- ja riigiasutus")]
cat("\nEMTA legal-entity codes:", uniqueN(leg$Registrikood), " in current basic data:", sum(unique(leg$Registrikood) %in% L),
    " in reports with status Kustutatud:", sum(unique(leg$Registrikood) %in% R[status == "Kustutatud", code]), "\n")
cat("2022 EMTA legal entities per year:\n"); print(leg[, .N, by = Aasta][order(Aasta)])
cat("RIK firms deleted (status Kustutatud) that have 2022 report:", R[status == "Kustutatud", uniqueN(code)], "\n")
